import pytest


@pytest.mark.asyncio
async def test_memory_lifecycle_sensitivity_and_disable_setting(test_ctx) -> None:
    client = test_ctx["client"]
    ai = test_ctx["ai"]
    headers = {"Authorization": "Bearer token-user-a"}

    # Sensitive secrets are strictly blocked from memory storage
    for bad_secret in (
        "My password is SuperSecretPassword123!",
        "Here is my key AIzaSyDTestSecretKey1234567890abcd",
        "Card 4111 2222 3333 4444",
    ):
        res = await client.post(
            "/api/v1/memories",
            headers=headers,
            json={"category": "user_approved_facts", "content": bad_secret},
        )
        assert res.status_code == 422
        assert res.json()["error"]["code"] == "sensitive_memory_blocked"

    # Candidate suggestions created as unapproved; only approved memories reach AI context
    conv = (await client.post("/api/v1/conversations", headers=headers, json={"title": "Mem Test"})).json()
    msg_res = await client.post(
        f"/api/v1/conversations/{conv['id']}/messages",
        headers=headers,
        json={"content": "My goal is to lift weights 4 times per week."},
    )
    assert msg_res.status_code == 200
    candidates = msg_res.json()["memory_candidates"]
    assert len(candidates) == 1
    cand_id = candidates[0]["id"]

    # Before approval, candidate must NOT be injected into model prompt
    await client.post(
        f"/api/v1/conversations/{conv['id']}/messages",
        headers=headers,
        json={"content": "Hello"},
    )
    assert "lift weights 4 times per week" not in ai.requests[-1].system_instruction

    # Approve and edit candidate -> NOW injected into model prompt
    patch_res = await client.patch(
        f"/api/v1/memories/{cand_id}",
        headers=headers,
        json={"user_approved": True, "content": "Goal: Lift weights 4x weekly"},
    )
    assert patch_res.status_code == 200
    await client.post(
        f"/api/v1/conversations/{conv['id']}/messages",
        headers=headers,
        json={"content": "Suggest my schedule"},
    )
    assert "Goal: Lift weights 4x weekly" in ai.requests[-1].system_instruction

    # Disabling memory in settings immediately stops retrieval into AI context
    set_off = await client.patch("/api/v1/settings", headers=headers, json={"memory_enabled": False})
    assert set_off.status_code == 200
    assert set_off.json()["preferences"]["memory_enabled"] is False
    await client.post(
        f"/api/v1/conversations/{conv['id']}/messages",
        headers=headers,
        json={"content": "What do you remember?"},
    )
    assert "Goal: Lift weights 4x weekly" not in ai.requests[-1].system_instruction

    # Re-enable, delete single memory, and test clear-all
    await client.patch("/api/v1/settings", headers=headers, json={"memory_enabled": True})
    await client.post(
        "/api/v1/memories",
        headers=headers,
        json={"category": "personal_preferences", "content": "Prefers black coffee"},
    )
    filtered = (await client.get("/api/v1/memories?category=personal_preferences", headers=headers)).json()
    assert len(filtered["items"]) == 1

    assert (await client.delete(f"/api/v1/memories/{cand_id}", headers=headers)).status_code == 204
    cleared = (await client.delete("/api/v1/memories", headers=headers)).json()
    assert cleared["deleted_count"] == 1
    assert (await client.get("/api/v1/memories", headers=headers)).json()["items"] == []


@pytest.mark.asyncio
async def test_controlled_tools_security_and_limits(test_ctx) -> None:
    client = test_ctx["client"]
    headers = {"Authorization": "Bearer token-user-a"}

    tools_res = await client.get("/api/v1/tools", headers=headers)
    assert tools_res.status_code == 200
    tool_map = {t["name"]: t for t in tools_res.json()["tools"]}
    assert tool_map["calculator"]["enabled"] is True
    assert tool_map["refresh_app_data"]["enabled"] is False
    assert tool_map["refresh_app_data"]["requires_confirmation"] is True

    # Calculator evaluates valid math and rejects arbitrary code injection
    calc_ok = await client.post(
        "/api/v1/tools/calculator/execute",
        headers=headers,
        json={"arguments": {"expression": "sqrt(144) + 8 * 2"}},
    )
    assert calc_ok.status_code == 200
    assert calc_ok.json()["status"] == "completed"
    assert calc_ok.json()["result"]["result"] == 28.0

    calc_inj = await client.post(
        "/api/v1/tools/calculator/execute",
        headers=headers,
        json={"arguments": {"expression": "__import__('os').system('whoami')"}},
    )
    assert calc_inj.status_code == 200
    assert calc_inj.json()["status"] == "failed"

    # DateTime tool works with real timezone
    dt_res = await client.post(
        "/api/v1/tools/datetime_utils/execute",
        headers=headers,
        json={"arguments": {"timezone_name": "Asia/Kolkata"}},
    )
    assert dt_res.status_code == 200
    assert dt_res.json()["result"]["timezone"] == "Asia/Kolkata"

    # Disabled REFRESH future tool refuses execution cleanly (never fabricates metrics)
    refresh_res = await client.post(
        "/api/v1/tools/refresh_app_data/execute",
        headers=headers,
        json={"arguments": {"domain": "workouts"}, "confirmed": False},
    )
    assert refresh_res.status_code == 403
    assert refresh_res.json()["error"]["code"] == "tool_disabled"

    # Tool execution audit log persisted
    audits = (await client.get("/api/v1/tools/executions", headers=headers)).json()
    assert len(audits["items"]) >= 3

    # Request size limit (max_request_bytes=65536 in test_ctx)
    too_big = await client.post(
        "/api/v1/conversations",
        headers=headers,
        json={"title": "A" * 70000},
    )
    assert too_big.status_code == 413
    assert too_big.json()["error"]["code"] == "payload_too_large"

