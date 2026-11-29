import asyncio

import pytest
from sqlalchemy.dialects import postgresql

from app.core.config import Settings
from app.database.session import prepare_async_database_url
from app.models.entities import DeviceSlot
from app.security.firebase_auth import AuthenticatedIdentity


@pytest.mark.asyncio
async def test_global_20_device_cap_idempotency_revocation_and_blocking(test_ctx) -> None:
    client = test_ctx["client"]
    verifier = test_ctx["verifier"]

    # Seed already registered 2/20 active devices; check idempotency on Alpha's existing install
    idem = await client.post(
        "/api/v1/devices/enroll",
        headers={"Authorization": "Bearer token-user-a"},
        json={"installation_id": test_ctx["default_install_id"], "display_name": "Alpha Primary"},
    )
    assert idem.status_code == 200
    assert idem.json()["already_registered"] is True
    assert idem.json()["capacity"]["active_devices"] == 2
    assert idem.json()["capacity"]["max_devices"] == 20

    # Enroll 18 more distinct devices across extra users until global capacity hits 20/20
    verifier.tokens["token-admin"] = AuthenticatedIdentity(
        firebase_uid="uid_admin",
        email="admin@refresh.example",
        display_name="Admin User",
        email_verified=True,
    )
    verifier.tokens["token-user-c"] = AuthenticatedIdentity(
        firebase_uid="uid_gamma",
        email="gamma@refresh.example",
        display_name="Gamma User",
        email_verified=True,
    )

    enrolled_ids: list[tuple[str, str, str]] = []
    for i in range(3, 21):
        tok = "token-user-a" if i % 2 == 0 else "token-user-c"
        install_id = f"install-slot-device-{i:04d}"
        res = await client.post(
            "/api/v1/devices/enroll",
            headers={"Authorization": f"Bearer {tok}"},
            json={"installation_id": install_id, "display_name": f"Device {i}", "platform": "android"},
        )
        assert res.status_code == 200, res.text
        data = res.json()
        assert data["already_registered"] is False
        assert data["capacity"]["active_devices"] == i
        enrolled_ids.append((tok, install_id, data["device"]["id"]))

    # 21st unique device MUST be rejected cleanly with DEVICE_LIMIT_REACHED
    overflow_install = "install-slot-device-0021"
    overflow = await client.post(
        "/api/v1/devices/enroll",
        headers={"Authorization": "Bearer token-user-c"},
        json={"installation_id": overflow_install, "display_name": "Device 21"},
    )
    assert overflow.status_code == 403
    assert overflow.json()["error"]["code"] == "DEVICE_LIMIT_REACHED"
    assert "20 registered devices" in overflow.json()["error"]["message"]

    # Existing active devices continue working normally at 20/20 full capacity
    ok_conv = await client.post(
        "/api/v1/conversations",
        headers={"Authorization": "Bearer token-user-a", "X-Device-Install-Id": test_ctx["default_install_id"]},
        json={"title": "At Full Capacity"},
    )
    assert ok_conv.status_code == 201

    # Unregistered device CANNOT access private endpoints (conversations, memory, settings, tools, usage, feedback)
    unreg_headers = {"Authorization": "Bearer token-user-c", "X-Device-Install-Id": overflow_install}
    for method, path, body in (
        ("GET", "/api/v1/conversations", None),
        ("GET", "/api/v1/memories", None),
        ("GET", "/api/v1/settings", None),
        ("GET", "/api/v1/tools", None),
        ("GET", "/api/v1/usage/summary", None),
        ("POST", "/api/v1/feedback", {"rating": 5}),
    ):
        resp = await client.request(method, path, headers=unreg_headers, json=body)
        assert resp.status_code == 403, (method, path, resp.text)
        assert resp.json()["error"]["code"] == "DEVICE_NOT_REGISTERED"

    # Normal user CANNOT revoke another user's device and CANNOT call admin endpoints
    target_tok, target_install, target_dev_id = enrolled_ids[0]  # slot 3
    other_tok = "token-user-b"
    assert (await client.delete(f"/api/v1/devices/{target_dev_id}", headers={"Authorization": f"Bearer {other_tok}"})).status_code == 404
    assert (await client.get("/api/v1/admin/devices", headers={"Authorization": "Bearer token-user-a"})).status_code == 403
    assert (
        await client.post(
            f"/api/v1/admin/devices/{target_dev_id}/revoke",
            headers={"Authorization": "Bearer token-user-a"},
            json={"reason": "spoof"},
        )
    ).status_code == 403

    # Owner revokes own device -> frees 1 slot -> rejected on private routes with DEVICE_REVOKED
    self_revoke = await client.delete(
        f"/api/v1/devices/{target_dev_id}",
        headers={"Authorization": f"Bearer {target_tok}"},
    )
    assert self_revoke.status_code == 200
    assert self_revoke.json()["status"] == "revoked"
    assert self_revoke.json()["slot_number"] is None

    revoked_call = await client.get(
        "/api/v1/conversations",
        headers={"Authorization": f"Bearer {target_tok}", "X-Device-Install-Id": target_install},
    )
    assert revoked_call.status_code == 403
    assert revoked_call.json()["error"]["code"] == "DEVICE_REVOKED"

    # Now slot is free -> Device #21 can register cleanly (back to 20/20)!
    now_ok = await client.post(
        "/api/v1/devices/enroll",
        headers={"Authorization": "Bearer token-user-c"},
        json={"installation_id": overflow_install, "display_name": "Device 21"},
    )
    assert now_ok.status_code == 200
    assert now_ok.json()["capacity"]["active_devices"] == 20
    dev21_id = now_ok.json()["device"]["id"]

    # Admin inspects all 20 active devices + audit log and revokes+blocks Device 21
    admin_list = await client.get("/api/v1/admin/devices", headers={"Authorization": "Bearer token-admin"})
    assert admin_list.status_code == 200
    assert admin_list.json()["capacity"]["active_devices"] == 20

    admin_revoke = await client.post(
        f"/api/v1/admin/devices/{dev21_id}/revoke",
        headers={"Authorization": "Bearer token-admin"},
        json={"block": True, "reason": "Unauthorized test install"},
    )
    assert admin_revoke.status_code == 200
    assert admin_revoke.json()["status"] == "blocked"

    blocked_retry = await client.post(
        "/api/v1/devices/enroll",
        headers={"Authorization": "Bearer token-user-c"},
        json={"installation_id": overflow_install, "display_name": "Blocked Device"},
    )
    assert blocked_retry.status_code == 403
    assert blocked_retry.json()["error"]["code"] == "DEVICE_REVOKED"

    audits = await client.get("/api/v1/admin/devices/audit", headers={"Authorization": "Bearer token-admin"})
    assert audits.status_code == 200
    actions = {a["action"] for a in audits.json()["items"]}
    assert {"enroll_success", "enroll_rejected_limit", "revoke_self", "block_admin"}.issubset(actions)


