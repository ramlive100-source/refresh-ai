import asyncio
import json
import time
import uuid
from collections.abc import AsyncIterator, Awaitable, Callable
from typing import Any

from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.ext.asyncio import AsyncSession

from app.ai.gemini_adapter import estimate_cost_usd
from app.ai.interface import (
    AIGenerationRequest,
    AIProvider,
    AIProviderError,
    TokenUsageSummary,
    ToolSpec,
    build_system_instruction,
)
from app.core.config import Settings
from app.core.errors import DatabaseUnavailableError
from app.memory.extractor import extract_memory_candidates
from app.models.entities import Conversation, Message, User, utc_now
from app.repositories.conversation_repo import ConversationRepository
from app.repositories.memory_repo import MemoryRepository, UsageAndAuditRepository
from app.schemas.conversations import (
    MemoryCandidatePayload,
    MessageCreateRequest,
    MessageCreateResponse,
    MessageResponse,
    StreamChatRequest,
)
from app.services.context_builder import build_context_history
from app.services.settings_service import SettingsService
from app.tools.base import ToolContext
from app.tools.registry import ToolRegistry


def _sse_frame(event: str, data: dict[str, Any]) -> str:
    return f"event: {event}\ndata: {json.dumps(data, ensure_ascii=False)}\n\n"


