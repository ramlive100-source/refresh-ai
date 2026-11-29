import os
from functools import lru_cache
from pathlib import Path
from typing import Literal

from pydantic import Field, SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Application settings loaded from environment variables and optional .env file."""

    model_config = SettingsConfigDict(
        env_file=(".env", "../.env"),
        env_file_encoding="utf-8",
        extra="ignore",
        case_sensitive=False,
    )

    environment: Literal["development", "test", "production"] = "development"
    app_name: str = "REFRESH AI"
    app_version: str = "1.0.0"
    api_prefix: str = "/api/v1"
    log_level: str = "INFO"

    allowed_origins: str = "http://localhost:3000,http://localhost:8080,http://127.0.0.1:8080"
    trusted_hosts: str = "*"
    max_request_bytes: int = Field(default=1048576, ge=1024)
    rate_limit_requests_per_minute: int = Field(default=60, ge=1)
    enroll_rate_limit_per_minute: int = Field(default=10, ge=1, le=60)

    context_max_messages: int = Field(default=16, ge=1, le=100)
    context_max_chars: int = Field(default=24000, ge=500, le=200000)

    gemini_api_key: SecretStr | None = None
    gemini_model: str = "gemini-3.5-flash-lite"
    ai_temperature: float = Field(default=0.7, ge=0.0, le=2.0)
    ai_max_output_tokens: int = Field(default=2048, ge=64, le=65536)
    ai_request_timeout_seconds: float = Field(default=60.0, ge=5.0, le=300.0)
    ai_max_retries: int = Field(default=2, ge=0, le=5)
    ai_max_concurrent_streams: int = Field(default=3, ge=1, le=20)
    ai_device_rpm: int = Field(default=10, ge=1, le=120)
    ai_user_daily_limit: int = Field(default=50, ge=1, le=10000)

    database_url: str = "postgresql+asyncpg://refresh_ai:refresh_ai_dev@localhost:5432/refresh_ai"
    db_pool_size: int = Field(default=3, ge=1, le=20)
    db_max_overflow: int = Field(default=2, ge=0, le=20)
    db_pool_recycle_seconds: int = Field(default=1800, ge=60, le=7200)
    db_ssl_require: bool = False
    redis_url: str | None = None

    firebase_project_id: str | None = None
    firebase_credentials_path: str | None = None
    firebase_check_revoked: bool = False
    firebase_auth_emulator_host: str | None = None

    device_registration_enabled: bool = True
    max_registered_devices: int = Field(default=20, ge=1, le=20)
    device_id_hash_secret: SecretStr | None = None
    device_last_seen_update_seconds: int = Field(default=900, ge=30, le=86400)
    admin_firebase_uids: str = ""

    refresh_app_integration_enabled: bool = False
    refresh_app_api_base_url: str | None = None

    @property
    def cors_origins(self) -> list[str]:
        origins = [item.strip() for item in self.allowed_origins.split(",") if item.strip()]
        return origins

    @property
    def trusted_host_list(self) -> list[str]:
        hosts = [item.strip() for item in self.trusted_hosts.split(",") if item.strip()]
        render_host = os.environ.get("RENDER_EXTERNAL_HOSTNAME", "").strip()
        if render_host and "*" not in hosts and render_host not in hosts:
            hosts.append(render_host)
        return hosts or ["*"]

    @property
    def admin_uid_set(self) -> set[str]:
        return {item.strip() for item in self.admin_firebase_uids.split(",") if item.strip()}

    @property
    def cors_allow_origin_regex(self) -> str | None:
        if self.environment == "production":
            return None
        return r"^https?://(localhost|127\.0\.0\.1)(:\d+)?$"

    @property
    def gemini_configured(self) -> bool:
        return bool(self.gemini_api_key and self.gemini_api_key.get_secret_value().strip())

    @property
    def resolved_firebase_credentials_path(self) -> Path | None:
        raw = (self.firebase_credentials_path or "").strip()
        if not raw:
            return None
        candidate = Path(raw)
        if candidate.is_file():
            return candidate
        if not candidate.is_absolute():
            parent_candidate = Path("..") / candidate
            if parent_candidate.is_file():
                return parent_candidate
        return None

    @property
    def firebase_credentials_configured(self) -> bool:
        if self.resolved_firebase_credentials_path is not None:
            return True
        if self.firebase_auth_emulator_host and self.firebase_project_id:
            return True
        gac = os.environ.get("GOOGLE_APPLICATION_CREDENTIALS", "").strip()
        return bool(gac and Path(gac).is_file())

    @property
    def effective_device_hash_secret(self) -> str:
        if self.device_id_hash_secret and self.device_id_hash_secret.get_secret_value().strip():
            return self.device_id_hash_secret.get_secret_value().strip()
        if self.environment == "production":
            raise ValueError("DEVICE_ID_HASH_SECRET must be set in production.")
        return "refresh-ai-dev-device-hmac-secret-do-not-use-in-prod"

    @property
    def sync_database_url(self) -> str:
        url = self.database_url.strip()
        if url.startswith("postgres://"):
            url = "postgresql+psycopg://" + url[len("postgres://") :]
        elif url.startswith("postgresql://"):
            url = "postgresql+psycopg://" + url[len("postgresql://") :]
        elif "+asyncpg" in url:
            url = url.replace("+asyncpg", "+psycopg", 1)
        elif "+aiosqlite" in url:
            url = url.replace("+aiosqlite", "", 1)
        return url

    def validate_production_config(self) -> None:
        """Fail fast at startup if critical production invariants are violated."""
        if self.environment != "production":
            return
        errors: list[str] = []
        if not self.gemini_configured:
            errors.append("GEMINI_API_KEY must be configured in production.")
        db_lower = self.database_url.lower()
        if self.database_url.startswith("sqlite") or "refresh_ai_dev" in db_lower or "@localhost" in db_lower:
            errors.append("DATABASE_URL must point to persistent cloud PostgreSQL without dev credentials.")
        if self.firebase_credentials_path and self.resolved_firebase_credentials_path is None:
            errors.append("FIREBASE_CREDENTIALS_PATH points to a missing or unreadable file.")
        elif not self.firebase_credentials_configured:
            errors.append(
                "FIREBASE_CREDENTIALS_PATH must point to an existing Firebase service-account JSON file in production."
            )
        if not (self.device_id_hash_secret and len(self.device_id_hash_secret.get_secret_value().strip()) >= 16):
            errors.append("DEVICE_ID_HASH_SECRET (at least 16 chars) must be configured in production.")
        if "*" in self.cors_origins:
            errors.append("ALLOWED_ORIGINS cannot contain wildcard '*' when credentials are enabled.")
        if errors:
            raise RuntimeError("Invalid production configuration: " + " | ".join(errors))


@lru_cache
def get_settings() -> Settings:
    return Settings()

