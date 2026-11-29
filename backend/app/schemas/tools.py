import uuid
from datetime import datetime
from typing import Any, Literal

from pydantic import BaseModel, Field


class ToolDescriptor(BaseModel):
    name: str
    description: str
    permission_policy: Literal["read_only", "requires_confirmation"]
    requires_confirmation: bool
    enabled: bool
    input_schema: dict[str, Any]


class ToolListResponse(BaseModel):
    tools: list[ToolDescriptor]


class ToolExecuteRequest(BaseModel):
    arguments: dict[str, Any] = Field(default_factory=dict)
    conversation_id: uuid.UUID | None = None
    confirmed: bool = False


class ToolExecuteResponse(BaseModel):
    execution_id: uuid.UUID
    tool_name: str
    status: str
    result: dict[str, Any] | None = None
    error: str | None = None
    executed_at: datetime | None = None