class ChatService:
    def __init__(
        self,
        *,
        db: AsyncSession,
        settings: Settings,
        ai_provider: AIProvider,
        tool_registry: ToolRegistry,
    ) -> None:
        self.db = db
        self.settings = settings
        self.ai_provider = ai_provider
        self.tool_registry = tool_registry
        self.conv_repo = ConversationRepository(db)
        self.mem_repo = MemoryRepository(db)
        self.usage_repo = UsageAndAuditRepository(db)
        self.settings_svc = SettingsService(db, settings)

    async def _prepare_turn(
        self,
        *,
        user: User,
        conversation_id: uuid.UUID,
        prompt: str,
        client_request_id: str | None,
        regenerate_message_id: uuid.UUID | None,
        use_tools: bool,
    ) -> tuple[Conversation, Message, Message, AIGenerationRequest, bool, bool]:
        conv = await self.conv_repo.get_owned(conversation_id=conversation_id, user_id=user.id)
        prefs = await self.settings_svc.get_settings_payload(user.id)

        cleaned_prompt = prompt.strip()

        # Idempotent retry check for user + assistant messages sharing client_request_id
        existing_user: Message | None = None
        existing_assistant: Message | None = None
        if client_request_id:
            existing_user = await self.conv_repo.get_message_by_client_request(
                conversation_id=conv.id,
                user_id=user.id,
                role="user",
                client_request_id=client_request_id,
            )
            existing_assistant = await self.conv_repo.get_message_by_client_request(
                conversation_id=conv.id,
                user_id=user.id,
                role="assistant",
                client_request_id=client_request_id,
            )

        if existing_user is not None and existing_assistant is not None and existing_assistant.status == "completed":
            # Already completed cleanly for this request id; caller can return persisted messages.
            dummy_req = AIGenerationRequest(prompt=cleaned_prompt)
            return conv, existing_user, existing_assistant, dummy_req, True, prefs.memory_auto_suggest and prefs.memory_enabled

        target_msg: Message | None = None
        if regenerate_message_id is not None:
            target_msg = await self.conv_repo.get_owned_message(
                conversation_id=conv.id,
                message_id=regenerate_message_id,
                user_id=user.id,
            )

        if existing_user is None and regenerate_message_id is None:
            user_msg = await self.conv_repo.create_message(
                conversation_id=conv.id,
                user_id=user.id,
                role="user",
                content=cleaned_prompt,
                status="completed",
                client_request_id=client_request_id,
            )
            if conv.title == "New Conversation":
                conv.title = cleaned_prompt[:72].strip() or "New Conversation"
        elif existing_user is not None:
            user_msg = existing_user
        else:
            # Regenerating response: locate the user prompt immediately preceding target_msg.
            history_msgs = await self.conv_repo.list_messages(conversation_id=conv.id, user_id=user.id)
            if target_msg is not None:
                preceding_users = [
                    m for m in history_msgs
                    if m.role == "user" and (m.created_at, str(m.id)) <= (target_msg.created_at, str(target_msg.id))
                ]
                last_user = preceding_users[-1] if preceding_users else None
            else:
                last_user = next((m for m in reversed(history_msgs) if m.role == "user"), None)
            if last_user is None:
                user_msg = await self.conv_repo.create_message(
                    conversation_id=conv.id,
                    user_id=user.id,
                    role="user",
                    content=cleaned_prompt,
                    status="completed",
                    client_request_id=client_request_id,
                )
            else:
                user_msg = last_user

        if target_msg is not None and target_msg.role == "assistant":
            await self.db.delete(target_msg)
            await self.db.flush()

        if existing_assistant is not None and existing_assistant.status != "completed":
            assistant_msg = existing_assistant
            assistant_msg.content = ""
            assistant_msg.status = "streaming"
            assistant_msg.error_code = None
            assistant_msg.error_message = None
            assistant_msg.model = self.settings.gemini_model
        else:
            assistant_msg = await self.conv_repo.create_message(
                conversation_id=conv.id,
                user_id=user.id,
                role="assistant",
                content="",
                status="streaming",
                model=self.settings.gemini_model,
                client_request_id=client_request_id,
            )

        conv.updated_at = utc_now()
        try:
            await self.db.commit()
        except SQLAlchemyError as exc:
            await self.db.rollback()
            raise DatabaseUnavailableError() from exc

        all_messages = await self.conv_repo.list_messages(conversation_id=conv.id, user_id=user.id)
        excluded_ids = {user_msg.id, assistant_msg.id}
        if regenerate_message_id is not None:
            cutoff_key = (user_msg.created_at, str(user_msg.id))
            excluded_ids.update(
                m.id for m in all_messages if (m.created_at, str(m.id)) >= cutoff_key
            )
        history = build_context_history(
            all_messages,
            max_messages=self.settings.context_max_messages,
            max_chars=self.settings.context_max_chars,
            exclude_message_ids=excluded_ids,
        )

        approved_memories: list[tuple[str, str]] = []
        if prefs.memory_enabled:
            mem_rows = await self.mem_repo.get_approved_context_memories(user_id=user.id, limit=20)
            approved_memories = [(m.category, m.content) for m in mem_rows]

        system_instruction = build_system_instruction(
            language=prefs.language,
            response_style=prefs.response_style,
            approved_memories=approved_memories,
            memory_enabled=prefs.memory_enabled,
        )

        tools: list[ToolSpec] = []
        if use_tools:
            tools = [
                ToolSpec(
                    name=t.name,
                    description=t.description,
                    parameters=t.input_schema(),
                )
                for t in self.tool_registry.enabled_tools()
                if t.permission_policy == "read_only"
            ]

        ai_req = AIGenerationRequest(
            prompt=user_msg.content,
            history=history,
            system_instruction=system_instruction,
            model=self.settings.gemini_model,
            temperature=self.settings.ai_temperature,
            max_output_tokens=self.settings.ai_max_output_tokens,
            tools=tools,
        )
        return (
            conv,
            user_msg,
            assistant_msg,
            ai_req,
            False,
            prefs.memory_enabled and prefs.memory_auto_suggest,
        )

    async def _suggest_memories(
        self,
        *,
        user_id: uuid.UUID,
        prompt: str,
        should_suggest: bool,
    ) -> list[MemoryCandidatePayload]:
        if not should_suggest:
            return []
        existing_rows, _ = await self.mem_repo.list_owned(user_id=user_id, limit=100, offset=0)
        existing_texts = {m.content for m in existing_rows}
        drafts = extract_memory_candidates(prompt, existing_contents=existing_texts)
        created: list[MemoryCandidatePayload] = []
        for draft in drafts:
            mem = await self.mem_repo.create(
                user_id=user_id,
                category=draft.category,
                content=draft.content,
                source="assistant_suggested",
                confidence=draft.confidence,
                user_approved=False,
                is_active=True,
            )
            created.append(
                MemoryCandidatePayload(
                    id=mem.id,
                    category=mem.category,
                    content=mem.content,
                    confidence=mem.confidence,
                )
            )
        return created

    async def send_message(
        self,
        *,
        user: User,
        conversation_id: uuid.UUID,
        payload: MessageCreateRequest,
    ) -> MessageCreateResponse:
        conv, user_msg, assistant_msg, ai_req, already_done, should_suggest = await self._prepare_turn(
            user=user,
            conversation_id=conversation_id,
            prompt=payload.content,
            client_request_id=payload.client_request_id,
            regenerate_message_id=payload.regenerate_message_id,
            use_tools=payload.use_tools,
        )
        if already_done:
            return MessageCreateResponse(
                user_message=MessageResponse.model_validate(user_msg),
                assistant_message=MessageResponse.model_validate(assistant_msg),
                memory_candidates=[],
            )

        prefs = await self.settings_svc.get_settings_payload(user.id)

        async def _tool_exec(tool_name: str, args: dict[str, Any]) -> dict[str, Any]:
            ctx = ToolContext(
                user_id=user.id,
                db=self.db,
                conversation_id=conv.id,
                memory_enabled=prefs.memory_enabled,
                refresh_integration_enabled=self.settings.refresh_app_integration_enabled,
                refresh_user_consented=prefs.refresh_integration_consent,
                refresh_api_base_url=self.settings.refresh_app_api_base_url,
                confirmed=False,
            )
            res = await self.tool_registry.execute_tool(name=tool_name, raw_arguments=args, ctx=ctx)
            return {"status": res.status, "result": res.result, "error": res.error}

        try:
            if ai_req.tools:
                gen_result = await self.ai_provider.execute_tool_cycle(ai_req, _tool_exec)
            else:
                gen_result = await self.ai_provider.generate_response(ai_req)

            assistant_msg.content = gen_result.text
            assistant_msg.status = "completed"
            assistant_msg.model = gen_result.model
            assistant_msg.token_usage = {
                "input_tokens": gen_result.usage.input_tokens,
                "output_tokens": gen_result.usage.output_tokens,
                "total_tokens": gen_result.usage.total_tokens,
                "latency_ms": gen_result.latency_ms,
                "estimated_cost_usd": str(gen_result.usage.estimated_cost_usd),
            }
            if gen_result.interaction_id:
                conv.last_interaction_id = gen_result.interaction_id
            conv.updated_at = utc_now()

            await self.usage_repo.record_usage(
                user_id=user.id,
                conversation_id=conv.id,
                provider=gen_result.provider,
                model=gen_result.model,
                input_tokens=gen_result.usage.input_tokens,
                output_tokens=gen_result.usage.output_tokens,
                estimated_cost=gen_result.usage.estimated_cost_usd,
                latency_ms=gen_result.latency_ms,
            )
            candidates = await self._suggest_memories(
                user_id=user.id,
                prompt=user_msg.content,
                should_suggest=should_suggest,
            )
            await self.db.commit()
            return MessageCreateResponse(
                user_message=MessageResponse.model_validate(user_msg),
                assistant_message=MessageResponse.model_validate(assistant_msg),
                memory_candidates=candidates,
            )
        except AIProviderError as exc:
            assistant_msg.status = "failed"
            assistant_msg.error_code = exc.code
            assistant_msg.error_message = exc.message
            conv.updated_at = utc_now()
            await self.db.commit()
            raise
        except Exception as exc:
            assistant_msg.status = "failed"
            assistant_msg.error_code = "internal_error"
            assistant_msg.error_message = "AI generation failed unexpectedly."
            conv.updated_at = utc_now()
            await self.db.commit()
            raise AIProviderError(
                code="internal_error",
                message="AI generation failed unexpectedly.",
                retryable=False,
                status_code=502,
            ) from exc

    async def stream_message(
        self,
        *,
        user: User,
        conversation_id: uuid.UUID,
        payload: StreamChatRequest,
        request_id: str,
        is_disconnected: Callable[[], Awaitable[bool]],
    ) -> AsyncIterator[str]:
        conv, user_msg, assistant_msg, ai_req, already_done, should_suggest = await self._prepare_turn(
            user=user,
            conversation_id=conversation_id,
            prompt=payload.content,
            client_request_id=payload.client_request_id,
            regenerate_message_id=payload.regenerate_message_id,
            use_tools=payload.use_tools,
        )

        yield _sse_frame(
            "message_start",
            {
                "request_id": request_id,
                "conversation_id": str(conv.id),
                "conversation_title": conv.title,
                "user_message": MessageResponse.model_validate(user_msg).model_dump(mode="json"),
                "assistant_message_id": str(assistant_msg.id),
                "model": self.settings.gemini_model,
            },
        )

        if already_done:
            if assistant_msg.content:
                yield _sse_frame("token", {"delta": assistant_msg.content})
            yield _sse_frame(
                "message_done",
                {
                    "conversation_title": conv.title,
                    "assistant_message": MessageResponse.model_validate(assistant_msg).model_dump(mode="json"),
                    "memory_candidates": [],
                },
            )
            return

        start = time.monotonic()
        accumulated: list[str] = []
        usage = TokenUsageSummary()
        interaction_id: str | None = None
        pending_tool_calls: list[dict[str, Any]] = []
        prefs = await self.settings_svc.get_settings_payload(user.id)

        sentinel = object()
        event_queue: asyncio.Queue[object] = asyncio.Queue()

        async def _pump_provider_stream() -> None:
            try:
                async for item in self.ai_provider.stream_response(ai_req, is_cancelled=is_disconnected):
                    await event_queue.put(item)
            except BaseException as exc:
                await event_queue.put(exc)
            finally:
                await event_queue.put(sentinel)

        pump_task = asyncio.create_task(_pump_provider_stream())

        try:
            while True:
                try:
                    item = await asyncio.wait_for(event_queue.get(), timeout=15.0)
                except TimeoutError:
                    if await is_disconnected():
                        pump_task.cancel()
                        break
                    yield ": keepalive\n\n"
                    continue

                if item is sentinel:
                    break
                if isinstance(item, BaseException):
                    raise item
                event = item
                if event.kind == "start":
                    interaction_id = event.interaction_id or interaction_id
                elif event.kind == "delta" and event.delta:
                    accumulated.append(event.delta)
                    yield _sse_frame("token", {"delta": event.delta})
                elif event.kind == "tool_call" and event.tool_call:
                    pending_tool_calls.append(event.tool_call)
                    yield _sse_frame("tool_call", event.tool_call)
                elif event.kind == "complete":
                    interaction_id = event.interaction_id or interaction_id
                    if event.usage is not None:
                        usage = event.usage
                elif event.kind == "error":
                    partial_text = "".join(accumulated)
                    is_cancel = event.error_code == "cancelled"
                    assistant_msg.content = partial_text
                    assistant_msg.status = "cancelled" if is_cancel else "failed"
                    assistant_msg.error_code = event.error_code
                    assistant_msg.error_message = event.error_message
                    conv.updated_at = utc_now()
                    await self.db.commit()
                    yield _sse_frame(
                        "error",
                        {
                            "code": event.error_code or "stream_error",
                            "message": event.error_message or "Stream interrupted.",
                            "partial_content": partial_text,
                            "status": assistant_msg.status,
                            "assistant_message_id": str(assistant_msg.id),
                        },
                    )
                    return

            # If model emitted function calls during stream, run controlled tool cycle
            final_text = "".join(accumulated)
            if pending_tool_calls:
                async def _tool_exec(tool_name: str, args: dict[str, Any]) -> dict[str, Any]:
                    ctx = ToolContext(
                        user_id=user.id,
                        db=self.db,
                        conversation_id=conv.id,
                        memory_enabled=prefs.memory_enabled,
                        refresh_integration_enabled=self.settings.refresh_app_integration_enabled,
                        refresh_user_consented=prefs.refresh_integration_consent,
                        refresh_api_base_url=self.settings.refresh_app_api_base_url,
                        confirmed=False,
                    )
                    res = await self.tool_registry.execute_tool(name=tool_name, raw_arguments=args, ctx=ctx)
                    return {"status": res.status, "result": res.result, "error": res.error}

                try:
                    tool_res = await self.ai_provider.execute_tool_cycle(ai_req, _tool_exec)
                    for call in tool_res.tool_calls:
                        yield _sse_frame("tool_result", call)
                    if tool_res.text:
                        if final_text.strip():
                            chunk_to_emit = f"\n\n{tool_res.text.lstrip()}"
                            final_text = f"{final_text.rstrip()}{chunk_to_emit}"
                        else:
                            chunk_to_emit = tool_res.text
                            final_text = tool_res.text
                        yield _sse_frame("token", {"delta": chunk_to_emit})
                    total_in = usage.input_tokens + tool_res.usage.input_tokens
                    total_out = usage.output_tokens + tool_res.usage.output_tokens
                    total_thought = usage.thought_tokens + tool_res.usage.thought_tokens
                    total_cached = usage.cached_tokens + tool_res.usage.cached_tokens
                    usage = TokenUsageSummary(
                        input_tokens=total_in,
                        output_tokens=total_out,
                        thought_tokens=total_thought,
                        cached_tokens=total_cached,
                        total_tokens=total_in + total_out + total_thought,
                        estimated_cost_usd=estimate_cost_usd(self.settings.gemini_model, total_in, total_out),
                    )
                    interaction_id = tool_res.interaction_id or interaction_id
                except AIProviderError as exc:
                    assistant_msg.content = final_text
                    assistant_msg.status = "failed"
                    assistant_msg.error_code = exc.code
                    assistant_msg.error_message = exc.message
                    await self.db.commit()
                    yield _sse_frame(
                        "error",
                        {
                            "code": exc.code,
                            "message": exc.message,
                            "partial_content": final_text,
                            "status": "failed",
                            "assistant_message_id": str(assistant_msg.id),
                        },
                    )
                    return

            if await is_disconnected():
                assistant_msg.content = final_text
                assistant_msg.status = "cancelled"
                assistant_msg.error_code = "cancelled"
                assistant_msg.error_message = "Client disconnected before completion."
                await self.db.commit()
                return

            latency_ms = int((time.monotonic() - start) * 1000)
            if usage.total_tokens == 0 and final_text:
                in_est = max(1, (len(user_msg.content) + 3) // 4)
                out_est = max(1, (len(final_text) + 3) // 4)
                usage = TokenUsageSummary(
                    input_tokens=in_est,
                    output_tokens=out_est,
                    total_tokens=in_est + out_est,
                    estimated_cost_usd=estimate_cost_usd(self.settings.gemini_model, in_est, out_est),
                )

            assistant_msg.content = final_text
            assistant_msg.status = "completed"
            assistant_msg.model = self.settings.gemini_model
            assistant_msg.token_usage = {
                "input_tokens": usage.input_tokens,
                "output_tokens": usage.output_tokens,
                "total_tokens": usage.total_tokens,
                "latency_ms": latency_ms,
                "estimated_cost_usd": str(usage.estimated_cost_usd),
            }
            if interaction_id:
                conv.last_interaction_id = interaction_id
            conv.updated_at = utc_now()

            await self.usage_repo.record_usage(
                user_id=user.id,
                conversation_id=conv.id,
                provider=self.ai_provider.provider_name,
                model=self.settings.gemini_model,
                input_tokens=usage.input_tokens,
                output_tokens=usage.output_tokens,
                estimated_cost=usage.estimated_cost_usd,
                latency_ms=latency_ms,
            )
            candidates = await self._suggest_memories(
                user_id=user.id,
                prompt=user_msg.content,
                should_suggest=should_suggest,
            )
            await self.db.commit()

            yield _sse_frame(
                "message_done",
                {
                    "conversation_title": conv.title,
                    "assistant_message": MessageResponse.model_validate(assistant_msg).model_dump(mode="json"),
                    "memory_candidates": [c.model_dump(mode="json") for c in candidates],
                },
            )
        except asyncio.CancelledError:
            assistant_msg.content = "".join(accumulated)
            assistant_msg.status = "cancelled"
            assistant_msg.error_code = "cancelled"
            assistant_msg.error_message = "Client disconnected before completion."
            conv.updated_at = utc_now()
            try:
                await asyncio.shield(self.db.commit())
            except Exception:
                pass
            raise
        except Exception:
            partial_text = "".join(accumulated)
            assistant_msg.content = partial_text
            assistant_msg.status = "failed"
            assistant_msg.error_code = "stream_error"
            assistant_msg.error_message = "Stream interrupted unexpectedly."
            conv.updated_at = utc_now()
            await self.db.commit()
            yield _sse_frame(
                "error",
                {
                    "code": "stream_error",
                    "message": "Stream interrupted unexpectedly.",
                    "partial_content": partial_text,
                    "status": "failed",
                    "assistant_message_id": str(assistant_msg.id),
                },
            )
        finally:
            if not pump_task.done():
                pump_task.cancel()
                try:
                    await pump_task
                except BaseException:
                    pass
