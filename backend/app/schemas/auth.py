import uuid
from datetime import datetime
from typing import Any

from pydantic import BaseModel, Field, field_validator

from app.schemas.common import validate_optional_http_url


class AuthSyncRequest(BaseModel):
    display_name: str | None = Field(default=None, max_length=120)
    photo_url: str | None = Field(default=None, max_length=2048)

    @field_validator("photo_url")
    @classmethod
    def _validate_photo_url(cls, value: str | None) -> str | None:
        return validate_optional_http_url(value)


class UserResponse(BaseModel):
    id: uuid.UUID
    firebase_uid: str
    email: str
    display_name: str | None = None
    photo_url: str | None = None
    is_admin: bool = False
    created_at: datetime
    updated_at: datetime

    model_config = {"from_attributes": True}


class DataExportResponse(BaseModel):
    exported_at: datetime
    user: UserResponse
    preferences: dict[str, Any]
    conversations: list[dict[str, Any]]
    memories: list[dict[str, Any]]
    usage_summary: dict[str, Any]

