from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import AuthenticatedDeviceContext, require_active_device
from app.core.config import Settings, get_settings
from app.database.session import get_db_session
from app.schemas.settings import SettingsResponse, SettingsUpdateRequest
from app.services.settings_service import SettingsService

router = APIRouter(prefix="/settings", tags=["settings"])


@router.get("", response_model=SettingsResponse)
async def get_user_settings(
    ctx: AuthenticatedDeviceContext = Depends(require_active_device),
    db: AsyncSession = Depends(get_db_session),
    settings: Settings = Depends(get_settings),
) -> SettingsResponse:
    service = SettingsService(db, settings)
    return await service.get_settings(ctx.user)


@router.patch("", response_model=SettingsResponse)
async def update_user_settings(
    payload: SettingsUpdateRequest,
    ctx: AuthenticatedDeviceContext = Depends(require_active_device),
    db: AsyncSession = Depends(get_db_session),
    settings: Settings = Depends(get_settings),
) -> SettingsResponse:
    service = SettingsService(db, settings)
    return await service.update_settings(ctx.user, payload)
