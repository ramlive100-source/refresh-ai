import uuid
from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field

from app.schemas.common import PaginationMeta

MemoryCategory = Literal[
    "personal_preferences",
    "communication_preferences",
    "goals",
    "ongoing_projects",
    "non_sensitive_context",
    "user_approved_facts",
]


class MemoryCreate(BaseModel):
    category: MemoryCategory
    content: str = Field(..., min_length=2, max_length=1000)
    source: Literal["user_created", "assistant_suggested"] = "user_created"
    confidence: float = Field(default=1.0, ge=0.0, le=1.0)
    user_approved: bool = True


class MemoryUpdate(BaseModel):
    category: MemoryCategory | None = None
    content: str | None = Field(default=None, min_length=2, max_length=1000)
    user_approved: bool | None = None
    is_active: bool | None = None


class MemoryResponse(BaseModel):
    id: uuid.UUID
    category: str
    content: str
    source: str
    confidence: float
    user_approved: bool
    is_active: bool
    created_at: datetime
    updated_at: datetime

    model_config = {"from_attributes": True}


class MemoryListResponse(BaseModel):
    items: list[MemoryResponse]
    pagination: PaginationMeta


class MemoryClearResponse(BaseModel):
    deleted_count: int

