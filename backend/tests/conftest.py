from collections.abc import AsyncIterator, Awaitable, Callable
from decimal import Decimal
from typing import Any

import httpx
import pytest_asyncio
from pydantic import BaseModel
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from app.ai.interface import (
    AIGenerationRequest,
    AIGenerationResult,
    AIProviderError,
    AIStreamEvent,
    TokenUsageSummary,
    ToolExecutorFn,
)
from app.api.deps import get_ai_concurrency_semaphore, get_ai_provider, get_rate_limiter
from app.core.config import Settings, get_settings
from app.core.errors import UnauthorizedError
from app.database.base import Base
from app.database.session import build_async_engine, get_db_session
from app.main import create_app
from app.repositories.device_repo import hash_installation_id
from app.security.firebase_auth import AuthenticatedIdentity, get_token_verifier
from app.security.rate_limit import InMemorySlidingWindowRateLimiter


class FakeTokenVerifier:
    def __init__(self) -> None:
        self.tokens: dict[str, AuthenticatedIdentity] = {
            "token-user-a": AuthenticatedIdentity(
                firebase_uid="uid_alpha",
                email="alpha@refresh.example",
                display_name="Alpha User",
                email_verified=True,
            ),
            "token-user-b": AuthenticatedIdentity(
                firebase_uid="uid_beta",
                email="beta@refresh.example",
                display_name="Beta User",
                email_verified=True,
            ),
        }

    async def verify_id_token(self, token: str) -> AuthenticatedIdentity:
        if token == "expired-token":
            raise UnauthorizedError(message="Session expired. Please sign in again.", code="token_expired")
        if token == "revoked-token":
            raise UnauthorizedError(message="Session revoked. Please sign in again.", code="token_revoked")
        ident = self.tokens.get(token)
        if ident is None:
            raise UnauthorizedError(message="Invalid authentication token.", code="invalid_token")
        return ident


