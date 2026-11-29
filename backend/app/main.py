import logging
from contextlib import asynccontextmanager

from fastapi import FastAPI, Request
from fastapi.encoders import jsonable_encoder
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.trustedhost import TrustedHostMiddleware
from fastapi.responses import JSONResponse
from starlette.types import ASGIApp, Receive, Scope, Send

from app.ai.interface import AIProviderError
from app.api.v1 import auth, conversations, devices, health, memories, tools, usage
from app.api.v1 import settings as settings_router
from app.core.config import Settings, get_settings
from app.core.errors import AppException
from app.core.logging import configure_logging, request_id_ctx
from app.database.session import get_engine
from app.security.middleware import RequestContextMiddleware

logger = logging.getLogger(__name__)


def _wrap_trusted_hosts_for_probes(app: ASGIApp, allowed_hosts: list[str]) -> TrustedHostMiddleware:
    trusted = TrustedHostMiddleware(app, allowed_hosts=allowed_hosts)

    class _HealthProbeExemptTrustedHost:
        def __init__(self, inner_app: ASGIApp) -> None:
            self.inner_app = inner_app

        async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
            if scope.get("type") == "http" and scope.get("path") in ("/health", "/ready"):
                await app(scope, receive, send)
                return
            await self.inner_app(scope, receive, send)

    return _HealthProbeExemptTrustedHost(trusted)  # type: ignore[return-value]


@asynccontextmanager
async def _lifespan(app: FastAPI):
    cfg: Settings = getattr(app.state, "settings", get_settings())
    cfg.validate_production_config()
    if cfg.environment == "production" and not cfg.admin_uid_set:
        logger.warning("ADMIN_FIREBASE_UIDS is empty; set your Firebase UID to enable admin device management.")
    yield
    try:
        await get_engine().dispose()
    except Exception:
        logger.debug("Ignoring engine dispose failure during shutdown", exc_info=True)


def create_app(app_settings: Settings | None = None) -> FastAPI:
    cfg = app_settings or get_settings()
    configure_logging(cfg.log_level)

    is_prod = cfg.environment == "production"
    app = FastAPI(
        title=cfg.app_name,
        version=cfg.app_version,
        description="REFRESH AI — Personal AI Assistant Backend (FastAPI + PostgreSQL + Firebase Auth + Gemini Interactions API)",
        openapi_url=None if is_prod else f"{cfg.api_prefix}/openapi.json",
        docs_url=None if is_prod else f"{cfg.api_prefix}/docs",
        redoc_url=None if is_prod else f"{cfg.api_prefix}/redoc",
        lifespan=_lifespan,
    )
    app.state.settings = cfg

    app.add_middleware(
        RequestContextMiddleware,
        max_request_bytes=cfg.max_request_bytes,
    )
    if cfg.trusted_host_list != ["*"]:
        app.add_middleware(
            lambda inner_app: _wrap_trusted_hosts_for_probes(inner_app, cfg.trusted_host_list)
        )
    app.add_middleware(
        CORSMiddleware,
        allow_origins=cfg.cors_origins,
        allow_origin_regex=cfg.cors_allow_origin_regex,
        allow_credentials=True,
        allow_methods=["GET", "POST", "PATCH", "DELETE", "OPTIONS"],
        allow_headers=[
            "Authorization",
            "Content-Type",
            "X-Request-Id",
            "X-Device-Install-Id",
            "X-Device-Id",
        ],
    )

    @app.exception_handler(AppException)
    async def handle_app_exception(_request: Request, exc: AppException) -> JSONResponse:
        return JSONResponse(
            status_code=exc.status_code,
            content={
                "error": {
                    "code": exc.code,
                    "message": exc.message,
                    "request_id": request_id_ctx.get(),
                    "details": exc.details,
                }
            },
        )

    @app.exception_handler(AIProviderError)
    async def handle_ai_provider_error(_request: Request, exc: AIProviderError) -> JSONResponse:
        return JSONResponse(
            status_code=exc.status_code or 502,
            content={
                "error": {
                    "code": exc.code,
                    "message": exc.message,
                    "request_id": request_id_ctx.get(),
                    "details": {"retryable": exc.retryable},
                }
            },
        )

    @app.exception_handler(RequestValidationError)
    async def handle_validation_error(_request: Request, exc: RequestValidationError) -> JSONResponse:
        return JSONResponse(
            status_code=422,
            content={
                "error": {
                    "code": "validation_error",
                    "message": "Invalid request payload.",
                    "request_id": request_id_ctx.get(),
                    "details": {"errors": jsonable_encoder(exc.errors())},
                }
            },
        )

    @app.exception_handler(Exception)
    async def handle_unexpected_exception(_request: Request, exc: Exception) -> JSONResponse:
        logger.exception("Unhandled server exception (request_id=%s)", request_id_ctx.get(), exc_info=exc)
        return JSONResponse(
            status_code=500,
            content={
                "error": {
                    "code": "internal_error",
                    "message": "An unexpected internal server error occurred.",
                    "request_id": request_id_ctx.get(),
                    "details": {},
                }
            },
        )

    app.include_router(health.router)
    app.include_router(auth.router, prefix=cfg.api_prefix)
    app.include_router(devices.router, prefix=cfg.api_prefix)
    app.include_router(conversations.router, prefix=cfg.api_prefix)
    app.include_router(memories.router, prefix=cfg.api_prefix)
    app.include_router(settings_router.router, prefix=cfg.api_prefix)
    app.include_router(usage.router, prefix=cfg.api_prefix)
    app.include_router(tools.router, prefix=cfg.api_prefix)

    return app


app = create_app()
