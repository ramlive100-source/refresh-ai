from types import SimpleNamespace

import httpx
import pytest
from google.genai import _interactions as genai_interactions
from pydantic import BaseModel

from app.ai.gemini_adapter import GeminiInteractionsAdapter
from app.ai.interface import AIGenerationRequest, AIProviderError, ChatTurn, ToolSpec
from app.core.config import Settings


class _MockPlan(BaseModel):
    title: str
    steps: list[str]


class _FakeAsyncInteractions:
    def __init__(self) -> None:
        self.calls: list[dict] = []
        self.responses: list[object] = []

    async def create(self, **kwargs):
        self.calls.append(kwargs)
        nxt = self.responses.pop(0)
        if isinstance(nxt, Exception):
            raise nxt
        if callable(nxt):
            return nxt()
        return nxt


class _FakeClient:
    def __init__(self) -> None:
        self.interactions = _FakeAsyncInteractions()
        self.aio = SimpleNamespace(interactions=self.interactions)


@pytest.mark.asyncio
async def test_gemini_adapter_missing_api_key_raises_normalized_error() -> None:
    adapter = GeminiInteractionsAdapter(Settings(environment="test", gemini_api_key=None))
    assert not adapter.is_configured
    with pytest.raises(AIProviderError) as exc_info:
        await adapter.generate_response(AIGenerationRequest(prompt="Hello"))
    assert exc_info.value.code == "provider_not_configured"


@pytest.mark.asyncio
async def test_gemini_adapter_generate_response_and_usage() -> None:
    client = _FakeClient()
    client.interactions.responses.append(
        SimpleNamespace(
            id="int_123",
            output_text="Here is a structured workout plan.",
            steps=[],
            usage=SimpleNamespace(
                total_input_tokens=42,
                total_output_tokens=88,
                total_thought_tokens=5,
                total_cached_tokens=0,
                total_tokens=135,
            ),
        )
    )
    adapter = GeminiInteractionsAdapter(
        Settings(environment="test", gemini_model="gemini-2.5-flash"),
        client=client,
    )
    res = await adapter.generate_response(
        AIGenerationRequest(
            prompt="Plan my morning workout",
            history=[ChatTurn(role="user", content="Hi"), ChatTurn(role="model", content="Hello!")],
            system_instruction="Be helpful.",
        )
    )
    assert res.text == "Here is a structured workout plan."
    assert res.interaction_id == "int_123"
    assert res.usage.input_tokens == 42
    assert res.usage.output_tokens == 88
    assert res.usage.total_tokens == 135
    sent = client.interactions.calls[0]
    assert sent["model"] == "gemini-2.5-flash"
    assert sent["system_instruction"] == "Be helpful."
    assert len(sent["input"]) == 3


@pytest.mark.asyncio
async def test_gemini_adapter_streams_text_and_hides_thoughts() -> None:
    async def fake_stream():
        yield SimpleNamespace(event_type="interaction.created", interaction=SimpleNamespace(id="int_s1"))
        yield SimpleNamespace(
            event_type="step.delta",
            delta=SimpleNamespace(type="thought_summary", text="SECRET CHAIN OF THOUGHT"),
        )
        yield SimpleNamespace(
            event_type="step.delta",
            delta=SimpleNamespace(type="text", text="Hello "),
        )
        yield SimpleNamespace(
            event_type="interaction.completed",
            interaction=SimpleNamespace(id="int_s1", status="requires_continuation", usage=None),
        )
        yield SimpleNamespace(
            event_type="step.delta",
            delta=SimpleNamespace(type="text", text="world!"),
        )
        yield SimpleNamespace(
            event_type="interaction.completed",
            interaction=SimpleNamespace(
                id="int_s1",
                status="completed",
                usage=SimpleNamespace(total_input_tokens=10, total_output_tokens=20, total_tokens=30),
            ),
        )

    client = _FakeClient()
    client.interactions.responses.append(lambda: fake_stream())
    adapter = GeminiInteractionsAdapter(Settings(environment="test"), client=client)

    events = [ev async for ev in adapter.stream_response(AIGenerationRequest(prompt="Say hello"))]
    deltas = [ev.delta for ev in events if ev.kind == "delta"]
    assert "".join(deltas) == "Hello world!"
    assert "SECRET CHAIN OF THOUGHT" not in "".join(deltas)
    complete = [ev for ev in events if ev.kind == "complete"]
    assert len(complete) == 1
    assert complete[0].usage is not None
    assert complete[0].usage.total_tokens == 30


