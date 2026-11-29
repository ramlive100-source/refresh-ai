import uuid
from datetime import datetime
from typing import Any

from pydantic import BaseModel, Field


class DeviceEnrollRequest(BaseModel):
    installation_id: str = Field(..., min_length=16, max_length=128)
    display_name: str | None = Field(default="Android Phone", max_length=80)
    platform: str = Field(default="android", max_length=24)
    app_version: str | None = Field(default=None, max_length=32)


class DeviceRevokeRequest(BaseModel):
    reason: str | None = Field(default=None, max_length=300)
    block: bool = False


class DeviceCapacitySummary(BaseModel):
    active_devices: int
    max_devices: int
    available_slots: int


class DeviceSummaryResponse(BaseModel):
    id: uuid.UUID
    display_name: str | None = None
    platform: str
    app_version: str | None = None
    status: str
    slot_number: int | None = None
    created_at: datetime
    last_seen_at: datetime
    revoked_at: datetime | None = None
    revocation_reason: str | None = None
    is_current: bool = False

    model_config = {"from_attributes": True}


class DeviceEnrollResponse(BaseModel):
    device: DeviceSummaryResponse
    capacity: DeviceCapacitySummary
    already_registered: bool = False


class DeviceListResponse(BaseModel):
    items: list[DeviceSummaryResponse]
    capacity: DeviceCapacitySummary


class AdminDeviceSummaryResponse(BaseModel):
    id: uuid.UUID
    firebase_uid: str
    user_email: str | None = None
    user_display_name: str | None = None
    display_name: str | None = None
    platform: str
    app_version: str | None = None
    status: str
    slot_number: int | None = None
    created_at: datetime
    last_seen_at: datetime
    revoked_at: datetime | None = None
    revoked_by_uid: str | None = None
    revocation_reason: str | None = None


class AdminDeviceListResponse(BaseModel):
    items: list[AdminDeviceSummaryResponse]
    capacity: DeviceCapacitySummary


class DeviceAuditLogResponse(BaseModel):
    id: uuid.UUID
    device_id: uuid.UUID | None = None
    actor_firebase_uid: str
    target_firebase_uid: str | None = None
    action: str
    details: dict[str, Any] | None = None
    created_at: datetime

    model_config = {"from_attributes": True}


class AdminAuditListResponse(BaseModel):
    items: list[DeviceAuditLogResponse]

