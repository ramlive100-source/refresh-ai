import asyncio
import os
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path
from typing import Any, Protocol

import firebase_admin
from fastapi import Depends, Header
from firebase_admin import auth as firebase_auth
from firebase_admin import credentials
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings, get_settings
from app.core.errors import ServiceUnavailableError, UnauthorizedError
from app.database.session import get_db_session
from app.models.entities import User
from app.repositories.user_repo import UserRepository


@dataclass(frozen=True)
class AuthenticatedIdentity:
    firebase_uid: str
    email: str
    display_name: str | None = None
    photo_url: str | None = None
    email_verified: bool = False


class TokenVerifier(Protocol):
    async def verify_id_token(self, token: str) -> AuthenticatedIdentity:
        """Verify an ID token and return the authenticated identity."""


class FirebaseTokenVerifier:
    """Verifies Firebase ID tokens using Firebase Admin SDK."""

    def __init__(self, settings: Settings) -> None:
        self._settings = settings
        self._app = self._ensure_firebase_app(settings)

    @staticmethod
    def _ensure_firebase_app(settings: Settings) -> firebase_admin.App | None:
        if settings.firebase_auth_emulator_host:
            os.environ["FIREBASE_AUTH_EMULATOR_HOST"] = settings.firebase_auth_emulator_host

        try:
            return firebase_admin.get_app("refresh_ai")
        except ValueError:
            pass

        if not settings.firebase_project_id and not settings.firebase_credentials_path:
            return None

        options: dict[str, Any] = {}
        if settings.firebase_project_id:
            options["projectId"] = settings.firebase_project_id

        cred = None
        if settings.firebase_credentials_path:
            raw_path = Path(settings.firebase_credentials_path)
            resolved = raw_path if raw_path.is_absolute() or raw_path.exists() else (Path("..") / raw_path)
            if not resolved.is_file():
                return None
            try:
                cred = credentials.Certificate(str(resolved))
            except Exception:
                return None
        elif not settings.firebase_auth_emulator_host:
            try:
                cred = credentials.ApplicationDefault()
            except Exception:
                cred = None

        try:
            return firebase_admin.initialize_app(cred, options=options or None, name="refresh_ai")
        except Exception:
            return None

    async def verify_id_token(self, token: str) -> AuthenticatedIdentity:
        if self._app is None:
            raise ServiceUnavailableError(
                message="Firebase authentication is not configured on this server.",
                code="auth_not_configured",
            )
        try:
            decoded = await asyncio.to_thread(
                firebase_auth.verify_id_token,
                token,
                app=self._app,
                check_revoked=self._settings.firebase_check_revoked,
            )
        except firebase_auth.ExpiredIdTokenError as exc:
            raise UnauthorizedError(message="Session expired. Please sign in again.", code="token_expired") from exc
        except firebase_auth.RevokedIdTokenError as exc:
            raise UnauthorizedError(message="Session revoked. Please sign in again.", code="token_revoked") from exc
        except firebase_auth.UserDisabledError as exc:
            raise UnauthorizedError(message="This account has been disabled.", code="user_disabled") from exc
        except (firebase_auth.InvalidIdTokenError, ValueError) as exc:
            raise UnauthorizedError(message="Invalid authentication token.", code="invalid_token") from exc
        except Exception as exc:
            raise UnauthorizedError(message="Unable to verify authentication token.", code="auth_verification_failed") from exc

        uid = str(decoded.get("uid") or decoded.get("sub") or "").strip()
        if not uid:
            raise UnauthorizedError(message="Token missing subject claim.", code="invalid_token")

        email = str(decoded.get("email") or f"{uid}@users.refresh.invalid").strip()
        return AuthenticatedIdentity(
            firebase_uid=uid,
            email=email,
            display_name=decoded.get("name"),
            photo_url=decoded.get("picture"),
            email_verified=bool(decoded.get("email_verified", False)),
        )


@lru_cache
def get_token_verifier() -> TokenVerifier:
    return FirebaseTokenVerifier(get_settings())


def extract_bearer_token(authorization: str | None) -> str:
    if not authorization:
        raise UnauthorizedError(message="Missing Authorization bearer token.", code="missing_token")
    parts = authorization.strip().split(" ", 1)
    if len(parts) != 2 or parts[0].lower() != "bearer" or not parts[1].strip():
        raise UnauthorizedError(message="Malformed Authorization header.", code="invalid_auth_header")
    return parts[1].strip()


async def get_verified_identity(
    authorization: str | None = Header(default=None),
    verifier: TokenVerifier = Depends(get_token_verifier),
) -> AuthenticatedIdentity:
    token = extract_bearer_token(authorization)
    return await verifier.verify_id_token(token)


async def get_current_user(
    identity: AuthenticatedIdentity = Depends(get_verified_identity),
    db: AsyncSession = Depends(get_db_session),
    settings: Settings = Depends(get_settings),
) -> User:
    repo = UserRepository(db)
    is_admin = identity.firebase_uid in settings.admin_uid_set
    user = await repo.get_or_create_from_identity(identity, is_admin=is_admin)
    await db.commit()
    return user