class MockAIProvider:
    provider_name = "gemini"

    def __init__(self) -> None:
        self.requests: list[AIGenerationRequest] = []
        self.next_reply: str = "Mocked assistant response."
        self.next_chunks: list[str] = ["Mocked ", "stream ", "response."]
        self.fail_with: AIProviderError | None = None
        self.fail_mid_stream: bool = False

    @property
    def is_configured(self) -> bool:
        return True

    def estimate_usage(self, text: str, model: str | None = None) -> TokenUsageSummary:
        t = max(1, len(text) // 4)
        return TokenUsageSummary(input_tokens=t, total_tokens=t)

    async def generate_response(self, request: AIGenerationRequest) -> AIGenerationResult:
        self.requests.append(request)
        if self.fail_with is not None:
            err = self.fail_with
            self.fail_with = None
            raise err
        return AIGenerationResult(
            text=self.next_reply,
            provider=self.provider_name,
            model=request.model or "gemini-2.5-flash",
            usage=TokenUsageSummary(
                input_tokens=20,
                output_tokens=15,
                total_tokens=35,
                estimated_cost_usd=Decimal("0.000043"),
            ),
            latency_ms=42,
            interaction_id="int_mock_1",
        )

    async def execute_tool_cycle(
        self,
        request: AIGenerationRequest,
        executor: ToolExecutorFn,
        *,
        max_rounds: int = 3,
    ) -> AIGenerationResult:
        return await self.generate_response(request)

    async def generate_structured_output(
        self,
        request: AIGenerationRequest,
        schema_model: type[BaseModel],
    ) -> tuple[BaseModel, AIGenerationResult]:
        raise NotImplementedError

    async def stream_response(
        self,
        request: AIGenerationRequest,
        *,
        is_cancelled: Callable[[], Awaitable[bool]] | None = None,
    ) -> AsyncIterator[AIStreamEvent]:
        self.requests.append(request)
        if self.fail_with is not None:
            err = self.fail_with
            self.fail_with = None
            yield AIStreamEvent(kind="error", error_code=err.code, error_message=err.message)
            return

        yield AIStreamEvent(kind="start", interaction_id="int_stream_1")
        for idx, chunk in enumerate(self.next_chunks):
            if is_cancelled is not None and await is_cancelled():
                yield AIStreamEvent(
                    kind="error",
                    interaction_id="int_stream_1",
                    error_code="cancelled",
                    error_message="Generation stopped by user.",
                )
                return
            if self.fail_mid_stream and idx == 1:
                self.fail_mid_stream = False
                yield AIStreamEvent(
                    kind="error",
                    interaction_id="int_stream_1",
                    error_code="upstream_unavailable",
                    error_message="Upstream connection dropped.",
                )
                return
            yield AIStreamEvent(kind="delta", delta=chunk, interaction_id="int_stream_1")

        yield AIStreamEvent(
            kind="complete",
            interaction_id="int_stream_1",
            usage=TokenUsageSummary(
                input_tokens=18,
                output_tokens=12,
                total_tokens=30,
                estimated_cost_usd=Decimal("0.000035"),
            ),
        )


@pytest_asyncio.fixture
async def test_ctx(tmp_path) -> AsyncIterator[dict[str, Any]]:
    db_file = tmp_path / "test_refresh_ai.db"
    db_url = f"sqlite+aiosqlite:///{db_file}"
    engine = build_async_engine(db_url)

    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)

    session_factory = async_sessionmaker(
        bind=engine,
        class_=AsyncSession,
        expire_on_commit=False,
        autoflush=False,
    )

    test_settings = Settings(
        environment="test",
        database_url=db_url,
        gemini_model="gemini-3.5-flash-lite",
        rate_limit_requests_per_minute=200,
        enroll_rate_limit_per_minute=60,
        ai_device_rpm=100,
        ai_user_daily_limit=100,
        ai_max_concurrent_streams=5,
        max_request_bytes=65536,
        context_max_messages=4,
        context_max_chars=1000,
        admin_firebase_uids="uid_admin",
    )
    app = create_app(test_settings)
    mock_ai = MockAIProvider()
    fake_verifier = FakeTokenVerifier()
    limiter = InMemorySlidingWindowRateLimiter()
    ai_semaphore = __import__("asyncio").Semaphore(test_settings.ai_max_concurrent_streams)

    async def override_db() -> AsyncIterator[AsyncSession]:
        async with session_factory() as session:
            yield session

    app.dependency_overrides[get_settings] = lambda: test_settings
    app.dependency_overrides[get_db_session] = override_db
    app.dependency_overrides[get_token_verifier] = lambda: fake_verifier
    app.dependency_overrides[get_ai_provider] = lambda: mock_ai
    app.dependency_overrides[get_rate_limiter] = lambda: limiter
    app.dependency_overrides[get_ai_concurrency_semaphore] = lambda: ai_semaphore

    default_install_id = "test-default-install-0001"
    from app.models.entities import DeviceAuditLog, DeviceRegistration, DeviceSlot, User

    async with session_factory() as seed_session:
        for slot in range(1, 21):
            seed_session.add(DeviceSlot(slot_number=slot))
        await seed_session.flush()
        install_hash = hash_installation_id(default_install_id, test_settings)
        for idx, (uid, email, disp) in enumerate(
            [
                ("uid_alpha", "alpha@refresh.example", "Alpha User"),
                ("uid_beta", "beta@refresh.example", "Beta User"),
            ],
            start=1,
        ):
            user = User(firebase_uid=uid, email=email, display_name=disp, is_admin=False)
            seed_session.add(user)
            await seed_session.flush()
            dev = DeviceRegistration(
                user_id=user.id,
                firebase_uid=uid,
                installation_id_hash=install_hash,
                display_name=f"Seed Phone {idx}",
                platform="android",
                status="active",
                slot_number=idx,
            )
            seed_session.add(dev)
            await seed_session.flush()
            slot_row = await seed_session.get(DeviceSlot, idx)
            assert slot_row is not None
            slot_row.device_id = dev.id
            seed_session.add(
                DeviceAuditLog(
                    device_id=dev.id,
                    actor_user_id=user.id,
                    actor_firebase_uid=uid,
                    target_firebase_uid=uid,
                    installation_id_hash=install_hash,
                    action="seed_test_device",
                    details={"slot_number": idx},
                )
            )
        await seed_session.commit()

    transport = httpx.ASGITransport(app=app)
    async with httpx.AsyncClient(
        transport=transport,
        base_url="http://testserver",
        headers={"X-Device-Install-Id": default_install_id},
    ) as client:
        yield {
            "app": app,
            "client": client,
            "ai": mock_ai,
            "settings": test_settings,
            "session_factory": session_factory,
            "db_url": db_url,
            "verifier": fake_verifier,
            "limiter": limiter,
            "semaphore": ai_semaphore,
            "default_install_id": default_install_id,
        }

    await engine.dispose()
