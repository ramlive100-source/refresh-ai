import uuid

from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_rate_limiter, rate_limited_user, require_admin_user
from app.core.config import Settings, get_settings
from app.database.session import get_db_session
from app.models.entities import DeviceRegistration, User
from app.repositories.device_repo import DeviceRepository, hash_installation_id, validate_installation_id
from app.schemas.devices import (
    AdminAuditListResponse,
    AdminDeviceListResponse,
    AdminDeviceSummaryResponse,
    DeviceAuditLogResponse,
    DeviceCapacitySummary,
    DeviceEnrollRequest,
    DeviceEnrollResponse,
    DeviceListResponse,
    DeviceRevokeRequest,
    DeviceSummaryResponse,
)
from app.security.rate_limit import RateLimiter

router = APIRouter(tags=["devices"])


def _to_device_summary(
    dev: DeviceRegistration,
    *,
    current_install_hash: str | None = None,
) -> DeviceSummaryResponse:
    return DeviceSummaryResponse(
        id=dev.id,
        display_name=dev.display_name,
        platform=dev.platform,
        app_version=dev.app_version,
        status=dev.status,
        slot_number=dev.slot_number,
        created_at=dev.created_at,
        last_seen_at=dev.last_seen_at,
        revoked_at=dev.revoked_at,
        revocation_reason=dev.revocation_reason,
        is_current=bool(current_install_hash and dev.installation_id_hash == current_install_hash),
    )


def _capacity_summary(active_count: int, max_devices: int) -> DeviceCapacitySummary:
    return DeviceCapacitySummary(
        active_devices=active_count,
        max_devices=max_devices,
        available_slots=max(0, max_devices - active_count),
    )


@router.post("/devices/enroll", response_model=DeviceEnrollResponse)
async def enroll_device(
    payload: DeviceEnrollRequest,
    user: User = Depends(rate_limited_user),
    db: AsyncSession = Depends(get_db_session),
    settings: Settings = Depends(get_settings),
    limiter: RateLimiter = Depends(get_rate_limiter),
) -> DeviceEnrollResponse:
    await limiter.check(
        f"enroll:{user.id}",
        limit=settings.enroll_rate_limit_per_minute,
        window_seconds=60,
    )
    repo = DeviceRepository(db, settings)
    dev, active_count, max_devices, already_registered = await repo.enroll_device(
        user=user,
        raw_installation_id=payload.installation_id,
        display_name=payload.display_name,
        platform=payload.platform,
        app_version=payload.app_version,
    )
    return DeviceEnrollResponse(
        device=_to_device_summary(dev, current_install_hash=dev.installation_id_hash),
        capacity=_capacity_summary(active_count, max_devices),
        already_registered=already_registered,
    )


@router.post("/devices/verify", response_model=DeviceSummaryResponse)
async def verify_device(
    payload: DeviceEnrollRequest,
    user: User = Depends(rate_limited_user),
    db: AsyncSession = Depends(get_db_session),
    settings: Settings = Depends(get_settings),
) -> DeviceSummaryResponse:
    repo = DeviceRepository(db, settings)
    dev = await repo.verify_active_device(user=user, raw_installation_id=payload.installation_id)
    return _to_device_summary(dev, current_install_hash=dev.installation_id_hash)


@router.get("/devices", response_model=DeviceListResponse)
async def list_my_devices(
    current_install_id: str | None = None,
    user: User = Depends(rate_limited_user),
    db: AsyncSession = Depends(get_db_session),
    settings: Settings = Depends(get_settings),
) -> DeviceListResponse:
    repo = DeviceRepository(db, settings)
    rows = await repo.list_user_devices(user_id=user.id)
    active_count, max_devices = await repo.get_capacity()
    current_hash: str | None = None
    if current_install_id and current_install_id.strip():
        try:
            current_hash = hash_installation_id(validate_installation_id(current_install_id), settings)
        except Exception:
            current_hash = None
    return DeviceListResponse(
        items=[_to_device_summary(r, current_install_hash=current_hash) for r in rows],
        capacity=_capacity_summary(active_count, max_devices),
    )


@router.delete("/devices/{device_id}", response_model=DeviceSummaryResponse)
async def revoke_my_device(
    device_id: uuid.UUID,
    user: User = Depends(rate_limited_user),
    db: AsyncSession = Depends(get_db_session),
    settings: Settings = Depends(get_settings),
) -> DeviceSummaryResponse:
    repo = DeviceRepository(db, settings)
    dev = await repo.revoke_own_device(user=user, device_id=device_id)
    return _to_device_summary(dev)


@router.get("/admin/devices", response_model=AdminDeviceListResponse)
async def admin_list_devices(
    _admin: User = Depends(require_admin_user),
    db: AsyncSession = Depends(get_db_session),
    settings: Settings = Depends(get_settings),
) -> AdminDeviceListResponse:
    repo = DeviceRepository(db, settings)
    rows = await repo.admin_list_devices()
    active_count, max_devices = await repo.get_capacity()
    return AdminDeviceListResponse(
        items=[
            AdminDeviceSummaryResponse(
                id=dev.id,
                firebase_uid=dev.firebase_uid,
                user_email=email,
                user_display_name=disp_name,
                display_name=dev.display_name,
                platform=dev.platform,
                app_version=dev.app_version,
                status=dev.status,
                slot_number=dev.slot_number,
                created_at=dev.created_at,
                last_seen_at=dev.last_seen_at,
                revoked_at=dev.revoked_at,
                revoked_by_uid=dev.revoked_by_uid,
                revocation_reason=dev.revocation_reason,
            )
            for dev, email, disp_name in rows
        ],
        capacity=_capacity_summary(active_count, max_devices),
    )


@router.get("/admin/devices/audit", response_model=AdminAuditListResponse)
async def admin_device_audit_logs(
    _admin: User = Depends(require_admin_user),
    db: AsyncSession = Depends(get_db_session),
    settings: Settings = Depends(get_settings),
) -> AdminAuditListResponse:
    repo = DeviceRepository(db, settings)
    logs = await repo.admin_list_audit_logs(limit=100)
    return AdminAuditListResponse(items=[DeviceAuditLogResponse.model_validate(item) for item in logs])


@router.post("/admin/devices/{device_id}/revoke", response_model=DeviceSummaryResponse)
async def admin_revoke_device(
    device_id: uuid.UUID,
    payload: DeviceRevokeRequest | None = None,
    admin_user: User = Depends(require_admin_user),
    db: AsyncSession = Depends(get_db_session),
    settings: Settings = Depends(get_settings),
) -> DeviceSummaryResponse:
    repo = DeviceRepository(db, settings)
    req = payload or DeviceRevokeRequest()
    dev = await repo.admin_revoke_device(
        admin_user=admin_user,
        device_id=device_id,
        block=req.block,
        reason=req.reason,
    )
    return _to_device_summary(dev)
