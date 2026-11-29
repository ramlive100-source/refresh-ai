import asyncio
import uuid

from fastapi import APIRouter, Depends, Query, Request, Response, status
from fastapi.responses import StreamingResponse
from sqlalchemy.ext.asyncio import AsyncSession

from app.ai.interface import AIProvider
from app.api.deps import (
    AuthenticatedDeviceContext,
    enforce_ai_generation_limits,
    get_ai_concurrency_semaphore,
    get_ai_provider,
    get_tool_registry,
    require_active_device,
)
from app.core.config import Settings, get_settings
from app.core.errors import AIQuotaExceededError
from app.core.logging import request_id_ctx
from app.database.session import get_db_session
from app.repositories.conversation_repo import ConversationRepository
from app.schemas.common import PaginationMeta
from app.schemas.conversations import (
    ConversationCreate,
    ConversationDetailResponse,
    ConversationListResponse,
    ConversationSummary,
    ConversationUpdate,
    MessageCreateRequest,
    MessageCreateResponse,
    MessageResponse,
    StreamChatRequest,
)
from app.services.chat_service import ChatService
from app.tools.registry import ToolRegistry

router = APIRouter(prefix="/conversations", tags=["conversations"])


def _to_summary(conv, msg_count: int, preview: str | None) -> ConversationSummary:
    return ConversationSummary(
        id=conv.id,
        title=conv.title,
        status=conv.status,
        created_at=conv.created_at,
        updated_at=conv.updated_at,
        message_count=msg_count,
        last_message_preview=preview,
    )


@router.post("", response_model=ConversationSummary, status_code=status.HTTP_201_CREATED)
async def create_conversation(
    payload: ConversationCreate,
    ctx: AuthenticatedDeviceContext = Depends(require_active_device),
    db: AsyncSession = Depends(get_db_session),
) -> ConversationSummary:
    repo = ConversationRepository(db)
    conv = await repo.create(user_id=ctx.user.id, title=payload.title or "New Conversation")
    await db.commit()
    await db.refresh(conv)
    return _to_summary(conv, 0, None)


@router.get("", response_model=ConversationListResponse)
async def list_conversations(
    status_filter: str | None = Query(default=None, alias="status", pattern="^(active|archived)$"),
    search: str | None = Query(default=None, max_length=120),
    limit: int = Query(default=20, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    ctx: AuthenticatedDeviceContext = Depends(require_active_device),
    db: AsyncSession = Depends(get_db_session),
) -> ConversationListResponse:
    repo = ConversationRepository(db)
    rows, total = await repo.list_owned(
        user_id=ctx.user.id,
        status=status_filter,
        search=search,
        limit=limit,
        offset=offset,
    )
    items = [_to_summary(conv, count, preview) for conv, count, preview in rows]
    return ConversationListResponse(
        items=items,
        pagination=PaginationMeta(
            total=total,
            limit=limit,
            offset=offset,
            has_more=(offset + len(items)) < total,
        ),
    )


@router.get("/{conversation_id}", response_model=ConversationDetailResponse)
async def get_conversation(
    conversation_id: uuid.UUID,
    ctx: AuthenticatedDeviceContext = Depends(require_active_device),
    db: AsyncSession = Depends(get_db_session),
) -> ConversationDetailResponse:
    repo = ConversationRepository(db)
    conv = await repo.get_owned(conversation_id=conversation_id, user_id=ctx.user.id)
    msgs = await repo.list_messages(conversation_id=conv.id, user_id=ctx.user.id)
    preview = msgs[-1].content[:140] if msgs else None
    return ConversationDetailResponse(
        conversation=_to_summary(conv, len(msgs), preview),
        messages=[MessageResponse.model_validate(m) for m in msgs],
    )


@router.patch("/{conversation_id}", response_model=ConversationSummary)
async def update_conversation(
    conversation_id: uuid.UUID,
    payload: ConversationUpdate,
    ctx: AuthenticatedDeviceContext = Depends(require_active_device),
    db: AsyncSession = Depends(get_db_session),
) -> ConversationSummary:
    repo = ConversationRepository(db)
    conv = await repo.get_owned(conversation_id=conversation_id, user_id=ctx.user.id)
    await repo.update(conv, title=payload.title, status=payload.status)
    await db.commit()
    await db.refresh(conv)
    msgs = await repo.list_messages(conversation_id=conv.id, user_id=ctx.user.id)
    preview = msgs[-1].content[:140] if msgs else None
    return _to_summary(conv, len(msgs), preview)


@router.delete("/{conversation_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_conversation(
    conversation_id: uuid.UUID,
    ctx: AuthenticatedDeviceContext = Depends(require_active_device),
    db: AsyncSession = Depends(get_db_session),
) -> Response:
    repo = ConversationRepository(db)
    conv = await repo.get_owned(conversation_id=conversation_id, user_id=ctx.user.id)
    await repo.delete(conv)
    await db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


async def _acquire_ai_slot(sem: asyncio.Semaphore) -> None:
    try:
        await asyncio.wait_for(sem.acquire(), timeout=0.5)
    except TimeoutError as exc:
        raise AIQuotaExceededError(
            "REFRESH AI is currently handling maximum concurrent free-tier generations. Please retry in a few seconds.",
            retry_after_seconds=10,
        ) from exc


@router.post("/{conversation_id}/messages", response_model=MessageCreateResponse)
async def send_message(
    conversation_id: uuid.UUID,
    payload: MessageCreateRequest,
    ctx: AuthenticatedDeviceContext = Depends(enforce_ai_generation_limits),
    db: AsyncSession = Depends(get_db_session),
    settings: Settings = Depends(get_settings),
    ai_provider: AIProvider = Depends(get_ai_provider),
    tool_registry: ToolRegistry = Depends(get_tool_registry),
    ai_semaphore: asyncio.Semaphore = Depends(get_ai_concurrency_semaphore),
) -> MessageCreateResponse:
    await _acquire_ai_slot(ai_semaphore)
    try:
        service = ChatService(
            db=db,
            settings=settings,
            ai_provider=ai_provider,
            tool_registry=tool_registry,
        )
        return await service.send_message(user=ctx.user, conversation_id=conversation_id, payload=payload)
    finally:
        ai_semaphore.release()


@router.post("/{conversation_id}/stream")
async def stream_message(
    conversation_id: uuid.UUID,
    payload: StreamChatRequest,
    request: Request,
    ctx: AuthenticatedDeviceContext = Depends(enforce_ai_generation_limits),
    db: AsyncSession = Depends(get_db_session),
    settings: Settings = Depends(get_settings),
    ai_provider: AIProvider = Depends(get_ai_provider),
    tool_registry: ToolRegistry = Depends(get_tool_registry),
    ai_semaphore: asyncio.Semaphore = Depends(get_ai_concurrency_semaphore),
) -> StreamingResponse:
    # Verify conversation ownership eagerly before opening SSE stream
    repo = ConversationRepository(db)
    await repo.get_owned(conversation_id=conversation_id, user_id=ctx.user.id)

    await _acquire_ai_slot(ai_semaphore)
    service = ChatService(
        db=db,
        settings=settings,
        ai_provider=ai_provider,
        tool_registry=tool_registry,
    )
    req_id = request_id_ctx.get()

    async def event_generator():
        try:
            async for chunk in service.stream_message(
                user=ctx.user,
                conversation_id=conversation_id,
                payload=payload,
                request_id=req_id,
                is_disconnected=request.is_disconnected,
            ):
                yield chunk
        finally:
            ai_semaphore.release()

    return StreamingResponse(
        event_generator(),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache, no-transform",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no",
        },
    )
