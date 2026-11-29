from fastapi import APIRouter, Depends, Response, status
from fastapi.responses import JSONResponse
from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

from app.ai.interface import AIProvider
from app.api.deps import get_ai_provider
from app.core.config import Settings, get_settings
from app.database.session import get_db_session
from app.schemas.common import HealthResponse

router = APIRouter(tags=["health"])


@router.get("/health", response_model=HealthResponse)
async def health_check(
    settings: Settings = Depends(get_settings),
    ai_provider: AIProvider = Depends(get_ai_provider),
) -> HealthResponse:
    return HealthResponse(
        status="ok",
        app=settings.app_name,
        version=settings.app_version,
        environment=settings.environment,
        provider=ai_provider.provider_name,
        provider_configured=ai_provider.is_configured,
        database="not_checked",
        firebase_configured=bool(settings.firebase_project_id or settings.firebase_credentials_path),
        refresh_integration_enabled=settings.refresh_app_integration_enabled,
        device_cap_enabled=settings.device_registration_enabled,
        max_registered_devices=settings.max_registered_devices,
    )


@router.get("/ready", response_model=HealthResponse)
async def readiness_check(
    db: AsyncSession = Depends(get_db_session),
    settings: Settings = Depends(get_settings),
    ai_provider: AIProvider = Depends(get_ai_provider),
) -> Response:
    db_status = "ok"
    try:
        await db.execute(text("SELECT 1"))
    except Exception:
        db_status = "error"

    payload = HealthResponse(
        status="ok" if db_status == "ok" else "degraded",
        app=settings.app_name,
        version=settings.app_version,
        environment=settings.environment,
        provider=ai_provider.provider_name,
        provider_configured=ai_provider.is_configured,
        database=db_status,
        firebase_configured=bool(settings.firebase_project_id or settings.firebase_credentials_path),
        refresh_integration_enabled=settings.refresh_app_integration_enabled,
        device_cap_enabled=settings.device_registration_enabled,
        max_registered_devices=settings.max_registered_devices,
    )
    if db_status != "ok":
        return JSONResponse(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            content=payload.model_dump(),
        )
    return JSONResponse(status_code=status.HTTP_200_OK, content=payload.model_dump())
