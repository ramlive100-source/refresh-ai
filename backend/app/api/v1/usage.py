from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import AuthenticatedDeviceContext, require_active_device
from app.database.session import get_db_session
from app.schemas.usage import UsageSummaryResponse
from app.services.settings_service import UsageService

router = APIRouter(prefix="/usage", tags=["usage"])


@router.get("/summary", response_model=UsageSummaryResponse)
async def get_usage_summary(
    ctx: AuthenticatedDeviceContext = Depends(require_active_device),
    db: AsyncSession = Depends(get_db_session),
) -> UsageSummaryResponse:
    service = UsageService(db)
    return await service.get_summary(ctx.user.id)