@pytest.mark.asyncio
async def test_concurrent_enrollment_competing_for_final_slot_never_exceeds_20(test_ctx) -> None:
    client = test_ctx["client"]
    verifier = test_ctx["verifier"]

    # Fill slots 3..19 (leaving ONLY slot 20 available)
    for i in range(3, 20):
        tok = f"token-race-seed-{i}"
        verifier.tokens[tok] = AuthenticatedIdentity(
            firebase_uid=f"uid_seed_{i}",
            email=f"seed{i}@refresh.example",
            email_verified=True,
        )
        res = await client.post(
            "/api/v1/devices/enroll",
            headers={"Authorization": f"Bearer {tok}"},
            json={"installation_id": f"seed-race-install-{i:04d}"},
        )
        assert res.status_code == 200

    # Launch 6 concurrent requests competing simultaneously for the 20th and final slot
    racers = []
    for j in range(1, 7):
        tok = f"token-racer-{j}"
        verifier.tokens[tok] = AuthenticatedIdentity(
            firebase_uid=f"uid_racer_{j}",
            email=f"racer{j}@refresh.example",
            email_verified=True,
        )
        racers.append((tok, f"racer-install-id-{j:04d}"))

    responses = await asyncio.gather(
        *[
            client.post(
                "/api/v1/devices/enroll",
                headers={"Authorization": f"Bearer {tok}"},
                json={"installation_id": inst, "display_name": "Racer Phone"},
            )
            for tok, inst in racers
        ]
    )
    statuses = [r.status_code for r in responses]
    assert statuses.count(200) == 1
    assert statuses.count(403) == 5
    for r in responses:
        if r.status_code == 403:
            assert r.json()["error"]["code"] == "DEVICE_LIMIT_REACHED"


