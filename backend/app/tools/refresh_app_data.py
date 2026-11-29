from typing import Literal

from pydantic import BaseModel, Field

from app.tools.base import ControlledTool, ToolContext, ToolResult

RefreshDomain = Literal[
    "fitness_progress",
    "workouts",
    "daily_steps",
    "calories",
    "protein",
    "water",
    "sleep",
    "weight",
    "study_productivity_goals",
    "habits",
]


class RefreshAppDataInput(BaseModel):
    domain: RefreshDomain = Field(
        default="fitness_progress",
        description="Requested REFRESH personal transformation metric category.",
    )


class RefreshAppDataTool(ControlledTool):
    """Future-ready integration boundary for the REFRESH personal transformation app.

    Stays strictly disabled until a live authenticated REFRESH API endpoint is
    configured AND the user grants explicit integration permission. Never
    fabricates user metrics.
    """

    name = "refresh_app_data"
    description = (
        "Future-ready adapter for authorized REFRESH personal transformation metrics "
        "(disabled until REFRESH API is connected and user permission is granted)."
    )
    input_model = RefreshAppDataInput
    permission_policy = "requires_confirmation"
    enabled = False

    async def execute(self, args: BaseModel, ctx: ToolContext) -> ToolResult:
        assert isinstance(args, RefreshAppDataInput)
        if not ctx.refresh_integration_enabled or not ctx.refresh_api_base_url:
            return ToolResult(
                ok=False,
                error=(
                    "REFRESH app integration is disabled. Connect an authorized REFRESH "
                    "API endpoint before requesting transformation metrics."
                ),
                data={"connected": False, "domain": args.domain},
            )
        if not ctx.refresh_user_consented:
            return ToolResult(
                ok=False,
                error="User has not granted permission to share REFRESH app data.",
                data={"connected": False, "domain": args.domain},
            )
        return ToolResult(
            ok=False,
            error="REFRESH external API transport is awaiting live REFRESH service credentials.",
            data={"connected": False, "domain": args.domain},
        )

