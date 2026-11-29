import asyncio
import json
import re
import time
from collections.abc import AsyncIterator, Awaitable, Callable
from decimal import Decimal
from typing import Any

import httpx
from google import genai
from google.genai import _interactions as genai_interactions
from google.genai import errors as genai_errors
from pydantic import BaseModel

from app.ai.interface import (
    AIGenerationRequest,
    AIGenerationResult,
    AIProvider,
    AIProviderError,
    AIStreamEvent,
    TokenUsageSummary,
    ToolExecutorFn,
    ToolSpec,
)
from app.core.config import Settings

# Approximate per-1M token pricing table for estimation telemetry only.
_MODEL_PRICING_PER_1M: dict[str, tuple[Decimal, Decimal]] = {
    "gemini-3.8-flash": (Decimal("0.30"), Decimal("2.50")),
    "gemini-3.5-flash-lite": (Decimal("0.10"), Decimal("0.40")),
    "gemini-3.5-flash": (Decimal("0.30"), Decimal("2.50")),
    "gemini-3-flash": (Decimal("0.30"), Decimal("2.50")),
    "gemini-2.5-flash": (Decimal("0.30"), Decimal("2.50")),
    "gemini-2.5-pro": (Decimal("1.25"), Decimal("10.00")),
}


def estimate_cost_usd(model: str, input_tokens: int, output_tokens: int) -> Decimal:
    normalized = model.lower()
    in_rate, out_rate = Decimal("0.35"), Decimal("2.50")
    for prefix, rates in _MODEL_PRICING_PER_1M.items():
        if prefix in normalized:
            in_rate, out_rate = rates
            break
    cost = (Decimal(input_tokens) * in_rate + Decimal(output_tokens) * out_rate) / Decimal(1_000_000)
    return cost.quantize(Decimal("0.000001"))