@pytest.mark.asyncio
async def test_ai_device_rpm_daily_limit_and_concurrency_cap(test_ctx) -> None:
    client = test_ctx["client"]
    settings = test_ctx["settings"]
    headers = {"Authorization": "Bearer token-user-a"}

    conv = (await client.post("/api/v1/conversations", headers=headers, json={"title": "Quota Test"})).json()
    conv_id = conv["id"]

    # 1. Per-device RPM cap (set temporarily to 2 for test)
    settings.ai_device_rpm = 2
    r1 = await client.post(f"/api/v1/conversations/{conv_id}/messages", headers=headers, json={"content": "Hi 1"})
    r2 = await client.post(f"/api/v1/conversations/{conv_id}/messages", headers=headers, json={"content": "Hi 2"})
    r3 = await client.post(f"/api/v1/conversations/{conv_id}/messages", headers=headers, json={"content": "Hi 3"})
    assert r1.status_code == 200
    assert r2.status_code == 200
    assert r3.status_code == 429
    assert r3.json()["error"]["code"] == "AI_QUOTA_EXCEEDED"

    # 2. Per-user daily quota enforcement
    settings.ai_device_rpm = 100
    settings.ai_user_daily_limit = 2
    r4 = await client.post(f"/api/v1/conversations/{conv_id}/messages", headers=headers, json={"content": "Hi 4"})
    assert r4.status_code == 429
    assert r4.json()["error"]["code"] == "AI_QUOTA_EXCEEDED"
    assert "free AI usage limit" in r4.json()["error"]["message"]

    # 3. Concurrent stream semaphore exhausted returns 429 cleanly
    settings.ai_user_daily_limit = 100
    sem = test_ctx["semaphore"]
    for _ in range(settings.ai_max_concurrent_streams):
        await sem.acquire()
    try:
        r5 = await client.post(
            f"/api/v1/conversations/{conv_id}/stream",
            headers=headers,
            json={"content": "Should hit concurrency cap"},
        )
        assert r5.status_code == 429
        assert r5.json()["error"]["code"] == "AI_QUOTA_EXCEEDED"
    finally:
        for _ in range(settings.ai_max_concurrent_streams):
            sem.release()