@pytest.mark.asyncio
async def test_gemini_adapter_structured_output_and_tool_cycle() -> None:
    client = _FakeClient()
    client.interactions.responses.append(
        SimpleNamespace(
            id="int_json",
            output_text='{"title": "Focus Sprint", "steps": ["25m timer", "5m break"]}',
            steps=[],
            usage=SimpleNamespace(total_input_tokens=15, total_output_tokens=25, total_tokens=40),
        )
    )
    adapter = GeminiInteractionsAdapter(Settings(environment="test"), client=client)
    parsed, result = await adapter.generate_structured_output(
        AIGenerationRequest(prompt="Make a focus plan"),
        _MockPlan,
    )
    assert isinstance(parsed, _MockPlan)
    assert parsed.title == "Focus Sprint"
    fmt = client.interactions.calls[0]["response_format"]
    assert fmt["type"] == "text"
    assert fmt["mime_type"] == "application/json"
    assert "properties" in fmt["schema"]

    # Tool cycle: round 1 requests function_call, round 2 returns final answer
    client.interactions.responses.append(
        SimpleNamespace(
            id="int_t1",
            output_text="",
            steps=[
                SimpleNamespace(type="function_call", id="fc_1", name="calculator", arguments={"expression": "6 * 7"})
            ],
            usage=SimpleNamespace(total_input_tokens=12, total_output_tokens=8, total_tokens=20),
        )
    )
    client.interactions.responses.append(
        SimpleNamespace(
            id="int_t2",
            output_text="The answer is 42.",
            steps=[
                SimpleNamespace(type="model_output", content=[SimpleNamespace(type="text", text="The answer is 42.")])
            ],
            usage=SimpleNamespace(total_input_tokens=22, total_output_tokens=10, total_tokens=32),
        )
    )

    async def fake_exec(name: str, args: dict):
        assert name == "calculator"
        assert args == {"expression": "6 * 7"}
        return {"result": 42}

    tool_res = await adapter.execute_tool_cycle(
        AIGenerationRequest(
            prompt="What is 6*7?",
            tools=[ToolSpec(name="calculator", description="calc", parameters={"type": "object"})],
        ),
        fake_exec,
    )
    assert tool_res.text == "The answer is 42."
    assert len(tool_res.tool_calls) == 1
    assert tool_res.usage.input_tokens == 34
    assert tool_res.usage.output_tokens == 18


@pytest.mark.asyncio
async def test_gemini_adapter_retries_transient_error() -> None:
    client = _FakeClient()
    client.interactions.responses.append(TimeoutError("transient timeout"))
    client.interactions.responses.append(
        SimpleNamespace(
            id="int_retry_ok",
            output_text="Recovered cleanly.",
            steps=[],
            usage=SimpleNamespace(total_input_tokens=5, total_output_tokens=5, total_tokens=10),
        )
    )
    adapter = GeminiInteractionsAdapter(Settings(environment="test", ai_max_retries=1), client=client)
    res = await adapter.generate_response(AIGenerationRequest(prompt="Ping"))
    assert res.text == "Recovered cleanly."
    assert len(client.interactions.calls) == 2


