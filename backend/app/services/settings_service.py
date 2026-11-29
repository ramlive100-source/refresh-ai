import uuid
from datetime import UTC
from decimal import Decimal

from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings
from app.models.entities import User
from app.repositories.conversation_repo import ConversationRepository
from app.repositories.memory_repo import MemoryRepository, PreferenceRepository, UsageAndAuditRepository
from app.schemas.auth import DataExportResponse, UserResponse
from app.schemas.settings import SettingsResponse, SettingsUpdateRequest, UserSettingsPayload
from app.schemas.usage import UsageModelBreakdown, UsageRecordResponse, UsageSummaryResponse


class SettingsService:
    def __init__(self, db: AsyncSession, settings: Settings) -> None:
        self.db = db
        self.settings = settings
        self.pref_repo = PreferenceRepository(db)

    async def get_settings_payload(self, user_id: uuid.UUID) -> UserSettingsPayload:
        raw = await self.pref_repo.get_settings_dict(user_id=user_id)
        return UserSettingsPayload.model_validate(raw)

    async def get_settings(self, user: User) -> SettingsResponse:
        prefs = await self.get_settings_payload(user.id)
        return SettingsResponse(
            user=UserResponse.model_validate(user),
            preferences=prefs,
            refresh_integration_available=bool(
                self.settings.refresh_app_integration_enabled and self.settings.refresh_app_api_base_url
            ),
        )

    async def update_settings(self, user: User, payload: SettingsUpdateRequest) -> SettingsResponse:
        from app.repositories.user_repo import UserRepository

        user_repo = UserRepository(self.db)
        fields_set = payload.model_fields_set
        if "display_name" in fields_set or "photo_url" in fields_set:
            await user_repo.update_profile(
                user,
                display_name=payload.display_name,
                photo_url=payload.photo_url,
                update_display_name="display_name" in fields_set,
                update_photo_url="photo_url" in fields_set,
            )

        current = await self.get_settings_payload(user.id)
        pref_updates: dict = {}
        for key in (
            "theme",
            "language",
            "response_style",
            "memory_enabled",
            "memory_auto_suggest",
            "refresh_integration_consent",
        ):
            if key in fields_set:
                val = getattr(payload, key)
                if val is not None:
                    pref_updates[key] = val

        merged = current.model_copy(update=pref_updates)
        await self.pref_repo.upsert_settings_dict(user_id=user.id, values=merged.model_dump())
        await self.db.commit()
        await self.db.refresh(user)
        return SettingsResponse(
            user=UserResponse.model_validate(user),
            preferences=merged,
            refresh_integration_available=bool(
                self.settings.refresh_app_integration_enabled and self.settings.refresh_app_api_base_url
            ),
        )


class UsageService:
    def __init__(self, db: AsyncSession) -> None:
        self.db = db
        self.repo = UsageAndAuditRepository(db)

    async def get_summary(self, user_id: uuid.UUID) -> UsageSummaryResponse:
        grouped_rows = await self.repo.aggregate_usage_for_user(user_id=user_id)
        records = await self.repo.list_usage_for_user(user_id=user_id, limit=20)

        total_requests = 0
        total_in = 0
        total_out = 0
        total_cost = Decimal(0)
        weighted_latency_sum = 0.0
        latency_count = 0
        by_model: list[UsageModelBreakdown] = []

        for provider, model, req_count, in_sum, out_sum, cost_sum, avg_lat in grouped_rows:
            cnt = int(req_count or 0)
            in_tok = int(in_sum or 0)
            out_tok = int(out_sum or 0)
            cost_val = Decimal(str(cost_sum or 0)).quantize(Decimal("0.000001"))
            total_requests += cnt
            total_in += in_tok
            total_out += out_tok
            total_cost += cost_val
            if avg_lat is not None:
                weighted_latency_sum += float(avg_lat) * cnt
                latency_count += cnt
            by_model.append(
                UsageModelBreakdown(
                    provider=provider,
                    model=model,
                    requests=cnt,
                    input_tokens=in_tok,
                    output_tokens=out_tok,
                    estimated_cost_usd=cost_val,
                )
            )

        avg_latency = (weighted_latency_sum / latency_count) if latency_count else None

        return UsageSummaryResponse(
            total_requests=total_requests,
            total_input_tokens=total_in,
            total_output_tokens=total_out,
            total_tokens=total_in + total_out,
            estimated_cost_usd=total_cost.quantize(Decimal("0.000001")),
            average_latency_ms=round(avg_latency, 1) if avg_latency is not None else None,
            by_model=by_model,
            recent_records=[UsageRecordResponse.model_validate(r) for r in records],
        )


async def export_user_data(db: AsyncSession, user: User, settings: Settings) -> DataExportResponse:
    from datetime import datetime

    conv_repo = ConversationRepository(db)
    mem_repo = MemoryRepository(db)
    pref_repo = PreferenceRepository(db)
    usage_svc = UsageService(db)

    conv_rows, _ = await conv_repo.list_owned(user_id=user.id, limit=500, offset=0)
    exported_convs: list[dict] = []
    for conv, _, _ in conv_rows:
        msgs = await conv_repo.list_messages(conversation_id=conv.id, user_id=user.id)
        exported_convs.append(
            {
                "id": str(conv.id),
                "title": conv.title,
                "status": conv.status,
                "created_at": conv.created_at.isoformat(),
                "updated_at": conv.updated_at.isoformat(),
                "messages": [
                    {
                        "id": str(m.id),
                        "role": m.role,
                        "content": m.content,
                        "status": m.status,
                        "model": m.model,
                        "created_at": m.created_at.isoformat(),
                    }
                    for m in msgs
                ],
            }
        )

    mems, _ = await mem_repo.list_owned(user_id=user.id, limit=500, offset=0)
    prefs = await pref_repo.get_settings_dict(user_id=user.id)
    usage_summary = await usage_svc.get_summary(user.id)

    return DataExportResponse(
        exported_at=datetime.now(UTC),
        user=UserResponse.model_validate(user),
        preferences=prefs,
        conversations=exported_convs,
        memories=[
            {
                "id": str(m.id),
                "category": m.category,
                "content": m.content,
                "source": m.source,
                "confidence": m.confidence,
                "user_approved": m.user_approved,
                "is_active": m.is_active,
                "created_at": m.created_at.isoformat(),
            }
            for m in mems
        ],
        usage_summary=usage_summary.model_dump(mode="json"),
    )
