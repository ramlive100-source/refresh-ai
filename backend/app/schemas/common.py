from urllib.parse import urlparse

from pydantic import BaseModel


def validate_optional_http_url(value: str | None) -> str | None:
    """Validate optional image/avatar URLs to permit only http(s) schemes."""
    if value is None:
        return None
    cleaned = value.strip()
    if not cleaned:
        return None
    parsed = urlparse(cleaned)
    if parsed.scheme not in ("http", "https") or not parsed.netloc:
        raise ValueError("URL must be a valid http:// or https:// address.")
    return cleaned


class PaginationMeta(BaseModel):
    total: int
    limit: int
    offset: int
    has_more: bool


class HealthResponse(BaseModel):
    status: str
    app: str
    version: str
    environment: str
    provider: str
    provider_configured: bool
    database: str
    firebase_configured: bool
    refresh_integration_enabled: bool
    device_cap_enabled: bool = True
    max_registered_devices: int = 20