@pytest.mark.asyncio
async def test_readiness_503_neon_tls_url_and_prod_validation(test_ctx, tmp_path) -> None:
    client = test_ctx["client"]

    # Broken DB triggers HTTP 503 on /ready
    app = test_ctx["app"]
    from app.database.session import get_db_session

    class _FailingSession:
        async def execute(self, *_a, **_kw):
            raise RuntimeError("DB down")

    orig_override = app.dependency_overrides[get_db_session]
    app.dependency_overrides[get_db_session] = lambda: _FailingSession()
    try:
        ready_fail = await client.get("/ready")
        assert ready_fail.status_code == 503
        assert ready_fail.json()["status"] == "degraded"
        assert ready_fail.json()["database"] == "error"
    finally:
        app.dependency_overrides[get_db_session] = orig_override

    # Neon TLS URL normalization strips sslmode/channel_binding into asyncpg connect_args
    neon_url = "postgresql://user:pass@ep-demo-pooler.ap-southeast-1.aws.neon.tech/neondb?sslmode=require&channel_binding=require"
    norm_url, c_args = prepare_async_database_url(neon_url)
    assert norm_url.startswith("postgresql+asyncpg://user:pass@ep-demo-pooler.ap-southeast-1.aws.neon.tech/neondb")
    assert "sslmode" not in norm_url
    assert "channel_binding" not in norm_url
    assert "ssl" in c_args
    assert c_args["statement_cache_size"] == 0

    direct_url = "postgresql://user:pass@ep-demo.ap-southeast-1.aws.neon.tech/neondb?sslmode=require"
    _, direct_args = prepare_async_database_url(direct_url)
    assert "ssl" in direct_args
    assert "statement_cache_size" not in direct_args

    # PostgreSQL partial unique index & CheckConstraint SQL compile cleanly
    ddl = str(DeviceSlot.__table__.constraints)
    assert "ck_device_slots_range" in ddl
    pg_sql = str(DeviceSlot.__table__.columns["slot_number"].type.compile(dialect=postgresql.dialect()))
    assert pg_sql

    # Production config fail-fast check rejects insecure dev defaults
    with pytest.raises(RuntimeError):
        Settings(
            _env_file=None,
            environment="production",
            gemini_api_key=None,
        ).validate_production_config()

    # Production config rejects missing/unreadable Firebase credentials file even when project ID is set
    missing_sa = tmp_path / "missing-sa.json"
    with pytest.raises(RuntimeError, match="FIREBASE_CREDENTIALS_PATH"):
        Settings(
            _env_file=None,
            environment="production",
            gemini_api_key="test-gemini-placeholder",
            database_url="postgresql+asyncpg://u:p@ep-demo-pooler.ap-southeast-1.aws.neon.tech/neondb?sslmode=require",
            device_id_hash_secret="0123456789abcdef",
            allowed_origins="https://refresh-ai-backend.onrender.com",
            firebase_project_id="refresh-ai-9f85c",
            firebase_credentials_path=str(missing_sa),
        ).validate_production_config()

    assert (
        Settings(_env_file=None, environment="production", firebase_project_id="refresh-ai-9f85c")
        .firebase_credentials_configured
        is False
    )

    valid_sa = tmp_path / "firebase-sa.json"
    valid_sa.write_text("{}", encoding="utf-8")
    valid_prod = Settings(
        _env_file=None,
        environment="production",
        gemini_api_key="test-gemini-placeholder",
        database_url="postgresql+asyncpg://u:p@ep-demo-pooler.ap-southeast-1.aws.neon.tech/neondb?sslmode=require",
        device_id_hash_secret="0123456789abcdef",
        allowed_origins="https://refresh-ai-backend.onrender.com",
        firebase_project_id="refresh-ai-9f85c",
        firebase_credentials_path=str(valid_sa),
    )
    valid_prod.validate_production_config()
    assert valid_prod.firebase_credentials_configured is True


@pytest.mark.asyncio
async def test_trusted_host_allows_internal_probes_and_blocks_forged_api_hosts() -> None:
    import httpx

    from app.main import create_app

    cfg = Settings(
        environment="test",
        trusted_hosts="*.onrender.com",
    )
    app = create_app(cfg)
    transport = httpx.ASGITransport(app=app)
    async with httpx.AsyncClient(transport=transport, base_url="http://10.0.0.15:8000") as probe_client:
        health_ok = await probe_client.get("/health")
        assert health_ok.status_code == 200
        api_blocked = await probe_client.get("/api/v1/auth/me")
        assert api_blocked.status_code == 400
    async with httpx.AsyncClient(
        transport=transport,
        base_url="https://refresh-ai-backend.onrender.com",
    ) as allowed_client:
        api_not_host_blocked = await allowed_client.get("/api/v1/auth/me")
        assert api_not_host_blocked.status_code == 401

