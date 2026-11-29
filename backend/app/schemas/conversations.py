import uuid
from datetime import datetime
from typing import Any, Literal

from pydantic import BaseModel, Field

from app.schemas.common import PaginationMeta


class ConversationCreate(BaseModel):
    title: str | None = Field(default=None, min_length=1, max_length=200)


class ConversationUpdate(BaseModel):
    title: str | None = Field(default=None, min_length=1, max_length=200)
    status: Literal["active", "archived"] | None = None


class ConversationSummary(BaseModel):
    id: uuid.UUID
    title: str
    status: str
    created_at: datetime
    updated_at: datetime
    message_count: int = 0
    last_message_preview: str | None = None


class ConversationListResponse(BaseModel):
    items: list[ConversationSummary]
    pagination: PaginationMeta


class MessageResponse(BaseModel):
    id: uuid.UUID
    conversation_id: uuid.UUID
    role: str
    content: str
    status: str
    model: str | None = None
    token_usage: dict[str, Any] | None = None
    client_request_id: str | None = None
    error_code: str | None = None
    error_message: str | None = None
    created_at: datetime

    model_config = {"from_attributes": True}


class ConversationDetailResponse(BaseModel):
    conversation: ConversationSummary
    messages: list[MessageResponse]


class MessageCreateRequest(BaseModel):
    content: str = Field(..., min_length=1, max_length=32000)
    client_request_id: str | None = Field(default=None, max_length=128)
    regenerate_message_id: uuid.UUID | None = None
    use_tools: bool = True


class StreamChatRequest(BaseModel):
    content: str = Field(..., min_length=1, max_length=32000)
    client_request_id: str | None = Field(default=None, max_length=128)
    regenerate_message_id: uuid.UUID | None = None
    use_tools: bool = True


class MemoryCandidatePayload(BaseModel):
    id: uuid.UUID
    category: str
    content: str
    confidence: float


class MessageCreateResponse(BaseModel):
    user_message: MessageResponse
    assistant_message: MessageResponse
    memory_candidates: list[MemoryCandidatePayload] = Field(default_factory=list)