class GeminiInteractionsAdapter(AIProvider):
    """Gemini provider adapter built on the official google-genai Interactions API."""

    provider_name = "gemini"

    def __init__(self, settings: Settings, *, client: Any | None = None) -> None:
        self._settings = settings
        self._client = client

    @property
    def is_configured(self) -> bool:
        return self._client is not None or self._settings.gemini_configured

    def _get_client(self) -> Any:
        if self._client is not None:
            return self._client
        if not self._settings.gemini_configured:
            raise AIProviderError(
                code="provider_not_configured",
                message="GEMINI_API_KEY is not configured on the backend server.",
                retryable=False,
                status_code=503,
            )
        api_key = self._settings.gemini_api_key.get_secret_value().strip()
        self._client = genai.Client(api_key=api_key)
        return self._client

    def estimate_usage(self, text: str, model: str | None = None) -> TokenUsageSummary:
        model_id = model or self._settings.gemini_model
        approx_tokens = max(1, (len(text) + 3) // 4) if text.strip() else 0
        return TokenUsageSummary(
            input_tokens=approx_tokens,
            output_tokens=0,
            total_tokens=approx_tokens,
            estimated_cost_usd=estimate_cost_usd(model_id, approx_tokens, 0),
        )

    @staticmethod
    def _build_steps(request: AIGenerationRequest) -> list[dict[str, Any]]:
        steps: list[dict[str, Any]] = []
        for turn in request.history:
            step_type = "user_input" if turn.role == "user" else "model_output"
            steps.append(
                {
                    "type": step_type,
                    "content": [{"type": "text", "text": turn.content}],
                }
            )
        steps.append(
            {
                "type": "user_input",
                "content": [{"type": "text", "text": request.prompt}],
            }
        )
        return steps

    @staticmethod
    def _build_tools(tools: list[ToolSpec]) -> list[dict[str, Any]]:
        return [
            {
                "type": "function",
                "name": tool.name,
                "description": tool.description,
                "parameters": tool.parameters,
            }
            for tool in tools
        ]

    @staticmethod
    def _extract_usage(raw_usage: Any, model_id: str) -> TokenUsageSummary:
        if raw_usage is None:
            return TokenUsageSummary()
        in_tok = int(getattr(raw_usage, "total_input_tokens", 0) or 0)
        out_tok = int(getattr(raw_usage, "total_output_tokens", 0) or 0)
        thought_tok = int(getattr(raw_usage, "total_thought_tokens", 0) or 0)
        cached_tok = int(getattr(raw_usage, "total_cached_tokens", 0) or 0)
        total_tok = int(getattr(raw_usage, "total_tokens", 0) or (in_tok + out_tok + thought_tok))
        return TokenUsageSummary(
            input_tokens=in_tok,
            output_tokens=out_tok,
            thought_tokens=thought_tok,
            cached_tokens=cached_tok,
            total_tokens=total_tok,
            estimated_cost_usd=estimate_cost_usd(model_id, in_tok, out_tok),
        )

    @staticmethod
    def _extract_text_from_interaction(interaction: Any) -> str:
        output_text = getattr(interaction, "output_text", None)
        if isinstance(output_text, str) and output_text:
            return output_text

        steps = getattr(interaction, "steps", None) or []
        parts: list[str] = []
        for step in steps:
            if getattr(step, "type", None) != "model_output":
                continue
            for block in getattr(step, "content", None) or []:
                if getattr(block, "type", None) == "text":
                    txt = getattr(block, "text", None)
                    if isinstance(txt, str):
                        parts.append(txt)
        return "".join(parts)

    @staticmethod
    def _raise_if_interaction_failed(interaction: Any) -> None:
        status = getattr(interaction, "status", None)
        errors = getattr(interaction, "errors", None) or []
        text = GeminiInteractionsAdapter._extract_text_from_interaction(interaction)
        calls = GeminiInteractionsAdapter._extract_function_calls(interaction)
        if status == "failed" or (errors and not text):
            first = errors[0] if errors else None
            msg = getattr(first, "message", None) if first is not None else None
            code = getattr(first, "code", None) if first is not None else None
            raise AIProviderError(
                code=str(code or "provider_interaction_failed"),
                message=GeminiInteractionsAdapter._sanitize_text(
                    str(msg or "AI interaction failed before completing.")
                ),
                retryable=False,
                status_code=502,
            )
        if status in ("incomplete", "cancelled", "budget_exceeded") and not text and not calls:
            raise AIProviderError(
                code=f"provider_interaction_{status}",
                message=f"AI interaction ended with status '{status}' before producing output.",
                retryable=status == "incomplete",
                status_code=502,
            )

    @staticmethod
    def _extract_function_calls(interaction: Any) -> list[dict[str, Any]]:
        steps = getattr(interaction, "steps", None) or []
        calls: list[dict[str, Any]] = []
        for step in steps:
            if getattr(step, "type", None) == "function_call":
                calls.append(
                    {
                        "id": getattr(step, "id", ""),
                        "name": getattr(step, "name", ""),
                        "arguments": getattr(step, "arguments", {}) or {},
                    }
                )
        return calls

    _SECRET_QUERY_RE = re.compile(r"([?&](?:key|api_key)=)[^&\s]+", re.IGNORECASE)
    _AI_KEY_RE = re.compile(r"AIza[0-9A-Za-z_-]{20,}")

    @classmethod
    def _sanitize_text(cls, raw: str) -> str:
        cleaned = cls._SECRET_QUERY_RE.sub(r"\1[REDACTED]", raw)
        return cls._AI_KEY_RE.sub("[REDACTED_API_KEY]", cleaned)

    @classmethod
    def _normalize_exception(cls, exc: Exception) -> AIProviderError:
        if isinstance(exc, AIProviderError):
            return exc
        if isinstance(
            exc,
            (TimeoutError, asyncio.TimeoutError, genai_interactions.APITimeoutError, httpx.TimeoutException),
        ):
            return AIProviderError(
                code="timeout",
                message="AI generation timed out before completing.",
                retryable=True,
                status_code=504,
            )
        if isinstance(
            exc,
            (genai_interactions.APIConnectionError, httpx.ConnectError, httpx.RemoteProtocolError, ConnectionError),
        ):
            return AIProviderError(
                code="upstream_connection_error",
                message="Failed to connect to the AI provider.",
                retryable=True,
                status_code=503,
            )
        if isinstance(exc, (genai_errors.APIError, genai_interactions.APIError)):
            raw_code = getattr(exc, "status_code", None)
            if raw_code is None:
                raw_code = getattr(exc, "code", None)
            status_num: int | None = None
            if raw_code is not None:
                try:
                    status_num = int(raw_code)
                except (TypeError, ValueError):
                    status_num = None
            msg = cls._sanitize_text(str(getattr(exc, "message", None) or exc))
            if status_num in (401, 403):
                return AIProviderError(
                    code="provider_auth_error",
                    message="AI provider authentication failed. Check server API key configuration.",
                    retryable=False,
                    status_code=502,
                )
            if status_num == 429:
                return AIProviderError(
                    code="AI_QUOTA_EXCEEDED",
                    message="REFRESH AI has reached its current free AI usage limit. Please try again later.",
                    retryable=False,
                    status_code=429,
                )
            if status_num == 408 or (status_num is not None and status_num >= 500):
                return AIProviderError(
                    code="upstream_unavailable",
                    message="AI provider service is temporarily unavailable.",
                    retryable=True,
                    status_code=503,
                )
            return AIProviderError(
                code="provider_request_error",
                message=f"AI request failed: {msg}",
                retryable=False,
                status_code=502,
            )
        if isinstance(exc, genai_interactions.GeminiNextGenAPIClientError):
            return AIProviderError(
                code="provider_response_error",
                message="AI provider returned an unexpected protocol response.",
                retryable=False,
                status_code=502,
            )
        return AIProviderError(
            code="upstream_error",
            message="Failed to reach the AI provider.",
            retryable=True,
            status_code=502,
        )

    async def _call_with_retry(self, fn: Callable[[], Awaitable[Any]]) -> Any:
        attempts = self._settings.ai_max_retries + 1
        last_err: AIProviderError | None = None
        for attempt in range(attempts):
            try:
                return await asyncio.wait_for(
                    fn(),
                    timeout=self._settings.ai_request_timeout_seconds,
                )
            except Exception as exc:
                normalized = self._normalize_exception(exc)
                last_err = normalized
                if not normalized.retryable or attempt >= attempts - 1:
                    raise normalized from exc
                await asyncio.sleep(0.4 * (2**attempt))
        assert last_err is not None
        raise last_err

    async def generate_response(self, request: AIGenerationRequest) -> AIGenerationResult:
        client = self._get_client()
        model_id = request.model or self._settings.gemini_model
        start = time.monotonic()

        kwargs: dict[str, Any] = {
            "model": model_id,
            "input": self._build_steps(request),
            "system_instruction": request.system_instruction,
            "generation_config": {
                "temperature": request.temperature,
                "max_output_tokens": request.max_output_tokens,
            },
            "timeout": self._settings.ai_request_timeout_seconds,
            "store": False,
        }
        if request.tools:
            kwargs["tools"] = self._build_tools(request.tools)

        interaction = await self._call_with_retry(lambda: client.aio.interactions.create(**kwargs))
        self._raise_if_interaction_failed(interaction)
        latency_ms = int((time.monotonic() - start) * 1000)
        text = self._extract_text_from_interaction(interaction)
        usage = self._extract_usage(getattr(interaction, "usage", None), model_id)
        return AIGenerationResult(
            text=text,
            provider=self.provider_name,
            model=model_id,
            usage=usage,
            latency_ms=latency_ms,
            interaction_id=getattr(interaction, "id", None),
            tool_calls=self._extract_function_calls(interaction),
        )

    async def generate_structured_output(
        self,
        request: AIGenerationRequest,
        schema_model: type[BaseModel],
    ) -> tuple[BaseModel, AIGenerationResult]:
        client = self._get_client()
        model_id = request.model or self._settings.gemini_model
        start = time.monotonic()

        interaction = await self._call_with_retry(
            lambda: client.aio.interactions.create(
                model=model_id,
                input=self._build_steps(request),
                system_instruction=request.system_instruction,
                generation_config={
                    "temperature": request.temperature,
                    "max_output_tokens": request.max_output_tokens,
                },
                response_format={
                    "type": "text",
                    "mime_type": "application/json",
                    "schema": schema_model.model_json_schema(),
                },
                timeout=self._settings.ai_request_timeout_seconds,
                store=False,
            )
        )
        self._raise_if_interaction_failed(interaction)
        latency_ms = int((time.monotonic() - start) * 1000)
        raw_text = self._extract_text_from_interaction(interaction)
        try:
            parsed = schema_model.model_validate_json(raw_text)
        except Exception as exc:
            raise AIProviderError(
                code="invalid_structured_output",
                message="Provider returned malformed structured JSON output.",
                retryable=False,
                status_code=502,
            ) from exc

        usage = self._extract_usage(getattr(interaction, "usage", None), model_id)
        result = AIGenerationResult(
            text=raw_text,
            provider=self.provider_name,
            model=model_id,
            usage=usage,
            latency_ms=latency_ms,
            interaction_id=getattr(interaction, "id", None),
        )
        return parsed, result

    async def execute_tool_cycle(
        self,
        request: AIGenerationRequest,
        executor: ToolExecutorFn,
        *,
        max_rounds: int = 3,
    ) -> AIGenerationResult:
        client = self._get_client()
        model_id = request.model or self._settings.gemini_model
        start = time.monotonic()
        steps: list[dict[str, Any]] = self._build_steps(request)
        tools_payload = self._build_tools(request.tools) if request.tools else None

        total_in = 0
        total_out = 0
        total_thought = 0
        total_cached = 0
        executed_calls: list[dict[str, Any]] = []
        last_interaction: Any = None

        for _ in range(max_rounds + 1):
            kwargs: dict[str, Any] = {
                "model": model_id,
                "input": steps,
                "system_instruction": request.system_instruction,
                "generation_config": {
                    "temperature": request.temperature,
                    "max_output_tokens": request.max_output_tokens,
                },
                "timeout": self._settings.ai_request_timeout_seconds,
                "store": False,
            }
            if tools_payload:
                kwargs["tools"] = tools_payload

            interaction = await self._call_with_retry(lambda k=kwargs: client.aio.interactions.create(**k))
            self._raise_if_interaction_failed(interaction)
            last_interaction = interaction
            usage = self._extract_usage(getattr(interaction, "usage", None), model_id)
            total_in += usage.input_tokens
            total_out += usage.output_tokens
            total_thought += usage.thought_tokens
            total_cached += usage.cached_tokens

            calls = self._extract_function_calls(interaction)
            if not calls:
                break

            for call in calls:
                call_id = call["id"] or f"call_{len(executed_calls) + 1}"
                name = call["name"]
                arguments = call["arguments"]
                steps.append(
                    {
                        "type": "function_call",
                        "id": call_id,
                        "name": name,
                        "arguments": arguments,
                    }
                )
                tool_output = await executor(name, arguments)
                executed_calls.append({"id": call_id, "name": name, "arguments": arguments, "result": tool_output})
                is_tool_err = bool(
                    isinstance(tool_output, dict)
                    and (tool_output.get("status") in ("failed", "denied") or tool_output.get("error"))
                )
                result_step: dict[str, Any] = {
                    "type": "function_result",
                    "call_id": call_id,
                    "name": name,
                    "result": json.dumps(tool_output, ensure_ascii=False),
                }
                if is_tool_err:
                    result_step["is_error"] = True
                steps.append(result_step)

        latency_ms = int((time.monotonic() - start) * 1000)
        final_text = self._extract_text_from_interaction(last_interaction) if last_interaction else ""
        agg_usage = TokenUsageSummary(
            input_tokens=total_in,
            output_tokens=total_out,
            thought_tokens=total_thought,
            cached_tokens=total_cached,
            total_tokens=total_in + total_out + total_thought,
            estimated_cost_usd=estimate_cost_usd(model_id, total_in, total_out),
        )
        return AIGenerationResult(
            text=final_text,
            provider=self.provider_name,
            model=model_id,
            usage=agg_usage,
            latency_ms=latency_ms,
            interaction_id=getattr(last_interaction, "id", None),
            tool_calls=executed_calls,
        )

    async def stream_response(
        self,
        request: AIGenerationRequest,
        *,
        is_cancelled: Callable[[], Awaitable[bool]] | None = None,
    ) -> AsyncIterator[AIStreamEvent]:
        client = self._get_client()
        model_id = request.model or self._settings.gemini_model

        kwargs: dict[str, Any] = {
            "model": model_id,
            "input": self._build_steps(request),
            "system_instruction": request.system_instruction,
            "generation_config": {
                "temperature": request.temperature,
                "max_output_tokens": request.max_output_tokens,
            },
            "timeout": self._settings.ai_request_timeout_seconds,
            "stream": True,
            "store": False,
        }
        if request.tools:
            kwargs["tools"] = self._build_tools(request.tools)

        try:
            stream = await self._call_with_retry(lambda: client.aio.interactions.create(**kwargs))
        except AIProviderError as err:
            yield AIStreamEvent(kind="error", error_code=err.code, error_message=err.message)
            return

        interaction_id: str | None = None
        last_usage = TokenUsageSummary()
        pending_tool_steps: dict[int, dict[str, Any]] = {}
        arg_buffers: dict[int, list[str]] = {}

        async def _close_stream() -> None:
            if hasattr(stream, "close"):
                try:
                    await stream.close()
                except Exception:
                    pass

        try:
            async with asyncio.timeout(self._settings.ai_request_timeout_seconds):
                async for event in stream:
                    if is_cancelled is not None and await is_cancelled():
                        await _close_stream()
                        yield AIStreamEvent(
                            kind="error",
                            interaction_id=interaction_id,
                            error_code="cancelled",
                            error_message="Generation stopped by user.",
                        )
                        return

                    ev_type = getattr(event, "event_type", None)

                    if ev_type == "interaction.created":
                        interaction_obj = getattr(event, "interaction", None)
                        interaction_id = getattr(interaction_obj, "id", interaction_id)
                        yield AIStreamEvent(kind="start", interaction_id=interaction_id)
                        continue

                    if ev_type == "step.start":
                        step = getattr(event, "step", None)
                        step_idx = getattr(event, "index", None)
                        if getattr(step, "type", None) == "function_call":
                            call_payload = {
                                "id": getattr(step, "id", ""),
                                "name": getattr(step, "name", ""),
                                "arguments": getattr(step, "arguments", None) or {},
                            }
                            if isinstance(step_idx, int):
                                pending_tool_steps[step_idx] = call_payload
                            else:
                                yield AIStreamEvent(
                                    kind="tool_call",
                                    interaction_id=interaction_id,
                                    tool_call=call_payload,
                                )
                        continue

                    if ev_type == "step.delta":
                        delta = getattr(event, "delta", None)
                        delta_type = getattr(delta, "type", None)
                        step_idx = getattr(event, "index", None)
                        # Never expose private thought summaries/signatures as final text.
                        if delta_type == "text":
                            text_chunk = getattr(delta, "text", None)
                            if isinstance(text_chunk, str) and text_chunk:
                                yield AIStreamEvent(
                                    kind="delta",
                                    delta=text_chunk,
                                    interaction_id=interaction_id,
                                )
                        elif delta_type == "arguments_delta" and isinstance(step_idx, int):
                            chunk = getattr(delta, "arguments", None)
                            if isinstance(chunk, str) and chunk:
                                arg_buffers.setdefault(step_idx, []).append(chunk)
                        continue

                    if ev_type == "step.stop":
                        step_idx = getattr(event, "index", None)
                        if isinstance(step_idx, int) and step_idx in pending_tool_steps:
                            call_payload = pending_tool_steps.pop(step_idx)
                            if step_idx in arg_buffers:
                                raw_args = "".join(arg_buffers.pop(step_idx))
                                try:
                                    parsed_args = json.loads(raw_args)
                                    if isinstance(parsed_args, dict):
                                        call_payload["arguments"] = parsed_args
                                except json.JSONDecodeError:
                                    pass
                            yield AIStreamEvent(
                                kind="tool_call",
                                interaction_id=interaction_id,
                                tool_call=call_payload,
                            )
                        continue

                    if ev_type == "interaction.completed":
                        for step_idx in list(pending_tool_steps.keys()):
                            call_payload = pending_tool_steps.pop(step_idx)
                            yield AIStreamEvent(
                                kind="tool_call",
                                interaction_id=interaction_id,
                                tool_call=call_payload,
                            )
                        interaction_obj = getattr(event, "interaction", None)
                        status = getattr(interaction_obj, "status", None)
                        raw_usage = getattr(interaction_obj, "usage", None)
                        if raw_usage is not None:
                            last_usage = self._extract_usage(raw_usage, model_id)
                        if status == "requires_continuation":
                            continue
                        yield AIStreamEvent(
                            kind="complete",
                            interaction_id=getattr(interaction_obj, "id", interaction_id),
                            usage=last_usage,
                        )
                        return

                    if ev_type == "error":
                        err_obj = getattr(event, "error", None)
                        err_msg = (
                            err_obj.get("message")
                            if isinstance(err_obj, dict)
                            else getattr(err_obj, "message", None)
                        ) or "Upstream AI stream error."
                        yield AIStreamEvent(
                            kind="error",
                            interaction_id=interaction_id,
                            error_code="provider_stream_error",
                            error_message=self._sanitize_text(str(err_msg)),
                        )
                        return
        except Exception as exc:
            normalized = self._normalize_exception(exc)
            yield AIStreamEvent(
                kind="error",
                interaction_id=interaction_id,
                error_code=normalized.code,
                error_message=normalized.message,
            )
            return
        finally:
            await _close_stream()

        for step_idx in list(pending_tool_steps.keys()):
            call_payload = pending_tool_steps.pop(step_idx)
            yield AIStreamEvent(
                kind="tool_call",
                interaction_id=interaction_id,
                tool_call=call_payload,
            )

        yield AIStreamEvent(
            kind="complete",
            interaction_id=interaction_id,
            usage=last_usage,
        )
