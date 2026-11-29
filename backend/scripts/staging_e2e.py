"""Run an explicit end-to-end smoke test against the isolated staging service."""

from __future__ import annotations

import asyncio
import base64
import binascii
import json
import os
import secrets
import sys
import uuid
from pathlib import Path
from typing import Any
from urllib.parse import urlsplit

import httpx

PRODUCTION_API_HOSTS = {"refresh-ai-4ppf.onrender.com"}
PRODUCTION_FIREBASE_PROJECT_ID = "refresh-ai-9f85c"
EXPECTED_ANDROID_PACKAGE = "com.refresh.ai.refresh_ai_flutter"
FIREBASE_AUTH_API = "https://identitytoolkit.googleapis.com/v1"
ENROLL_BATCH_SIZE = 10
ENROLL_WINDOW_SECONDS = 61


class StagingCheckError(RuntimeError):
    """A staging check failed without exposing request credentials or bodies."""


def validate_staging_target(api_base_url: str, firebase_project_id: str) -> str:
    """Return a safe HTTPS staging base URL or reject before making network calls."""
    try:
        parsed = urlsplit(api_base_url.strip())
        hostname = (parsed.hostname or "").lower()
    except ValueError:
        raise StagingCheckError("STAGING_API_BASE_URL is malformed.") from None
    render_subdomain = hostname.removesuffix(".onrender.com")
    if (
        parsed.scheme != "https"
        or not hostname
        or not hostname.endswith(".onrender.com")
        or not (
            render_subdomain == "refresh-ai-staging" or render_subdomain.startswith("refresh-ai-staging-")
        )
        or parsed.username
        or parsed.password
        or parsed.query
        or parsed.fragment
        or parsed.path not in ("", "/")
        or hostname in PRODUCTION_API_HOSTS
        or "staging" not in hostname
    ):
        raise StagingCheckError(
            "STAGING_API_BASE_URL must be an HTTPS staging host with no path or credentials."
        )

    project_id = firebase_project_id.strip()
    if not project_id or project_id.startswith("[") or project_id == PRODUCTION_FIREBASE_PROJECT_ID:
        raise StagingCheckError("STAGING_FIREBASE_PROJECT_ID must be the actual non-production project ID.")
    return f"https://{parsed.netloc}"


def load_staging_firebase_config(path: Path, expected_project_id: str) -> str:
    """Read the Firebase Android config and return its API key without printing it."""
    try:
        config = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        raise StagingCheckError("The staging Google Services JSON could not be read.") from None
    if not isinstance(config, dict):
        raise StagingCheckError("The staging Google Services JSON has an unexpected format.")

    project_info = config.get("project_info")
    project_id = project_info.get("project_id") if isinstance(project_info, dict) else None
    if project_id != expected_project_id or project_id == PRODUCTION_FIREBASE_PROJECT_ID:
        raise StagingCheckError("The Google Services JSON does not match the staging Firebase project.")

    clients = config.get("client", [])
    if not isinstance(clients, list):
        raise StagingCheckError("The staging Google Services JSON has an unexpected format.")
    for client in clients:
        if not isinstance(client, dict):
            continue
        client_info = client.get("client_info")
        android_info = client_info.get("android_client_info") if isinstance(client_info, dict) else None
        package_name = android_info.get("package_name") if isinstance(android_info, dict) else None
        if package_name != EXPECTED_ANDROID_PACKAGE:
            continue
        api_keys = client.get("api_key", [])
        if not isinstance(api_keys, list):
            continue
        for api_key in api_keys:
            if not isinstance(api_key, dict):
                continue
            current_key = api_key.get("current_key")
            if isinstance(current_key, str) and current_key.strip():
                return current_key.strip()

    raise StagingCheckError("The Google Services JSON has no API key for the REFRESH AI Android app.")


