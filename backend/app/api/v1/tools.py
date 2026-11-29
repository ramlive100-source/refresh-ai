from fastapi import APIRouter, Depends, status
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import AuthenticatedDeviceContext, get_tool_registry, require_active_device
from app.core.config import Settings, get_settings
from app.database.session import get_db_session
from app.repositories.conversation_repo import ConversationRepository
from app.repositories.memory_repo import UsageAndAuditRepository
from app.schemas.feedback import FeedbackCreate, FeedbackResponse
from app.schemas.tools import ToolExecuteRequest, ToolExecuteResponse, ToolListResponse
from app.services.settings_service import SettingsService
from app.tools.base import ToolContext
from app.tools.registry import ToolRegistry

router = APIRouter(tags=["tools"])


@router.get("/tools", response_model=ToolListResponse)
async def list_tools(
    _ctx: AuthenticatedDeviceContext = Depends(require_active_device),
    registry: ToolRegistry = Depends(get_tool_registry),
) -> ToolListResponse:
    return ToolListResponse(tools=registry.list_descriptors())


@router.get("/tools/executions")
async def list_tool_executions(
    ctx: AuthenticatedDeviceContext = Depends(require_active_device),
    db: AsyncSession = Depends(get_db_session),
) -> dict:
    repo = UsageAndAuditRepository(db)
    rows = await repo.list_tool_executions(user_id=ctx.user.id, limit=30)
    return {
        "items": [
            {
                "id": str(r.id),
                "tool_name": r.tool_name,
                "input_summary": r.input_summary,
                "result_summary": r.result_summary,
                "status": r.status,
                "created_at": r.created_at.isoformat(),
                "completed_at": r.completed_at.isoformat() if r.completed_at else None,
            }
            for r in rows
        ]
    }


@router.post("/tools/{tool_name}/execute", response_model=ToolExecuteResponse)
async def execute_tool(
    tool_name: str,
    payload: ToolExecuteRequest,
    ctx: AuthenticatedDeviceContext = Depends(require_active_device),
    db: AsyncSession = Depends(get_db_session),
    settings: Settings = Depends(get_settings),
    registry: ToolRegistry = Depends(get_tool_registry),
) -> ToolExecuteResponse:
    if payload.conversation_id is not None:
        conv_repo = ConversationRepository(db)
        await conv_repo.get_owned(conversation_id=payload.conversation_id, user_id=ctx.user.id)

    prefs = await SettingsService(db, settings).get_settings_payload(ctx.user.id)
    tool_ctx = ToolContext(
        user_id=ctx.user.id,
        db=db,
        conversation_id=payload.conversation_id,
        memory_enabled=prefs.memory_enabled,
        refresh_integration_enabled=settings.refresh_app_integration_enabled,
        refresh_user_consented=prefs.refresh_integration_consent,
        refresh_api_base_url=settings.refresh_app_api_base_url,
        confirmed=payload.confirmed,
    )
    response = await registry.execute_tool(name=tool_name, raw_arguments=payload.arguments, ctx=tool_ctx)
    await db.commit()
    return response


@router.post("/feedback", response_model=FeedbackResponse, status_code=status.HTTP_201_CREATED)
async def submit_feedback(
    payload: FeedbackCreate,
    ctx: AuthenticatedDeviceContext = Depends(require_active_device),
    db: AsyncSession = Depends(get_db_session),
) -> FeedbackResponse:
    if payload.conversation_id is not None:
        conv_repo = ConversationRepository(db)
        await conv_repo.get_owned(conversation_id=payload.conversation_id, user_id=ctx.user.id)
    if payload.message_id is not None:
        conv_repo = ConversationRepository(db)
        await conv_repo.require_owned_message(
            message_id=payload.message_id,
            user_id=ctx.user.id,
            conversation_id=payload.conversation_id,
        )

    audit_repo = UsageAndAuditRepository(db)
    fb = await audit_repo.create_feedback(
        user_id=ctx.user.id,
        conversation_id=payload.conversation_id,
        message_id=payload.message_id,
        rating=payload.rating,
        comment=payload.comment,
    )
    await db.commit()
    await db.refresh(fb)
    return FeedbackResponse.model_validate(fb)
