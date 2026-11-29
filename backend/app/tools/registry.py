from datetime import UTC, datetime

from pydantic import ValidationError

from app.core.config import Settings
from app.core.errors import ForbiddenError, NotFoundError, ValidationAppError
from app.repositories.memory_repo import UsageAndAuditRepository
from app.schemas.tools import ToolDescriptor, ToolExecuteResponse
from app.tools.base import ControlledTool, ToolContext, ToolResult
from app.tools.calculator import CalculatorTool
from app.tools.conversation_search import ConversationSearchTool
from app.tools.datetime_utils import DateTimeUtilsTool
from app.tools.memory_retrieval import MemoryRetrievalTool
from app.tools.refresh_app_data import RefreshAppDataTool


class ToolRegistry:
    def __init__(self, settings: Settings) -> None:
        refresh_tool = RefreshAppDataTool()
        refresh_tool.enabled = bool(
            settings.refresh_app_integration_enabled and settings.refresh_app_api_base_url
        )
        self._tools: dict[str, ControlledTool] = {
            t.name: t
            for t in (
                CalculatorTool(),
                DateTimeUtilsTool(),
                ConversationSearchTool(),
                MemoryRetrievalTool(),
                refresh_tool,
            )
        }

    def list_descriptors(self) -> list[ToolDescriptor]:
        return [
            ToolDescriptor(
                name=t.name,
                description=t.description,
                permission_policy=t.permission_policy,
                requires_confirmation=(t.permission_policy == "requires_confirmation"),
                enabled=t.enabled,
                input_schema=t.input_schema(),
            )
            for t in self._tools.values()
        ]

    def enabled_tools(self) -> list[ControlledTool]:
        return [t for t in self._tools.values() if t.enabled]

    def get(self, name: str) -> ControlledTool:
        tool = self._tools.get(name)
        if tool is None:
            raise NotFoundError(message=f"Unknown tool '{name}'.", code="tool_not_found")
        return tool

    async def execute_tool(
        self,
        *,
        name: str,
        raw_arguments: dict,
        ctx: ToolContext,
    ) -> ToolExecuteResponse:
        tool = self.get(name)
        audit_repo = UsageAndAuditRepository(ctx.db)
        input_summary = f"{name}({str(raw_arguments)[:500]})"

        if not tool.enabled:
            audit = await audit_repo.log_tool_execution(
                user_id=ctx.user_id,
                conversation_id=ctx.conversation_id,
                tool_name=name,
                input_summary=input_summary,
                result_summary="denied: tool disabled",
                status="denied",
                completed_at=datetime.now(UTC),
            )
            await ctx.db.flush()
            raise ForbiddenError(message=f"Tool '{name}' is currently disabled.", code="tool_disabled")

        if tool.permission_policy == "requires_confirmation" and not ctx.confirmed:
            audit = await audit_repo.log_tool_execution(
                user_id=ctx.user_id,
                conversation_id=ctx.conversation_id,
                tool_name=name,
                input_summary=input_summary,
                result_summary="awaiting explicit user confirmation",
                status="awaiting_confirmation",
                completed_at=None,
            )
            await ctx.db.flush()
            return ToolExecuteResponse(
                execution_id=audit.id,
                tool_name=name,
                status="awaiting_confirmation",
                result=None,
                error="Explicit user confirmation is required before running this tool.",
                executed_at=None,
            )

        try:
            parsed = tool.input_model.model_validate(raw_arguments)
        except ValidationError as exc:
            await audit_repo.log_tool_execution(
                user_id=ctx.user_id,
                conversation_id=ctx.conversation_id,
                tool_name=name,
                input_summary=input_summary,
                result_summary=f"validation error: {exc}",
                status="failed",
                completed_at=datetime.now(UTC),
            )
            await ctx.db.flush()
            raise ValidationAppError(
                message="Invalid tool arguments.",
                code="invalid_tool_arguments",
                details={"errors": exc.errors()},
            ) from exc

        result: ToolResult = await tool.execute(parsed, ctx)
        now = datetime.now(UTC)
        audit = await audit_repo.log_tool_execution(
            user_id=ctx.user_id,
            conversation_id=ctx.conversation_id,
            tool_name=name,
            input_summary=input_summary,
            result_summary=result.summary(),
            status="completed" if result.ok else "failed",
            completed_at=now,
        )
        await ctx.db.flush()

        return ToolExecuteResponse(
            execution_id=audit.id,
            tool_name=name,
            status="completed" if result.ok else "failed",
            result=result.data,
            error=result.error,
            executed_at=now,
        )
