import asyncio
from dataclasses import dataclass
from datetime import UTC, datetime
from functools import lru_cache

from fastapi import Depends, Header
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.ai.gemini_adapter import GeminiInteractionsAdapter
from app.ai.interface import AIProvider
from app.core.config import Settings, get_settings
from app.core.errors import AIQuotaExceededError, ForbiddenError, RateLimitedError
from app.database.session import get_db_session
from app.models.entities import DeviceRegistration, UsageRecord, User
from app.repositories.device_repo import DeviceRepository
from app.security.firebase_auth import get_current_user
from app.security.rate_limit import (
    InMemorySlidingWindowRateLimiter,
    RateLimiter,
    RedisSlidingWindowRateLimiter,
)
from app.tools.registry import ToolRegistry


@dataclass(frozen=True)
class AuthenticatedDeviceContext:
    user: User
    device: DeviceRegistration | None
    installation_id: str | None


@lru_cache
def get_rate_limiter() -> RateLimiter:
    settings = get_settings()
    if settings.redis_url:
        return RedisSlidingWindowRateLimiter(settings.redis_url)
    return InMemorySlidingWindowRateLimiter()


@lru_cache
def get_ai_provider() -> AIProvider:
    return GeminiInteractionsAdapter(get_settings())


@lru_cache
def get_tool_registry() -> ToolRegistry:
    return ToolRegistry(get_settings())


@lru_cache
def get_ai_concurrency_semaphore() -> asyncio.Semaphore:
    settings = get_settings()
    return asyncio.Semaphore(settings.ai_max_concurrent_streams)


async def rate_limited_user(
    user: User = Depends(get_current_user),
    settings: Settings = Depends(get_settings),
    limiter: RateLimiter = Depends(get_rate_limiter),
) -> User:
    await limiter.check(f"user:{user.id}", limit=settings.rate_limit_requests_per_minute, window_seconds=60)
    return user


async def require_admin_user(
    user: User = Depends(rate_limited_user),
    settings: Settings = Depends(get_settings),
) -> User:
    if not (user.is_admin or user.firebase_uid in settings.admin_uid_set):
        raise ForbiddenError(
            message="Administrator access is required for this action.",
            code="admin_required",
        )
    return user


async def require_active_device(
    user: User = Depends(rate_limited_user),
    x_device_install_id: str | None = Header(default=None, alias="X-Device-Install-Id"),
    x_device_id: str | None = Header(default=None, alias="X-Device-Id"),
    db: AsyncSession = Depends(get_db_session),
    settings: Settings = Depends(get_settings),
) -> AuthenticatedDeviceContext:
    if not settings.device_registration_enabled:
        return AuthenticatedDeviceContext(user=user, device=None, installation_id=x_device_install_id)

    repo = DeviceRepository(db, settings)
    device = await repo.verify_active_device(
        user=user,
        raw_installation_id=x_device_install_id,
        raw_device_id=x_device_id,
    )
    return AuthenticatedDeviceContext(user=user, device=device, installation_id=x_device_install_id)


async def enforce_ai_generation_limits(
    ctx: AuthenticatedDeviceContext = Depends(require_active_device),
    db: AsyncSession = Depends(get_db_session),
    settings: Settings = Depends(get_settings),
    limiter: RateLimiter = Depends(get_rate_limiter),
) -> AuthenticatedDeviceContext:
    device_key = str(ctx.device.id) if ctx.device is not None else f"user:{ctx.user.id}"
    try:
        await limiter.check(f"device_ai:{device_key}", limit=settings.ai_device_rpm, window_seconds=60)
    except RateLimitedError as exc:
        raise AIQuotaExceededError(
            "REFRESH AI device request limit reached. Please wait a moment before sending another message.",
            retry_after_seconds=60,
        ) from exc

    day_start = datetime.now(UTC).replace(hour=0, minute=0, second=0, microsecond=0)
    daily_count = int(
        (
            await db.execute(
                select(func.count(UsageRecord.id)).where(
                    UsageRecord.user_id == ctx.user.id,
                    UsageRecord.created_at >= day_start,
                )
            )
        ).scalar_one()
    )
    if daily_count >= settings.ai_user_daily_limit:
        raise AIQuotaExceededError(
            "REFRESH AI has reached its current free AI usage limit. Please try again later.",
            retry_after_seconds=3600,
        )
    return ctx
