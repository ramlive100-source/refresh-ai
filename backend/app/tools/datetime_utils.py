from datetime import UTC, datetime
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

from pydantic import BaseModel, Field

from app.tools.base import ControlledTool, ToolContext, ToolResult


class DateTimeUtilsInput(BaseModel):
    timezone_name: str = Field(default="UTC", max_length=64, description="IANA timezone name, e.g. UTC or Asia/Kolkata.")
    compare_iso_date: str | None = Field(
        default=None,
        max_length=32,
        description="Optional YYYY-MM-DD date to calculate day difference from today.",
    )


class DateTimeUtilsTool(ControlledTool):
    name = "datetime_utils"
    description = "Get current date/time in a specified timezone and compute day differences."
    input_model = DateTimeUtilsInput
    permission_policy = "read_only"

    async def execute(self, args: BaseModel, ctx: ToolContext) -> ToolResult:
        assert isinstance(args, DateTimeUtilsInput)
        try:
            tz = ZoneInfo(args.timezone_name)
        except ZoneInfoNotFoundError:
            return ToolResult(ok=False, error=f"Unknown timezone '{args.timezone_name}'.")

        now_utc = datetime.now(UTC)
        now_local = now_utc.astimezone(tz)
        payload: dict[str, object] = {
            "timezone": args.timezone_name,
            "iso_datetime": now_local.isoformat(),
            "date": now_local.date().isoformat(),
            "time_24h": now_local.strftime("%H:%M:%S"),
            "weekday": now_local.strftime("%A"),
            "utc_iso": now_utc.isoformat(),
        }
        if args.compare_iso_date:
            try:
                target = datetime.strptime(args.compare_iso_date.strip(), "%Y-%m-%d").date()
                payload["days_difference"] = (target - now_local.date()).days
            except ValueError:
                return ToolResult(ok=False, error="compare_iso_date must match YYYY-MM-DD.")
        return ToolResult(ok=True, data=payload)
