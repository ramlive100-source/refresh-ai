import pytest
from firebase_admin import auth as firebase_admin_auth

from app.core.config import Settings
from app.security.firebase_auth import FirebaseTokenVerifier


@pytest.mark.asyncio
async def test_auth_requires_bearer_token_and_handles_expiration(test_ctx) -> None:
    client = test_ctx["client"]

    # Health endpoints work unauthenticated
    health = await client.get("/health")
    assert health.status_code == 200
    assert health.headers["x-request-id"].startswith("req_")
    assert health.json()["status"] == "ok"

    ready = await client.get("/ready")
    assert ready.status_code == 200
    assert ready.json()["database"] == "ok"

    # Protected routes reject missing / malformed / invalid / expired / revoked tokens
    r_missing = await client.get("/api/v1/auth/me")
    assert r_missing.status_code == 401
    assert r_missing.json()["error"]["code"] == "missing_token"

    r_malformed = await client.get(
        "/api/v1/auth/me",
        headers={"Authorization": "Basic dXNlcjpwYXNz"},
    )
    assert r_malformed.status_code == 401
    assert r_malformed.json()["error"]["code"] == "invalid_auth_header"

    r_invalid = await client.get(
        "/api/v1/auth/me",
        headers={"Authorization": "Bearer completely-invalid-token"},
    )
    assert r_invalid.status_code == 401
    assert r_invalid.json()["error"]["code"] == "invalid_token"

    r_expired = await client.get(
        "/api/v1/auth/me",
        headers={"Authorization": "Bearer expired-token"},
    )
    assert r_expired.status_code == 401
    assert r_expired.json()["error"]["code"] == "token_expired"

    r_revoked = await client.get(
        "/api/v1/auth/me",
        headers={"Authorization": "Bearer revoked-token"},
    )
    assert r_revoked.status_code == 401
    assert r_revoked.json()["error"]["code"] == "token_revoked"


@pytest.mark.asyncio
async def test_firebase_verifier_fails_closed_when_unconfigured() -> None:
    verifier = FirebaseTokenVerifier(Settings(environment="production", firebase_project_id=None, firebase_credentials_path=None))
    with pytest.raises(Exception) as exc_info:
        await verifier.verify_id_token("anything")
    assert getattr(exc_info.value, "code", None) == "auth_not_configured"

    bad_path_verifier = FirebaseTokenVerifier(
        Settings(environment="production", firebase_credentials_path="nonexistent-sa.json")
    )
    with pytest.raises(Exception) as exc_info2:
        await bad_path_verifier.verify_id_token("anything")
    assert getattr(exc_info2.value, "code", None) == "auth_not_configured"


@pytest.mark.asyncio
async def test_firebase_verifier_sdk_token_outcomes(monkeypatch) -> None:
    verifier = FirebaseTokenVerifier.__new__(FirebaseTokenVerifier)
    verifier._settings = Settings(environment="test", firebase_check_revoked=True)
    verifier._app = object()

    def _valid_verify(token: str, *, app, check_revoked: bool):
        assert token == "valid-jwt"
        assert check_revoked is True
        return {
            "uid": "firebase_uid_99",
            "email": "rishi@refresh.ai",
            "name": "Rishi",
            "email_verified": True,
        }

    monkeypatch.setattr(firebase_admin_auth, "verify_id_token", _valid_verify)
    ident = await verifier.verify_id_token("valid-jwt")
    assert ident.firebase_uid == "firebase_uid_99"
    assert ident.email == "rishi@refresh.ai"
    assert ident.display_name == "Rishi"
    assert ident.email_verified is True

    def _raise(err):
        def _inner(*_args, **_kwargs):
            raise err

        return _inner

    for sdk_err, expected_code in (
        (firebase_admin_auth.ExpiredIdTokenError("expired", None), "token_expired"),
        (firebase_admin_auth.RevokedIdTokenError("revoked"), "token_revoked"),
        (firebase_admin_auth.UserDisabledError("disabled"), "user_disabled"),
        (firebase_admin_auth.InvalidIdTokenError("bad signature"), "invalid_token"),
    ):
        monkeypatch.setattr(firebase_admin_auth, "verify_id_token", _raise(sdk_err))
        with pytest.raises(Exception) as exc_info:
            await verifier.verify_id_token("any-jwt")
        assert getattr(exc_info.value, "code", None) == expected_code