def firebase_token_audience(token: str) -> str | None:
    """Decode the JWT audience for project matching; the backend verifies its signature."""
    try:
        payload_part = token.split(".")[1]
        padded = payload_part + "=" * (-len(payload_part) % 4)
        payload = json.loads(base64.urlsafe_b64decode(padded.encode("ascii")))
    except (IndexError, ValueError, UnicodeDecodeError, binascii.Error):
        return None
    if not isinstance(payload, dict):
        return None
    audience = payload.get("aud")
    return audience if isinstance(audience, str) else None


def _required_environment(name: str) -> str:
    value = os.environ.get(name, "").strip()
    if not value:
        raise StagingCheckError(f"Set {name} in the local shell before running this staging check.")
    return value


def _response_json(response: httpx.Response, label: str) -> dict[str, Any]:
    try:
        body = response.json()
    except ValueError:
        raise StagingCheckError(f"{label}: response was not valid JSON.") from None
    if not isinstance(body, dict):
        raise StagingCheckError(f"{label}: response had an unexpected shape.")
    return body


def _error_code(response: httpx.Response) -> str | None:
    try:
        body = response.json()
        error = body.get("error", {})
        code = error.get("code") if isinstance(error, dict) else None
        return code if isinstance(code, str) else None
    except (ValueError, AttributeError):
        return None


async def _request(
    client: httpx.AsyncClient,
    method: str,
    path: str,
    *,
    label: str,
    expected_status: int,
    headers: dict[str, str] | None = None,
    json_body: dict[str, Any] | None = None,
) -> httpx.Response:
    try:
        response = await client.request(method, path, headers=headers, json=json_body)
    except httpx.HTTPError:
        raise StagingCheckError(f"{label}: staging request failed.") from None
    if response.status_code != expected_status:
        code = _error_code(response)
        suffix = f" ({code})" if code else ""
        raise StagingCheckError(
            f"{label}: expected HTTP {expected_status}, got {response.status_code}{suffix}."
        )
    return response


async def _firebase_request(
    client: httpx.AsyncClient,
    endpoint: str,
    api_key: str,
    payload: dict[str, str | bool],
    *,
    label: str,
) -> dict[str, Any]:
    try:
        response = await client.post(f"{FIREBASE_AUTH_API}/{endpoint}", params={"key": api_key}, json=payload)
    except httpx.HTTPError:
        raise StagingCheckError(f"{label}: Firebase staging request failed.") from None
    if response.status_code != 200:
        raise StagingCheckError(f"{label}: Firebase returned HTTP {response.status_code}.")
    return _response_json(response, label)


def _auth_headers(id_token: str, installation_id: str | None = None) -> dict[str, str]:
    headers = {"Authorization": f"Bearer {id_token}"}
    if installation_id:
        headers["X-Device-Install-Id"] = installation_id
    return headers


