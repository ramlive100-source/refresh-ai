from fastapi import APIRouter, Depends, Response, status
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import rate_limited_user
from app.core.config import Settings, get_settings
from app.database.session import get_db_session
from app.models.entities import User
from app.repositories.user_repo import UserRepository
from app.schemas.auth import AuthSyncRequest, DataExportResponse, UserResponse
from app.services.settings_service import export_user_data

router = APIRouter(prefix="/auth", tags=["auth"])


@router.post("/sync", response_model=UserResponse)
async def sync_authenticated_user(
    payload: AuthSyncRequest,
    user: User = Depends(rate_limited_user),
    db: AsyncSession = Depends(get_db_session),
) -> UserResponse:
    repo = UserRepository(db)
    fields_set = payload.model_fields_set
    if "display_name" in fields_set or "photo_url" in fields_set:
        await repo.update_profile(
            user,
            display_name=payload.display_name,
            photo_url=payload.photo_url,
            update_display_name="display_name" in fields_set and payload.display_name is not None,
            update_photo_url="photo_url" in fields_set and payload.photo_url is not None,
        )
        await db.commit()
        await db.refresh(user)
    return UserResponse.model_validate(user)


@router.get("/me", response_model=UserResponse)
async def get_authenticated_user(
    user: User = Depends(rate_limited_user),
) -> UserResponse:
    return UserResponse.model_validate(user)


@router.get("/export", response_model=DataExportResponse)
async def export_authenticated_user_data(
    user: User = Depends(rate_limited_user),
    db: AsyncSession = Depends(get_db_session),
    settings: Settings = Depends(get_settings),
) -> DataExportResponse:
    return await export_user_data(db, user, settings)


@router.delete("/me", status_code=status.HTTP_204_NO_CONTENT)
async def delete_authenticated_user(
    user: User = Depends(rate_limited_user),
    db: AsyncSession = Depends(get_db_session),
) -> Response:
    repo = UserRepository(db)
    await repo.delete_user(user)
    await db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)