@pytest.mark.asyncio
async def test_gemini_adapter_stream_arguments_delta_and_failed_status() -> None:
    async def tool_delta_stream():
        yield SimpleNamespace(event_type="interaction.created", interaction=SimpleNamespace(id="int_td"))
        yield SimpleNamespace(
            event_type="step.start",
            index=0,
            step=SimpleNamespace(type="function_call", id="fc_delta", name="calculator", arguments={}),
        )
        yield SimpleNamespace(
            event_type="step.delta",
            index=0,
            delta=SimpleNamespace(type="arguments_delta", arguments='{"expression":'),
        )
        yield SimpleNamespace(
            event_type="step.delta",
            index=0,
            delta=SimpleNamespace(type="arguments_delta", arguments='"9+1"}'),
        )
        yield SimpleNamespace(event_type="step.stop", index=0)
        yield SimpleNamespace(
            event_type="interaction.completed",
            interaction=SimpleNamespace(id="int_td", status="completed", usage=None),
        )

    client = _FakeClient()
    client.interactions.responses.append(lambda: tool_delta_stream())
    adapter = GeminiInteractionsAdapter(Settings(environment="test"), client=client)
    events = [ev async for ev in adapter.stream_response(AIGenerationRequest(prompt="Calc 9+1"))]
    tool_events = [ev for ev in events if ev.kind == "tool_call"]
    assert len(tool_events) == 1
    assert tool_events[0].tool_call == {
        "id": "fc_delta",
        "name": "calculator",
        "arguments": {"expression": "9+1"},
    }

    client.interactions.responses.append(
        SimpleNamespace(
            id="int_fail",
            status="failed",
            output_text="",
            steps=[],
            errors=[SimpleNamespace(code="safety_blocked", message="Blocked response")],
            usage=None,
        )
    )
    with pytest.raises(AIProviderError) as exc_info:
        await adapter.generate_response(AIGenerationRequest(prompt="Test failure"))
    assert exc_info.value.code == "safety_blocked"


@pytest.mark.asyncio
async def test_gemini_adapter_normalizes_interactions_sdk_errors_and_redacts_secrets() -> None:
    req = httpx.Request("POST", "https://generativelanguage.googleapis.com/v1beta/interactions")

    # APITimeoutError triggers transient retry then surfaces normalized 504 timeout
    timeout_client = _FakeClient()
    timeout_client.interactions.responses.append(genai_interactions.APITimeoutError(req))
    timeout_client.interactions.responses.append(genai_interactions.APITimeoutError(req))
    timeout_adapter = GeminiInteractionsAdapter(
        Settings(environment="test", ai_max_retries=1),
        client=timeout_client,
    )
    with pytest.raises(AIProviderError) as timeout_exc:
        await timeout_adapter.generate_response(AIGenerationRequest(prompt="Timeout test"))
    assert timeout_exc.value.code == "timeout"
    assert timeout_exc.value.status_code == 504
    assert timeout_exc.value.retryable is True
    assert len(timeout_client.interactions.calls) == 2

    # 401 AuthenticationError fails immediately without retry
    auth_resp = httpx.Response(401, request=req)
    auth_client = _FakeClient()
    auth_client.interactions.responses.append(
        genai_interactions.AuthenticationError("Invalid API key AIzaSyFakeKey1234567890abcd", response=auth_resp, body=None)
    )
    auth_adapter = GeminiInteractionsAdapter(
        Settings(environment="test", ai_max_retries=2),
        client=auth_client,
    )
    with pytest.raises(AIProviderError) as auth_exc:
        await auth_adapter.generate_response(AIGenerationRequest(prompt="Auth test"))
    assert auth_exc.value.code == "provider_auth_error"
    assert auth_exc.value.retryable is False
    assert "AIzaSy" not in auth_exc.value.message
    assert len(auth_client.interactions.calls) == 1

    # 400 BadRequestError sanitizes any leaked key query parameter or AIza token
    bad_resp = httpx.Response(400, request=req)
    bad_client = _FakeClient()
    bad_client.interactions.responses.append(
        genai_interactions.BadRequestError(
            "Bad request at ?key=AIzaSyFakeKey1234567890abcd&alt=json",
            response=bad_resp,
            body=None,
        )
    )
    bad_adapter = GeminiInteractionsAdapter(Settings(environment="test", ai_max_retries=0), client=bad_client)
    with pytest.raises(AIProviderError) as bad_exc:
        await bad_adapter.generate_response(AIGenerationRequest(prompt="Bad req test"))
    assert bad_exc.value.code == "provider_request_error"
    assert "AIzaSy" not in bad_exc.value.message
    assert "[REDACTED]" in bad_exc.value.message


