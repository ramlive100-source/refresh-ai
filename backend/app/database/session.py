import ssl
from collections.abc import AsyncIterator
from functools import lru_cache
from typing import Any
from urllib.parse import parse_qs, urlencode, urlparse, urlunparse

from sqlalchemy import event
from sqlalchemy.ext.asyncio import AsyncEngine, AsyncSession, async_sessionmaker, create_async_engine

from app.core.config import get_settings


def prepare_async_database_url(database_url: str, *, force_ssl: bool = False) -> tuple[str, dict[str, Any]]:
    """Normalize PostgreSQL URLs for asyncpg while extracting TLS options safely."""
    raw = database_url.strip()
    if raw.startswith("sqlite"):
        return raw, {}

    if raw.startswith("postgres://"):
        raw = "postgresql+asyncpg://" + raw[len("postgres://") :]
    elif raw.startswith("postgresql://"):
        raw = "postgresql+asyncpg://" + raw[len("postgresql://") :]
    elif raw.startswith("postgresql+psycopg://"):
        raw = "postgresql+asyncpg://" + raw[len("postgresql+psycopg://") :]

    parsed = urlparse(raw)
    query = parse_qs(parsed.query, keep_blank_values=True)
    sslmode_vals = [v.lower() for v in query.pop("sslmode", [])]
    ssl_vals = [v.lower() for v in query.pop("ssl", [])]
    pgbouncer_vals = [v.lower() for v in query.pop("pgbouncer", [])]
    query.pop("channel_binding", None)

    needs_ssl = force_ssl or any(v in ("require", "verify-ca", "verify-full") for v in sslmode_vals) or (
        "true" in ssl_vals or "require" in ssl_vals
    )
    clean_query = urlencode([(k, v) for k, vals in query.items() for v in vals])
    normalized_url = urlunparse(parsed._replace(query=clean_query))

    connect_args: dict[str, Any] = {}
    if needs_ssl:
        connect_args["ssl"] = ssl.create_default_context()
    host = (parsed.hostname or "").lower()
    if "-pooler." in host or "true" in pgbouncer_vals:
        connect_args["statement_cache_size"] = 0
    return normalized_url, connect_args


def build_async_engine(
    database_url: str,
    *,
    pool_size: int = 3,
    max_overflow: int = 2,
    pool_recycle: int = 1800,
    force_ssl: bool = False,
) -> AsyncEngine:
    normalized_url, connect_args = prepare_async_database_url(database_url, force_ssl=force_ssl)
    is_sqlite = normalized_url.startswith("sqlite")
    kwargs: dict[str, Any] = {
        "echo": False,
        "pool_pre_ping": not is_sqlite,
    }
    if not is_sqlite:
        kwargs["pool_size"] = pool_size
        kwargs["max_overflow"] = max_overflow
        kwargs["pool_recycle"] = pool_recycle
        if connect_args:
            kwargs["connect_args"] = connect_args

    engine = create_async_engine(normalized_url, **kwargs)
    if is_sqlite:
        @event.listens_for(engine.sync_engine, "connect")
        def _enable_sqlite_foreign_keys(dbapi_connection, _connection_record) -> None:
            cursor = dbapi_connection.cursor()
            cursor.execute("PRAGMA foreign_keys=ON")
            cursor.close()
    return engine


@lru_cache
def get_engine() -> AsyncEngine:
    settings = get_settings()
    return build_async_engine(
        settings.database_url,
        pool_size=settings.db_pool_size,
        max_overflow=settings.db_max_overflow,
        pool_recycle=settings.db_pool_recycle_seconds,
        force_ssl=settings.db_ssl_require,
    )


@lru_cache
def get_session_factory() -> async_sessionmaker[AsyncSession]:
    return async_sessionmaker(
        bind=get_engine(),
        class_=AsyncSession,
        expire_on_commit=False,
        autoflush=False,
    )


async def get_db_session() -> AsyncIterator[AsyncSession]:
    factory = get_session_factory()
    async with factory() as session:
        yield session
