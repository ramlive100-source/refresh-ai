import hashlib
import hmac
import re
import uuid
from datetime import UTC, timedelta

from sqlalchemy import func, select, text, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings
from app.core.errors import (
    DeviceLimitReachedError,
    DeviceNotRegisteredError,
    DeviceRevokedError,
    NotFoundError,
    ValidationAppError,
)
from app.models.entities import DeviceAuditLog, DeviceRegistration, DeviceSlot, User, utc_now

_INSTALL_ID_RE = re.compile(r"^[A-Za-z0-9_\-]{16,128}$")
_ALLOWED_PLATFORMS = {"android", "web", "ios", "desktop", "unknown"}


def validate_installation_id(raw_id: str | None) -> str:
    cleaned = (raw_id or "").strip()
    if not _INSTALL_ID_RE.fullmatch(cleaned):
        raise ValidationAppError(
            message="Invalid device installation identifier.",
            code="invalid_installation_id",
        )
    return cleaned


def hash_installation_id(raw_id: str, settings: Settings) -> str:
    secret = settings.effective_device_hash_secret.encode("utf-8")
    return hmac.new(secret, raw_id.encode("utf-8"), hashlib.sha256).hexdigest()


class DeviceRepository:
    def __init__(self, db: AsyncSession, settings: Settings) -> None:
        self.db = db
        self.settings = settings

    @property
    def _is_postgres(self) -> bool:
        bind = self.db.get_bind()
        return bind is not None and bind.dialect.name == "postgresql"

    async def ensure_slots_initialized(self) -> None:
        existing_count = int((await self.db.execute(select(func.count(DeviceSlot.slot_number)))).scalar_one())
        if existing_count >= 20:
            return
        existing_nums = set((await self.db.execute(select(DeviceSlot.slot_number))).scalars().all())
        missing = [DeviceSlot(slot_number=s) for s in range(1, 21) if s not in existing_nums]
        if missing:
            self.db.add_all(missing)
            await self.db.flush()

    async def get_capacity(self) -> tuple[int, int]:
        await self.ensure_slots_initialized()
        max_devices = self.settings.max_registered_devices
        active_count = int(
            (
                await self.db.execute(
                    select(func.count(DeviceSlot.slot_number)).where(
                        DeviceSlot.device_id.is_not(None),
                        DeviceSlot.slot_number <= max_devices,
                    )
                )
            ).scalar_one()
        )
        return active_count, max_devices

    async def _log_audit(
        self,
        *,
        device_id: uuid.UUID | None,
        actor_user_id: uuid.UUID | None,
        actor_firebase_uid: str,
        target_firebase_uid: str | None,
        installation_id_hash: str | None,
        action: str,
        details: dict | None = None,
    ) -> None:
        self.db.add(
            DeviceAuditLog(
                device_id=device_id,
                actor_user_id=actor_user_id,
                actor_firebase_uid=actor_firebase_uid,
                target_firebase_uid=target_firebase_uid,
                installation_id_hash=installation_id_hash,
                action=action,
                details=details,
            )
        )
        await self.db.flush()

    async def enroll_device(
        self,
        *,
        user: User,
        raw_installation_id: str,
        display_name: str | None,
        platform: str,
        app_version: str | None,
    ) -> tuple[DeviceRegistration, int, int, bool]:
        cleaned_id = validate_installation_id(raw_installation_id)
        install_hash = hash_installation_id(cleaned_id, self.settings)
        normalized_platform = platform.strip().lower() if platform else "android"
        if normalized_platform not in _ALLOWED_PLATFORMS:
            normalized_platform = "unknown"
        label = (display_name or "Android Phone").strip()[:80] or "Android Phone"
        ver = app_version.strip()[:32] if app_version and app_version.strip() else None

        await self.ensure_slots_initialized()

        if self._is_postgres:
            lock_key = f"enroll:{user.id}:{install_hash}"
            await self.db.execute(
                text("SELECT pg_advisory_xact_lock(hashtext(:k))"),
                {"k": lock_key},
            )

        existing_stmt = (
            select(DeviceRegistration)
            .where(
                DeviceRegistration.user_id == user.id,
                DeviceRegistration.installation_id_hash == install_hash,
            )
            .order_by(DeviceRegistration.created_at.desc())
        )
        prior_records = list((await self.db.execute(existing_stmt)).scalars().all())
        active_existing = next((d for d in prior_records if d.status == "active"), None)
        if active_existing is not None:
            now = utc_now()
            active_existing.display_name = label
            active_existing.platform = normalized_platform
            if ver:
                active_existing.app_version = ver
            active_existing.last_seen_at = now
            await self.db.flush()
            active_count, max_devices = await self.get_capacity()
            return active_existing, active_count, max_devices, True

        blocked_existing = next((d for d in prior_records if d.status == "blocked"), None)
        if blocked_existing is not None:
            await self._log_audit(
                device_id=blocked_existing.id,
                actor_user_id=user.id,
                actor_firebase_uid=user.firebase_uid,
                target_firebase_uid=user.firebase_uid,
                installation_id_hash=install_hash,
                action="enroll_rejected_blocked",
                details={"slot_number": blocked_existing.slot_number},
            )
            await self.db.commit()
            raise DeviceRevokedError()

        prior_revoked_count = sum(1 for d in prior_records if d.status == "revoked")
        max_devices = self.settings.max_registered_devices

        # Claim an open slot atomically using row lock (Postgres) or conditional update loop (SQLite).
        claimed_slot: int | None = None
        new_device = DeviceRegistration(
            id=uuid.uuid4(),
            user_id=user.id,
            firebase_uid=user.firebase_uid,
            installation_id_hash=install_hash,
            display_name=label,
            platform=normalized_platform,
            app_version=ver,
            status="active",
            slot_number=None,
        )

        if self._is_postgres:
            slot_stmt = (
                select(DeviceSlot)
                .where(DeviceSlot.device_id.is_(None), DeviceSlot.slot_number <= max_devices)
                .order_by(DeviceSlot.slot_number.asc())
                .limit(1)
                .with_for_update(skip_locked=True)
            )
            free_slot = (await self.db.execute(slot_stmt)).scalar_one_or_none()
            if free_slot is not None:
                claimed_slot = free_slot.slot_number
                new_device.slot_number = claimed_slot
                self.db.add(new_device)
                await self.db.flush()
                free_slot.device_id = new_device.id
                free_slot.assigned_at = utc_now()
                await self.db.flush()
        else:
            free_slots = (
                await self.db.execute(
                    select(DeviceSlot.slot_number)
                    .where(DeviceSlot.device_id.is_(None), DeviceSlot.slot_number <= max_devices)
                    .order_by(DeviceSlot.slot_number.asc())
                )
            ).scalars().all()
            if free_slots:
                new_device.status = "pending"
                new_device.slot_number = None
                self.db.add(new_device)
                await self.db.flush()
                for candidate_slot in free_slots:
                    claim_res = await self.db.execute(
                        update(DeviceSlot)
                        .where(DeviceSlot.slot_number == candidate_slot, DeviceSlot.device_id.is_(None))
                        .values(device_id=new_device.id, assigned_at=utc_now())
                    )
                    if claim_res.rowcount == 1:
                        new_device.status = "active"
                        new_device.slot_number = candidate_slot
                        claimed_slot = candidate_slot
                        await self.db.flush()
                        break
                if claimed_slot is None:
                    await self.db.rollback()
                    # Check once more in case remaining slots exist; otherwise reject limit cleanly
                    remaining = (
                        await self.db.execute(
                            select(DeviceSlot.slot_number)
                            .where(DeviceSlot.device_id.is_(None), DeviceSlot.slot_number <= max_devices)
                            .limit(1)
                        )
                    ).scalar_one_or_none()
                    if remaining is not None:
                        return await self.enroll_device(
                            user=user,
                            raw_installation_id=cleaned_id,
                            display_name=label,
                            platform=normalized_platform,
                            app_version=ver,
                        )

        if claimed_slot is None:
            await self._log_audit(
                device_id=None,
                actor_user_id=user.id,
                actor_firebase_uid=user.firebase_uid,
                target_firebase_uid=user.firebase_uid,
                installation_id_hash=install_hash,
                action="enroll_rejected_limit",
                details={"max_devices": max_devices, "prior_revoked": prior_revoked_count},
            )
            await self.db.commit()
            raise DeviceLimitReachedError(max_devices=max_devices)

        try:
            await self._log_audit(
                device_id=new_device.id,
                actor_user_id=user.id,
                actor_firebase_uid=user.firebase_uid,
                target_firebase_uid=user.firebase_uid,
                installation_id_hash=install_hash,
                action="enroll_reenroll" if prior_revoked_count > 0 else "enroll_success",
                details={"slot_number": claimed_slot, "prior_revoked": prior_revoked_count},
            )
            await self.db.commit()
        except IntegrityError:
            await self.db.rollback()
            refetched = (
                await self.db.execute(
                    select(DeviceRegistration).where(
                        DeviceRegistration.user_id == user.id,
                        DeviceRegistration.installation_id_hash == install_hash,
                        DeviceRegistration.status == "active",
                    )
                )
            ).scalar_one_or_none()
            if refetched is not None:
                active_count, _ = await self.get_capacity()
                return refetched, active_count, max_devices, True
            raise

        active_count, _ = await self.get_capacity()
        return new_device, active_count, max_devices, False

    async def verify_active_device(
        self,
        *,
        user: User,
        raw_installation_id: str | None,
        raw_device_id: str | None = None,
    ) -> DeviceRegistration:
        if not raw_installation_id or not raw_installation_id.strip():
            raise DeviceNotRegisteredError()
        cleaned_id = validate_installation_id(raw_installation_id)
        install_hash = hash_installation_id(cleaned_id, self.settings)

        stmt = (
            select(DeviceRegistration)
            .where(
                DeviceRegistration.user_id == user.id,
                DeviceRegistration.installation_id_hash == install_hash,
            )
            .order_by(DeviceRegistration.created_at.desc())
        )
        rows = list((await self.db.execute(stmt)).scalars().all())
        if not rows:
            raise DeviceNotRegisteredError()

        active_dev = next((d for d in rows if d.status == "active"), None)
        if active_dev is None:
            raise DeviceRevokedError()

        if raw_device_id and raw_device_id.strip() and str(active_dev.id) != raw_device_id.strip():
            raise DeviceNotRegisteredError("Registered device header mismatch. Re-enroll this device.")

        now = utc_now()
        min_delta = timedelta(seconds=self.settings.device_last_seen_update_seconds)
        last_seen = active_dev.last_seen_at
        if last_seen is not None and last_seen.tzinfo is None:
            last_seen = last_seen.replace(tzinfo=UTC)
        if last_seen is None or (now - last_seen) >= min_delta:
            active_dev.last_seen_at = now
            await self.db.commit()
        return active_dev

    async def list_user_devices(self, *, user_id: uuid.UUID) -> list[DeviceRegistration]:
        stmt = (
            select(DeviceRegistration)
            .where(DeviceRegistration.user_id == user_id)
            .order_by(DeviceRegistration.created_at.desc())
        )
        return list((await self.db.execute(stmt)).scalars().all())

    async def revoke_own_device(
        self,
        *,
        user: User,
        device_id: uuid.UUID,
        reason: str | None = None,
    ) -> DeviceRegistration:
        stmt = select(DeviceRegistration).where(
            DeviceRegistration.id == device_id,
            DeviceRegistration.user_id == user.id,
        )
        device = (await self.db.execute(stmt)).scalar_one_or_none()
        if device is None:
            raise NotFoundError(message="Device registration not found.", code="device_not_found")
        return await self._perform_revoke(
            device=device,
            actor_user=user,
            block=False,
            action="revoke_self",
            reason=reason or "Revoked by device owner.",
        )

    async def admin_list_devices(self) -> list[tuple[DeviceRegistration, str | None, str | None]]:
        stmt = (
            select(DeviceRegistration, User.email, User.display_name)
            .join(User, User.id == DeviceRegistration.user_id)
            .order_by(DeviceRegistration.status.asc(), DeviceRegistration.last_seen_at.desc())
        )
        return list((await self.db.execute(stmt)).all())

    async def admin_list_audit_logs(self, *, limit: int = 100) -> list[DeviceAuditLog]:
        stmt = select(DeviceAuditLog).order_by(DeviceAuditLog.created_at.desc()).limit(limit)
        return list((await self.db.execute(stmt)).scalars().all())

    async def admin_revoke_device(
        self,
        *,
        admin_user: User,
        device_id: uuid.UUID,
        block: bool = False,
        reason: str | None = None,
    ) -> DeviceRegistration:
        stmt = select(DeviceRegistration).where(DeviceRegistration.id == device_id)
        device = (await self.db.execute(stmt)).scalar_one_or_none()
        if device is None:
            raise NotFoundError(message="Device registration not found.", code="device_not_found")
        return await self._perform_revoke(
            device=device,
            actor_user=admin_user,
            block=block,
            action="block_admin" if block else "revoke_admin",
            reason=reason or ("Blocked by administrator." if block else "Revoked by administrator."),
        )

    async def _perform_revoke(
        self,
        *,
        device: DeviceRegistration,
        actor_user: User,
        block: bool,
        action: str,
        reason: str,
    ) -> DeviceRegistration:
        target_status = "blocked" if block else "revoked"
        if device.status == target_status and device.slot_number is None:
            return device

        now = utc_now()
        old_slot = device.slot_number
        await self.db.execute(
            update(DeviceSlot)
            .where(DeviceSlot.device_id == device.id)
            .values(device_id=None, assigned_at=None)
        )
        device.status = target_status
        device.slot_number = None
        device.revoked_at = now
        device.revoked_by_uid = actor_user.firebase_uid
        device.revocation_reason = reason[:300]
        await self._log_audit(
            device_id=device.id,
            actor_user_id=actor_user.id,
            actor_firebase_uid=actor_user.firebase_uid,
            target_firebase_uid=device.firebase_uid,
            installation_id_hash=device.installation_id_hash,
            action=action,
            details={"freed_slot": old_slot, "reason": device.revocation_reason},
        )
        await self.db.commit()
        await self.db.refresh(device)
        return device
