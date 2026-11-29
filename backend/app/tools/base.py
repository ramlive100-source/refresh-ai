import uuid
from dataclasses import dataclass
from typing import Any, Literal

from pydantic import BaseModel
from sqlalchemy.ext.asyncio import AsyncSession

PermissionPolicy = Literal["read_only", "requires_confirmation"]


@dataclass
class ToolContext:
    user_id: uuid.UUID
    db: AsyncSession
    conversation_id: uuid.UUID | None = None
    memory_enabled: bool = True
    refresh_integration_enabled: bool = False
    refresh_user_consented: bool = False
    refresh_api_base_url: str | None = None
    confirmed: bool = False


@dataclass
class ToolResult:
    ok: bool
    data: dict[str, Any] | None = None
    error: str | None = None

    def summary(self) -> str:
        if not self.ok:
            return f"error: {self.error or 'unknown'}"
        return str(self.data)[:900]


class ControlledTool:
    name: str
    description: str
    input_model: type[BaseModel]
    permission_policy: PermissionPolicy = "read_only"
    enabled: bool = True

    def input_schema(self) -> dict[str, Any]:
        return self.input_model.model_json_schema()

    async def execute(self, args: BaseModel, ctx: ToolContext) -> ToolResult:
        raise NotImplementedError

