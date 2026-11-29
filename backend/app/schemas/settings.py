from typing import Literal

from pydantic import BaseModel, Field, field_validator

from app.schemas.auth import UserResponse
from app.schemas.common import validate_optional_http_url

ThemeName = Literal["red_black", "dark_neutral", "light"]
LanguageCode = Literal["en", "hi", "hinglish"]
ResponseStyle = Literal["balanced", "concise", "detailed", "technical"]


class UserSettingsPayload(BaseModel):
    theme: ThemeName = "red_black"
    language: LanguageCode = "en"
    response_style: ResponseStyle = "balanced"
    memory_enabled: bool = True
    memory_auto_suggest: bool = True
    refresh_integration_consent: bool = False


class SettingsUpdateRequest(BaseModel):
    display_name: str | None = Field(default=None, max_length=120)
    photo_url: str | None = Field(default=None, max_length=2048)
    theme: ThemeName | None = None
    language: LanguageCode | None = None
    response_style: ResponseStyle | None = None
    memory_enabled: bool | None = None
    memory_auto_suggest: bool | None = None
    refresh_integration_consent: bool | None = None

    @field_validator("photo_url")
    @classmethod
    def _validate_photo_url(cls, value: str | None) -> str | None:
        return validate_optional_http_url(value)


class SettingsResponse(BaseModel):
    user: UserResponse
    preferences: UserSettingsPayload
    refresh_integration_available: bool

