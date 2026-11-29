import json

import pytest


def _parse_sse(raw: str) -> list[tuple[str, dict]]:
    events: list[tuple[str, dict]] = []
    for block in raw.strip().split("\n\n"):
        if not block.strip():
            continue
        ev_name = "message"
        data_str = "{}"
        for line in block.splitlines():
            if line.startswith("event:"):
                ev_name = line.split(":", 1)[1].strip()
            elif line.startswith("data:"):
                data_str = line.split(":", 1)[1].strip()
        events.append((ev_name, json.loads(data_str)))
    return events


@pytest.mark.asyncio
async def test_conversation_crud_pagination_search_and_streaming(test_ctx) -> None:
    client = test_ctx["client"]
    ai = test_ctx["ai"]
    headers = {"Authorization": "Bearer token-user-a"}

    # Create multiple conversations and verify search + pagination
    c1 = (await client.post("/api/v1/conversations", headers=headers, json={"title": "Workout Split"})).json()
    c2 = (await client.post("/api/v1/conversations", headers=headers, json={"title": "FastAPI Architecture"})).json()
    await client.patch(f"/api/v1/conversations/{c1['id']}", headers=headers, json={"status": "archived"})

    active = (await client.get("/api/v1/conversations?status=active", headers=headers)).json()
    assert len(active["items"]) == 1
    assert active["items"][0]["id"] == c2["id"]

    search = (await client.get("/api/v1/conversations?search=FastAPI", headers=headers)).json()
    assert search["pagination"]["total"] == 1

    # Stream message via SSE and verify persistence
    ai.next_chunks = ["Use ", "clean ", "layers."]
    stream_res = await client.post(
        f"/api/v1/conversations/{c2['id']}/stream",
        headers=headers,
        json={"content": "How should I structure FastAPI?", "client_request_id": "req-1"},
    )
    assert stream_res.status_code == 200
    events = _parse_sse(stream_res.text)
    event_names = [name for name, _ in events]
    assert event_names[0] == "message_start"
    assert "token" in event_names
    assert event_names[-1] == "message_done"
    tokens = "".join(data["delta"] for name, data in events if name == "token")
    assert tokens == "Use clean layers."

    # Idempotent retry with same client_request_id does NOT duplicate messages
    retry_res = await client.post(
        f"/api/v1/conversations/{c2['id']}/stream",
        headers=headers,
        json={"content": "How should I structure FastAPI?", "client_request_id": "req-1"},
    )
    assert retry_res.status_code == 200
    detail = (await client.get(f"/api/v1/conversations/{c2['id']}", headers=headers)).json()
    assert len(detail["messages"]) == 2
    assert detail["messages"][1]["content"] == "Use clean layers."
    assert detail["messages"][1]["status"] == "completed"

    # Mid-stream failure persists partial output cleanly with status='failed'
    ai.next_chunks = ["Partial ", "answer ", "here"]
    ai.fail_mid_stream = True
    fail_res = await client.post(
        f"/api/v1/conversations/{c2['id']}/stream",
        headers=headers,
        json={"content": "Another question", "client_request_id": "req-2"},
    )
    fail_events = _parse_sse(fail_res.text)
    assert fail_events[-1][0] == "error"
    assert fail_events[-1][1]["partial_content"] == "Partial "
    assert fail_events[-1][1]["status"] == "failed"

    # Retry failed req-2 succeeds without creating duplicate user message
    ai.next_chunks = ["Recovered full answer."]
    recover_res = await client.post(
        f"/api/v1/conversations/{c2['id']}/stream",
        headers=headers,
        json={"content": "Another question", "client_request_id": "req-2"},
    )
    recover_events = _parse_sse(recover_res.text)
    assert recover_events[-1][0] == "message_done"
    detail_after = (await client.get(f"/api/v1/conversations/{c2['id']}", headers=headers)).json()
    assert len(detail_after["messages"]) == 4
    assert detail_after["messages"][3]["content"] == "Recovered full answer."

    # Context window respects CONTEXT_MAX_MESSAGES=4
    ai.next_reply = "Noted."
    for idx in range(5):
        await client.post(
            f"/api/v1/conversations/{c2['id']}/messages",
            headers=headers,
            json={"content": f"Turn {idx}"},
        )
    assert len(ai.requests[-1].history) <= 4
    # Usage summary reflects all generated messages
    usage = (await client.get("/api/v1/usage/summary", headers=headers)).json()
    assert usage["total_requests"] == 7
    assert usage["total_tokens"] > 0

    # Normal "Explain ..." learning prompt must not extract bogus communication_preferences memory
    from app.memory.extractor import extract_memory_candidates

    assert extract_memory_candidates("Explain clean repository and service layering in FastAPI.") == []

    # Streaming emits updated conversation_title on first turn
    c3 = (await client.post("/api/v1/conversations", headers=headers, json={})).json()
    ai.next_chunks = ["Planned."]
    titled_res = await client.post(
        f"/api/v1/conversations/{c3['id']}/stream",
        headers=headers,
        json={"content": "Build my Monday strength training checklist", "client_request_id": "req-title-1"},
    )
    titled_events = _parse_sse(titled_res.text)
    assert titled_events[-1][0] == "message_done"
    assert titled_events[-1][1]["conversation_title"] == "Build my Monday strength training checklist"

