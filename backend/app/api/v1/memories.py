import uuid

from fastapi import APIRouter, Depends, Query, Response, status
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import AuthenticatedDeviceContext, require_active_device
from app.core.errors import ValidationAppError
from app.database.session import get_db_session
from app.memory.sensitivity import detect_sensitive_content
from app.repositories.memory_repo import MemoryRepository
from app.schemas.common import PaginationMeta
from app.schemas.memories import (
    MemoryClearResponse,
    MemoryCreate,
    MemoryListResponse,
    MemoryResponse,
    MemoryUpdate,
)

router = APIRouter(prefix="/memories", tags=["memories"])


@router.get("", response_model=MemoryListResponse)
async def list_memories(
    category: str | None = Query(default=None, max_length=64),
    search: str | None = Query(default=None, max_length=120),
    approved_only: bool | None = Query(default=None),
    active_only: bool | None = Query(default=None),
    limit: int = Query(default=50, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    ctx: AuthenticatedDeviceContext = Depends(require_active_device),
    db: AsyncSession = Depends(get_db_session),
) -> MemoryListResponse:
    repo = MemoryRepository(db)
    items, total = await repo.list_owned(
        user_id=ctx.user.id,
        category=category,
        search=search,
        approved_only=approved_only,
        active_only=active_only,
        limit=limit,
        offset=offset,
    )
    return MemoryListResponse(
        items=[MemoryResponse.model_validate(item) for item in items],
        pagination=PaginationMeta(
            total=total,
            limit=limit,
            offset=offset,
            has_more=(offset + len(items)) < total,
        ),
    )


@router.post("", response_model=MemoryResponse, status_code=status.HTTP_201_CREATED)
async def create_memory(
    payload: MemoryCreate,
    ctx: AuthenticatedDeviceContext = Depends(require_active_device),
    db: AsyncSession = Depends(get_db_session),
) -> MemoryResponse:
    is_sensitive, reason = detect_sensitive_content(payload.content)
    if is_sensitive:
        raise ValidationAppError(
            message="Sensitive secrets, passwords, tokens, or financial credentials cannot be saved to memory.",
            code="sensitive_memory_blocked",
            details={"reason": reason},
        )

    repo = MemoryRepository(db)
    mem = await repo.create(
        user_id=ctx.user.id,
        category=payload.category,
        content=payload.content,
        source=payload.source,
        confidence=payload.confidence,
        user_approved=payload.user_approved,
        is_active=True,
    )
    await db.commit()
    await db.refresh(mem)
    return MemoryResponse.model_validate(mem)


@router.patch("/{memory_id}", response_model=MemoryResponse)
async def update_memory(
    memory_id: uuid.UUID,
    payload: MemoryUpdate,
    ctx: AuthenticatedDeviceContext = Depends(require_active_device),
    db: AsyncSession = Depends(get_db_session),
) -> MemoryResponse:
    if payload.content is not None:
        is_sensitive, reason = detect_sensitive_content(payload.content)
        if is_sensitive:
            raise ValidationAppError(
                message="Sensitive secrets, passwords, tokens, or financial credentials cannot be saved to memory.",
                code="sensitive_memory_blocked",
                details={"reason": reason},
            )

    repo = MemoryRepository(db)
    mem = await repo.get_owned(memory_id=memory_id, user_id=ctx.user.id)
    await repo.update(
        mem,
        category=payload.category,
        content=payload.content,
        user_approved=payload.user_approved,
        is_active=payload.is_active,
    )
    await db.commit()
    await db.refresh(mem)
    return MemoryResponse.model_validate(mem)


@router.delete("/{memory_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_memory(
    memory_id: uuid.UUID,
    ctx: AuthenticatedDeviceContext = Depends(require_active_device),
    db: AsyncSession = Depends(get_db_session),
) -> Response:
    repo = MemoryRepository(db)
    mem = await repo.get_owned(memory_id=memory_id, user_id=ctx.user.id)
    await repo.delete(mem)
    await db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.delete("", response_model=MemoryClearResponse)
async def clear_all_memories(
    ctx: AuthenticatedDeviceContext = Depends(require_active_device),
    db: AsyncSession = Depends(get_db_session),
) -> MemoryClearResponse:
    repo = MemoryRepository(db)
    deleted = await repo.clear_all_for_user(user_id=ctx.user.id)
    await db.commit()
    return MemoryClearResponse(deleted_count=deleted)

