import os

import pytest
from alembic import command
from alembic.config import Config
from sqlalchemy import create_engine, inspect


def test_alembic_upgrade_and_downgrade(tmp_path) -> None:
    db_path = tmp_path / "alembic_test.db"
    backend_dir = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    cfg = Config(os.path.join(backend_dir, "alembic.ini"))
    cfg.set_main_option("script_location", os.path.join(backend_dir, "migrations"))

    prev_db = os.environ.get("DATABASE_URL")
    os.environ["DATABASE_URL"] = f"sqlite:///{db_path}"
    from app.core.config import get_settings

    get_settings.cache_clear()
    try:
        command.upgrade(cfg, "head")
        engine = create_engine(f"sqlite:///{db_path}")
        tables = set(inspect(engine).get_table_names())
        expected = {
            "users",
            "conversations",
            "messages",
            "memories",
            "user_preferences",
            "tool_executions",
            "usage_records",
            "feedback",
            "device_registrations",
            "device_slots",
            "device_audit_logs",
            "alembic_version",
        }
        assert expected.issubset(tables)
        with engine.connect() as conn:
            slot_count = conn.exec_driver_sql("SELECT COUNT(*) FROM device_slots").scalar_one()
            assert slot_count == 20
        engine.dispose()

        command.downgrade(cfg, "base")
        engine2 = create_engine(f"sqlite:///{db_path}")
        remaining = set(inspect(engine2).get_table_names())
        assert "users" not in remaining
        engine2.dispose()
    finally:
        if prev_db is None:
            os.environ.pop("DATABASE_URL", None)
        else:
            os.environ["DATABASE_URL"] = prev_db
        get_settings.cache_clear()


@pytest.mark.asyncio
async def test_rate_limiting_and_feedback_persistence(test_ctx) -> None:
    client = test_ctx["client"]
    settings = test_ctx["settings"]
    headers = {"Authorization": "Bearer token-user-a"}

    conv = (await client.post("/api/v1/conversations", headers=headers, json={"title": "Feedback Chat"})).json()
    fb = await client.post(
        "/api/v1/feedback",
        headers=headers,
        json={"conversation_id": conv["id"], "rating": 5, "comment": "Very clear response"},
    )
    assert fb.status_code == 201
    assert fb.json()["rating"] == 5

    # Verify rate limiter triggers 429 when limit exceeded
    settings.rate_limit_requests_per_minute = 3
    statuses = []
    for _ in range(5):
        r = await client.get("/api/v1/auth/me", headers=headers)
        statuses.append(r.status_code)
    assert 429 in statuses