async def _run() -> None:
    api_base_url = validate_staging_target(
        _required_environment("STAGING_API_BASE_URL"),
        _required_environment("STAGING_FIREBASE_PROJECT_ID"),
    )
    project_id = _required_environment("STAGING_FIREBASE_PROJECT_ID")
    config_path = Path(_required_environment("STAGING_GOOGLE_SERVICES_FILE")).expanduser()
    api_key = load_staging_firebase_config(config_path, project_id)

    print("Staging URL and Firebase client config passed local safety checks.")
    print("In Render, confirm DATABASE_URL points only to the separate staging Neon project.")
    if input("Type STAGING DATABASE to allow temporary staging writes: ").strip() != "STAGING DATABASE":
        raise StagingCheckError("Confirmation did not match; no network requests were made.")

    timeout = httpx.Timeout(90.0, connect=15.0)
    firebase_user_created = False
    id_token: str | None = None
    failure: str | None = None
    async with (
        httpx.AsyncClient(timeout=timeout) as firebase_client,
        httpx.AsyncClient(base_url=api_base_url, timeout=timeout, follow_redirects=False) as api_client,
    ):
        try:
            health_response = await _request(
                api_client, "GET", "/health", label="Health", expected_status=200
            )
            health = _response_json(health_response, "Health")
            if (
                health.get("app") != "REFRESH AI Staging"
                or health.get("environment") != "production"
                or health.get("provider_configured") is not True
                or health.get("firebase_configured") is not True
                or health.get("device_cap_enabled") is not True
                or health.get("max_registered_devices") != 20
            ):
                raise StagingCheckError(
                    "Health check did not identify a configured REFRESH AI staging service."
                )

            ready_response = await _request(
                api_client, "GET", "/ready", label="Readiness", expected_status=200
            )
            ready = _response_json(ready_response, "Readiness")
            if ready.get("database") != "ok":
                raise StagingCheckError("Staging readiness did not report database=ok.")
            print("Staging health/readiness: PASS.")

            temporary_password = secrets.token_urlsafe(32)
            temporary_email = f"refresh-ai-staging-e2e-{uuid.uuid4().hex}@example.com"
            created_auth = await _firebase_request(
                firebase_client,
                "accounts:signUp",
                api_key,
                {"email": temporary_email, "password": temporary_password, "returnSecureToken": True},
                label="Firebase test account creation",
            )
            firebase_user_created = True
            id_token = created_auth.get("idToken")
            local_id = created_auth.get("localId")
            if not isinstance(id_token, str) or not isinstance(local_id, str):
                raise StagingCheckError("Firebase did not return a test ID token and user ID.")
            if firebase_token_audience(id_token) != project_id:
                raise StagingCheckError("Firebase ID token audience does not match the staging project.")

            signed_in = await _firebase_request(
                firebase_client,
                "accounts:signInWithPassword",
                api_key,
                {"email": temporary_email, "password": temporary_password, "returnSecureToken": True},
                label="Firebase password sign-in",
            )
            sign_in_token = signed_in.get("idToken")
            if signed_in.get("localId") != local_id or not isinstance(sign_in_token, str):
                raise StagingCheckError("Firebase password sign-in returned an unexpected account.")
            if firebase_token_audience(sign_in_token) != project_id:
                raise StagingCheckError("Firebase sign-in token audience does not match the staging project.")
            id_token = sign_in_token

            auth = _auth_headers(id_token)
            sync_response = await _request(
                api_client,
                "POST",
                "/api/v1/auth/sync",
                label="Backend Firebase token verification",
                expected_status=200,
                headers=auth,
                json_body={"display_name": "Staging E2E"},
            )
            synced_user = _response_json(sync_response, "Backend Firebase token verification")
            if synced_user.get("firebase_uid") != local_id:
                raise StagingCheckError("The backend authenticated a different Firebase user.")
            me_response = await _request(
                api_client,
                "GET",
                "/api/v1/auth/me",
                label="Authenticated user lookup",
                expected_status=200,
                headers=auth,
            )
            if _response_json(me_response, "Authenticated user lookup").get("firebase_uid") != local_id:
                raise StagingCheckError(
                    "Authenticated user lookup did not match the staging Firebase account."
                )
            print("Firebase sign-up/sign-in and backend token verification: PASS.")

            device_response = await _request(
                api_client,
                "GET",
                "/api/v1/devices",
                label="Initial staging device capacity check",
                expected_status=200,
                headers=auth,
            )
            initial_capacity = _response_json(device_response, "Initial staging device capacity check").get(
                "capacity", {}
            )
            if initial_capacity.get("active_devices") != 0:
                raise StagingCheckError(
                    "Staging device table is not empty; the runner stopped before registering test devices."
                )

            active_devices: list[tuple[str, str]] = []
            for index in range(20):
                if index and index % ENROLL_BATCH_SIZE == 0:
                    await asyncio.sleep(ENROLL_WINDOW_SECONDS)
                installation_id = f"staging-e2e-{uuid.uuid4().hex}"
                enroll_response = await _request(
                    api_client,
                    "POST",
                    "/api/v1/devices/enroll",
                    label=f"Synthetic device {index + 1} enrollment",
                    expected_status=200,
                    headers=auth,
                    json_body={
                        "installation_id": installation_id,
                        "display_name": f"Staging E2E {index + 1:02d}",
                        "platform": "android",
                        "app_version": "staging-e2e",
                    },
                )
                enrolled = _response_json(enroll_response, "Device enrollment")
                capacity = enrolled.get("capacity", {})
                device = enrolled.get("device", {})
                expected_count = index + 1
                if (
                    enrolled.get("already_registered") is not False
                    or capacity.get("active_devices") != expected_count
                    or capacity.get("max_devices") != 20
                    or not isinstance(device.get("id"), str)
                ):
                    raise StagingCheckError("Staging device capacity did not increase as expected.")
                active_devices.append((device["id"], installation_id))

            await asyncio.sleep(ENROLL_WINDOW_SECONDS)
            overflow_installation_id = f"staging-e2e-{uuid.uuid4().hex}"
            overflow_response = await _request(
                api_client,
                "POST",
                "/api/v1/devices/enroll",
                label="21st synthetic device cap check",
                expected_status=403,
                headers=auth,
                json_body={
                    "installation_id": overflow_installation_id,
                    "display_name": "Staging E2E overflow",
                    "platform": "android",
                    "app_version": "staging-e2e",
                },
            )
            if _error_code(overflow_response) != "DEVICE_LIMIT_REACHED":
                raise StagingCheckError("The 21st staging device did not return DEVICE_LIMIT_REACHED.")

            released_device_id, _ = active_devices.pop()
            await _request(
                api_client,
                "DELETE",
                f"/api/v1/devices/{released_device_id}",
                label="Staging device slot release",
                expected_status=200,
                headers=auth,
            )
            retry_response = await _request(
                api_client,
                "POST",
                "/api/v1/devices/enroll",
                label="Staging device enrollment after slot release",
                expected_status=200,
                headers=auth,
                json_body={
                    "installation_id": overflow_installation_id,
                    "display_name": "Staging E2E replacement",
                    "platform": "android",
                    "app_version": "staging-e2e",
                },
            )
            replacement = _response_json(retry_response, "Staging device enrollment after slot release")
            if replacement.get("capacity", {}).get("active_devices") != 20:
                raise StagingCheckError("A freed staging device slot was not reusable.")
            replacement_device = replacement.get("device", {}).get("id")
            if not isinstance(replacement_device, str):
                raise StagingCheckError("Replacement device response did not contain a device ID.")
            active_devices.append((replacement_device, overflow_installation_id))
            print("Global 20-device cap, 21st rejection, and slot reuse: PASS.")

            primary_installation_id = active_devices[0][1]
            protected_headers = _auth_headers(id_token, primary_installation_id)
            conversation_response = await _request(
                api_client,
                "POST",
                "/api/v1/conversations",
                label="Conversation creation",
                expected_status=201,
                headers=protected_headers,
                json_body={"title": "Staging E2E conversation"},
            )
            conversation_id = _response_json(conversation_response, "Conversation creation").get("id")
            if not isinstance(conversation_id, str):
                raise StagingCheckError("Conversation creation did not return an ID.")

            await _request(
                api_client,
                "PATCH",
                f"/api/v1/conversations/{conversation_id}",
                label="Conversation update",
                expected_status=200,
                headers=protected_headers,
                json_body={"title": "Staging E2E updated"},
            )
            message_response = await _request(
                api_client,
                "POST",
                f"/api/v1/conversations/{conversation_id}/messages",
                label="Gemini response generation",
                expected_status=200,
                headers=protected_headers,
                json_body={
                    "content": "Reply with the marker STAGING-GEMINI-OK and one short sentence.",
                    "client_request_id": str(uuid.uuid4()),
                    "use_tools": False,
                },
            )
            message_data = _response_json(message_response, "Gemini response generation")
            assistant_message = message_data.get("assistant_message", {})
            if (
                not isinstance(assistant_message, dict)
                or not str(assistant_message.get("content", "")).strip()
            ):
                raise StagingCheckError("Gemini did not return a non-empty assistant response.")
            detail_response = await _request(
                api_client,
                "GET",
                f"/api/v1/conversations/{conversation_id}",
                label="Conversation persistence check",
                expected_status=200,
                headers=protected_headers,
            )
            detail = _response_json(detail_response, "Conversation persistence check")
            roles = {message.get("role") for message in detail.get("messages", [])}
            if not {"user", "assistant"}.issubset(roles):
                raise StagingCheckError("Conversation messages were not persisted for both roles.")
            list_response = await _request(
                api_client,
                "GET",
                "/api/v1/conversations",
                label="Conversation list check",
                expected_status=200,
                headers=protected_headers,
            )
            listed = _response_json(list_response, "Conversation list check").get("items", [])
            if not any(item.get("id") == conversation_id for item in listed):
                raise StagingCheckError("The updated conversation was missing from the conversation list.")
            await _request(
                api_client,
                "DELETE",
                f"/api/v1/conversations/{conversation_id}",
                label="Conversation deletion",
                expected_status=204,
                headers=protected_headers,
            )
            print("Gemini generation and conversation database CRUD: PASS.")

            marker = f"REFRESH AI staging E2E {uuid.uuid4().hex}"
            memory_response = await _request(
                api_client,
                "POST",
                "/api/v1/memories",
                label="Memory creation",
                expected_status=201,
                headers=protected_headers,
                json_body={
                    "category": "non_sensitive_context",
                    "content": marker,
                    "source": "user_created",
                    "confidence": 1.0,
                    "user_approved": True,
                },
            )
            memory_id = _response_json(memory_response, "Memory creation").get("id")
            if not isinstance(memory_id, str):
                raise StagingCheckError("Memory creation did not return an ID.")
            memories_response = await _request(
                api_client,
                "GET",
                "/api/v1/memories",
                label="Memory read",
                expected_status=200,
                headers=protected_headers,
            )
            memories = _response_json(memories_response, "Memory read").get("items", [])
            if not any(item.get("id") == memory_id and item.get("content") == marker for item in memories):
                raise StagingCheckError("The created staging memory was not readable.")
            await _request(
                api_client,
                "PATCH",
                f"/api/v1/memories/{memory_id}",
                label="Memory update",
                expected_status=200,
                headers=protected_headers,
                json_body={"content": f"{marker} updated"},
            )
            await _request(
                api_client,
                "DELETE",
                f"/api/v1/memories/{memory_id}",
                label="Memory deletion",
                expected_status=204,
                headers=protected_headers,
            )
            print("Memory database CRUD: PASS.")
        except StagingCheckError as exc:
            failure = str(exc)
        finally:
            cleanup_failed = False
            if id_token:
                try:
                    await _request(
                        api_client,
                        "DELETE",
                        "/api/v1/auth/me",
                        label="Temporary backend user cleanup",
                        expected_status=204,
                        headers=_auth_headers(id_token),
                    )
                except StagingCheckError:
                    cleanup_failed = True
            if firebase_user_created:
                if id_token:
                    try:
                        await _firebase_request(
                            firebase_client,
                            "accounts:delete",
                            api_key,
                            {"idToken": id_token},
                            label="Temporary Firebase user cleanup",
                        )
                    except StagingCheckError:
                        cleanup_failed = True
                else:
                    cleanup_failed = True
            if cleanup_failed:
                failure = (
                    f"{failure + ' ' if failure else ''}Temporary staging account cleanup was incomplete."
                )
            elif firebase_user_created:
                print("Temporary Firebase/backend test account cleanup: PASS.")

    if failure:
        raise StagingCheckError(failure)
    print("Staging E2E checks completed successfully.")


def main() -> None:
    try:
        asyncio.run(_run())
    except StagingCheckError as exc:
        print(f"STAGING E2E FAILED: {exc}", file=sys.stderr)
        raise SystemExit(1) from None
    except KeyboardInterrupt:
        print("STAGING E2E interrupted; check the staging account cleanup status.", file=sys.stderr)
        raise SystemExit(130) from None


if __name__ == "__main__":
    main()
