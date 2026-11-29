import base64
import json

import pytest

from scripts.staging_e2e import (
    PRODUCTION_FIREBASE_PROJECT_ID,
    StagingCheckError,
    firebase_token_audience,
    load_staging_firebase_config,
    validate_staging_target,
)


def test_staging_target_accepts_staging_render_host() -> None:
    assert (
        validate_staging_target(
            "https://refresh-ai-staging-1234.onrender.com",
            "refresh-ai-staging-1234",
        )
        == "https://refresh-ai-staging-1234.onrender.com"
    )


def test_staging_firebase_config_checks_project_and_android_app(tmp_path) -> None:
    config_file = tmp_path / "google-services.json"
    config_file.write_text(
        json.dumps(
            {
                "project_info": {"project_id": "refresh-ai-staging-1234"},
                "client": [
                    {
                        "client_info": {
                            "android_client_info": {"package_name": "com.refresh.ai.refresh_ai_flutter"}
                        },
                        "api_key": [{"current_key": "test-only-fixture-key"}],
                    }
                ],
            }
        ),
        encoding="utf-8",
    )

    assert load_staging_firebase_config(config_file, "refresh-ai-staging-1234") == "test-only-fixture-key"


def test_staging_firebase_config_rejects_production_project(tmp_path) -> None:
    config_file = tmp_path / "google-services.json"
    config_file.write_text(
        json.dumps({"project_info": {"project_id": PRODUCTION_FIREBASE_PROJECT_ID}}),
        encoding="utf-8",
    )

    with pytest.raises(StagingCheckError, match="does not match"):
        load_staging_firebase_config(config_file, PRODUCTION_FIREBASE_PROJECT_ID)


@pytest.mark.parametrize(
    "url,project_id",
    [
        ("https://refresh-ai-4ppf.onrender.com", "refresh-ai-staging-1234"),
        ("http://refresh-ai-staging.onrender.com", "refresh-ai-staging-1234"),
        ("https://refresh-ai.onrender.com", "refresh-ai-staging-1234"),
        ("https://refresh-ai-staging.attacker.example", "refresh-ai-staging-1234"),
        ("https://attacker-staging.onrender.com", "refresh-ai-staging-1234"),
        ("https://user@refresh-ai-staging.onrender.com", "refresh-ai-staging-1234"),
        ("https://refresh-ai-staging.onrender.com/path", "refresh-ai-staging-1234"),
        ("https://refresh-ai-staging.onrender.com", PRODUCTION_FIREBASE_PROJECT_ID),
        ("https://refresh-ai-staging.onrender.com", "[YAHAN COPIED PROJECT ID]"),
    ],
)
def test_staging_target_rejects_non_stage_or_placeholder_values(url: str, project_id: str) -> None:
    with pytest.raises(StagingCheckError):
        validate_staging_target(url, project_id)


def test_firebase_token_audience_extracts_project_id() -> None:
    payload = base64.urlsafe_b64encode(json.dumps({"aud": "refresh-ai-staging-1234"}).encode()).decode()
    token = f"header.{payload.rstrip('=')}.signature"

    assert firebase_token_audience(token) == "refresh-ai-staging-1234"


def test_firebase_token_audience_rejects_malformed_token() -> None:
    assert firebase_token_audience("not-a-jwt") is None


def test_firebase_token_audience_rejects_non_object_payload() -> None:
    payload = base64.urlsafe_b64encode(json.dumps(["not", "claims"]).encode()).decode()
    token = f"header.{payload.rstrip('=')}.signature"

    assert firebase_token_audience(token) is None
