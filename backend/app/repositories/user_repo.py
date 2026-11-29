import uuid
from typing import TYPE_CHECKING

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.entities import User, utc_now

if TYPE_CHECKING:
    from app.security.firebase_auth import AuthenticatedIdentity


class UserRepository:
    def __init__(self, db: AsyncSession) -> None:
        self.db = db

    async def get_by_id(self, user_id: uuid.UUID) -> User | None:
        result = await self.db.execute(select(User).where(User.id == user_id))
        return result.scalar_one_or_none()

    async def get_by_firebase_uid(self, firebase_uid: str) -> User | None:
        result = await self.db.execute(select(User).where(User.firebase_uid == firebase_uid))
        return result.scalar_one_or_none()

    async def get_or_create_from_identity(
        self,
        identity: "AuthenticatedIdentity",
        *,
        is_admin: bool | None = None,
    ) -> User:
        user = await self.get_by_firebase_uid(identity.firebase_uid)
        if user is None:
            user = User(
                firebase_uid=identity.firebase_uid,
                email=identity.email,
                display_name=identity.display_name,
                photo_url=identity.photo_url,
                is_admin=bool(is_admin),
            )
            self.db.add(user)
            await self.db.flush()
            return user

        changed = False
        if identity.email and user.email != identity.email:
            user.email = identity.email
            changed = True
        if identity.display_name and not user.display_name:
            user.display_name = identity.display_name
            changed = True
        if identity.photo_url and not user.photo_url:
            user.photo_url = identity.photo_url
            changed = True
        if is_admin is not None and user.is_admin != is_admin:
            user.is_admin = is_admin
            changed = True
        if changed:
            user.updated_at = utc_now()
            await self.db.flush()
        return user

    async def update_profile(
        self,
        user: User,
        *,
        display_name: str | None = None,
        photo_url: str | None = None,
        update_display_name: bool = False,
        update_photo_url: bool = False,
    ) -> User:
        if update_display_name:
            user.display_name = display_name.strip() if display_name and display_name.strip() else None
        if update_photo_url:
            user.photo_url = photo_url.strip() if photo_url and photo_url.strip() else None
        user.updated_at = utc_now()
        await self.db.flush()
        return user

    async def delete_user(self, user: User) -> None:
        await self.db.delete(user)
        await self.db.flush()