@pytest.mark.asyncio
async def test_identity_derived_from_token_and_cross_user_isolation(test_ctx) -> None:
    client = test_ctx["client"]
    headers_a = {"Authorization": "Bearer token-user-a"}
    headers_b = {"Authorization": "Bearer token-user-b"}

    # Client-supplied user_id / firebase_uid cannot spoof identity
    sync_a = await client.post(
        "/api/v1/auth/sync",
        headers=headers_a,
        json={"display_name": "Rishi A", "user_id": "fake-id", "firebase_uid": "uid_beta"},
    )
    assert sync_a.status_code == 200
    assert sync_a.json()["firebase_uid"] == "uid_alpha"
    assert sync_a.json()["display_name"] == "Rishi A"

    sync_b = await client.post("/api/v1/auth/sync", headers=headers_b, json={"display_name": "User B"})
    assert sync_b.status_code == 200
    assert sync_b.json()["firebase_uid"] == "uid_beta"

    # User A creates a conversation, sends a message, creates a memory
    conv_a = await client.post("/api/v1/conversations", headers=headers_a, json={"title": "Alpha Secret Chat"})
    assert conv_a.status_code == 201
    conv_a_id = conv_a.json()["id"]

    msg_a = await client.post(
        f"/api/v1/conversations/{conv_a_id}/messages",
        headers=headers_a,
        json={"content": "Remember my goal is to run a half marathon"},
    )
    assert msg_a.status_code == 200

    mem_a = await client.post(
        "/api/v1/memories",
        headers=headers_a,
        json={"category": "goals", "content": "Alpha trains at 6 AM"},
    )
    assert mem_a.status_code == 201
    mem_a_id = mem_a.json()["id"]

    # User B CANNOT list, read, rename, delete, message, or stream User A's conversation
    list_b = await client.get("/api/v1/conversations", headers=headers_b)
    assert list_b.status_code == 200
    assert list_b.json()["items"] == []

    assert (await client.get(f"/api/v1/conversations/{conv_a_id}", headers=headers_b)).status_code == 404
    assert (
        await client.patch(f"/api/v1/conversations/{conv_a_id}", headers=headers_b, json={"title": "Hijacked"})
    ).status_code == 404
    assert (await client.delete(f"/api/v1/conversations/{conv_a_id}", headers=headers_b)).status_code == 404
    assert (
        await client.post(
            f"/api/v1/conversations/{conv_a_id}/messages",
            headers=headers_b,
            json={"content": "Inject"},
        )
    ).status_code == 404
    assert (
        await client.post(
            f"/api/v1/conversations/{conv_a_id}/stream",
            headers=headers_b,
            json={"content": "Inject stream"},
        )
    ).status_code == 404

    # User B CANNOT read, edit, or delete User A's memory, nor search A's messages via tools
    list_mem_b = await client.get("/api/v1/memories", headers=headers_b)
    assert list_mem_b.json()["items"] == []
    assert (
        await client.patch(f"/api/v1/memories/{mem_a_id}", headers=headers_b, json={"content": "Tampered"})
    ).status_code == 404
    assert (await client.delete(f"/api/v1/memories/{mem_a_id}", headers=headers_b)).status_code == 404

    search_b = await client.post(
        "/api/v1/tools/conversation_search/execute",
        headers=headers_b,
        json={"arguments": {"query": "half marathon"}},
    )
    assert search_b.status_code == 200
    assert search_b.json()["result"]["count"] == 0

    tool_cross_conv = await client.post(
        "/api/v1/tools/calculator/execute",
        headers=headers_b,
        json={"arguments": {"expression": "2+2"}, "conversation_id": conv_a_id},
    )
    assert tool_cross_conv.status_code == 404

    # Invalid photo_url scheme rejected cleanly
    bad_photo = await client.patch(
        "/api/v1/settings",
        headers=headers_a,
        json={"photo_url": "javascript:alert(1)"},
    )
    assert bad_photo.status_code == 422

    # User B CANNOT submit feedback targeting User A's message_id
    detail_a = (await client.get(f"/api/v1/conversations/{conv_a_id}", headers=headers_a)).json()
    msg_a_id = detail_a["messages"][0]["id"]
    cross_fb = await client.post(
        "/api/v1/feedback",
        headers=headers_b,
        json={"message_id": msg_a_id, "rating": 1},
    )
    assert cross_fb.status_code == 404

    # User A export and account deletion
    export_a = await client.get("/api/v1/auth/export", headers=headers_a)
    assert export_a.status_code == 200
    assert len(export_a.json()["conversations"]) == 1
    assert export_a.json()["usage_summary"]["total_requests"] == 1

    del_a = await client.delete("/api/v1/auth/me", headers=headers_a)
    assert del_a.status_code == 204
    # Deleted user must enroll a device again cleanly and starts with empty history
    reenroll = await client.post(
        "/api/v1/devices/enroll",
        headers=headers_a,
        json={"installation_id": test_ctx["default_install_id"], "display_name": "Alpha Rebuilt"},
    )
    assert reenroll.status_code == 200
    re_list = await client.get("/api/v1/conversations", headers=headers_a)
    assert re_list.status_code == 200
    assert re_list.json()["items"] == []
