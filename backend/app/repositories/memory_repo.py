import uuid
from datetime import datetime

from sqlalchemy import delete, func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.errors import NotFoundError
from app.models.entities import Feedback, Memory, ToolExecution, UsageRecord, UserPreference, utc_now


class MemoryRepository:
    def __init__(self, db: AsyncSession) -> None:
        self.db = db

    async def create(
        self,
        *,
        user_id: uuid.UUID,
        category: str,
        content: str,
        source: str = "user_created",
        confidence: float = 1.0,
        user_approved: bool = True,
        is_active: bool = True,
    ) -> Memory:
        mem = Memory(
            user_id=user_id,
            category=category,
            content=content.strip(),
            source=source,
            confidence=confidence,
            user_approved=user_approved,
            is_active=is_active,
        )
        self.db.add(mem)
        await self.db.flush()
        return mem

    async def get_owned(self, *, memory_id: uuid.UUID, user_id: uuid.UUID) -> Memory:
        stmt = select(Memory).where(Memory.id == memory_id, Memory.user_id == user_id)
        mem = (await self.db.execute(stmt)).scalar_one_or_none()
        if mem is None:
            raise NotFoundError(message="Memory not found.", code="memory_not_found")
        return mem

    async def list_owned(
        self,
        *,
        user_id: uuid.UUID,
        category: str | None = None,
        search: str | None = None,
        approved_only: bool | None = None,
        active_only: bool | None = None,
        limit: int = 50,
        offset: int = 0,
    ) -> tuple[list[Memory], int]:
        filters = [Memory.user_id == user_id]
        if category:
            filters.append(Memory.category == category)
        if approved_only is not None:
            filters.append(Memory.user_approved == approved_only)
        if active_only is not None:
            filters.append(Memory.is_active == active_only)
        if search and search.strip():
            filters.append(Memory.content.ilike(f"%{search.strip()}%"))

        total = int((await self.db.execute(select(func.count(Memory.id)).where(*filters))).scalar_one())
        stmt = (
            select(Memory)
            .where(*filters)
            .order_by(Memory.updated_at.desc(), Memory.created_at.desc())
            .limit(limit)
            .offset(offset)
        )
        items = list((await self.db.execute(stmt)).scalars().all())
        return items, total

    async def get_approved_context_memories(self, *, user_id: uuid.UUID, limit: int = 20) -> list[Memory]:
        stmt = (
            select(Memory)
            .where(
                Memory.user_id == user_id,
                Memory.user_approved.is_(True),
                Memory.is_active.is_(True),
            )
            .order_by(Memory.updated_at.desc())
            .limit(limit)
        )
        return list((await self.db.execute(stmt)).scalars().all())

    async def update(
        self,
        mem: Memory,
        *,
        category: str | None = None,
        content: str | None = None,
        user_approved: bool | None = None,
        is_active: bool | None = None,
    ) -> Memory:
        if category is not None:
            mem.category = category
        if content is not None and content.strip():
            mem.content = content.strip()
        if user_approved is not None:
            mem.user_approved = user_approved
        if is_active is not None:
            mem.is_active = is_active
        mem.updated_at = utc_now()
        await self.db.flush()
        return mem

    async def delete(self, mem: Memory) -> None:
        await self.db.delete(mem)
        await self.db.flush()

    async def clear_all_for_user(self, *, user_id: uuid.UUID) -> int:
        result = await self.db.execute(delete(Memory).where(Memory.user_id == user_id))
        await self.db.flush()
        return int(result.rowcount or 0)


class PreferenceRepository:
    SETTINGS_KEY = "app_settings"

    def __init__(self, db: AsyncSession) -> None:
        self.db = db

    async def get_settings_dict(self, *, user_id: uuid.UUID) -> dict:
        stmt = select(UserPreference).where(
            UserPreference.user_id == user_id,
            UserPreference.key == self.SETTINGS_KEY,
        )
        pref = (await self.db.execute(stmt)).scalar_one_or_none()
        return dict(pref.value) if pref else {}

    async def upsert_settings_dict(self, *, user_id: uuid.UUID, values: dict) -> dict:
        stmt = select(UserPreference).where(
            UserPreference.user_id == user_id,
            UserPreference.key == self.SETTINGS_KEY,
        )
        pref = (await self.db.execute(stmt)).scalar_one_or_none()
        if pref is None:
            pref = UserPreference(user_id=user_id, key=self.SETTINGS_KEY, value=dict(values))
            self.db.add(pref)
        else:
            merged = dict(pref.value)
            merged.update(values)
            pref.value = merged
            pref.updated_at = utc_now()
        await self.db.flush()
        return dict(pref.value)


class UsageAndAuditRepository:
    def __init__(self, db: AsyncSession) -> None:
        self.db = db

    async def record_usage(
        self,
        *,
        user_id: uuid.UUID,
        conversation_id: uuid.UUID | None,
        provider: str,
        model: str,
        input_tokens: int,
        output_tokens: int,
        estimated_cost,
        latency_ms: int | None,
    ) -> UsageRecord:
        rec = UsageRecord(
            user_id=user_id,
            conversation_id=conversation_id,
            provider=provider,
            model=model,
            input_tokens=input_tokens,
            output_tokens=output_tokens,
            estimated_cost=estimated_cost,
            latency_ms=latency_ms,
        )
        self.db.add(rec)
        await self.db.flush()
        return rec

    async def list_usage_for_user(self, *, user_id: uuid.UUID, limit: int = 20) -> list[UsageRecord]:
        stmt = (
            select(UsageRecord)
            .where(UsageRecord.user_id == user_id)
            .order_by(UsageRecord.created_at.desc())
            .limit(limit)
        )
        return list((await self.db.execute(stmt)).scalars().all())

    async def aggregate_usage_for_user(self, *, user_id: uuid.UUID):
        stmt = (
            select(
                UsageRecord.provider,
                UsageRecord.model,
                func.count(UsageRecord.id),
                func.coalesce(func.sum(UsageRecord.input_tokens), 0),
                func.coalesce(func.sum(UsageRecord.output_tokens), 0),
                func.coalesce(func.sum(UsageRecord.estimated_cost), 0),
                func.avg(UsageRecord.latency_ms),
            )
            .where(UsageRecord.user_id == user_id)
            .group_by(UsageRecord.provider, UsageRecord.model)
        )
        return list((await self.db.execute(stmt)).all())

    async def log_tool_execution(
        self,
        *,
        user_id: uuid.UUID,
        conversation_id: uuid.UUID | None,
        tool_name: str,
        input_summary: str,
        result_summary: str | None,
        status: str,
        completed_at: datetime | None,
    ) -> ToolExecution:
        rec = ToolExecution(
            user_id=user_id,
            conversation_id=conversation_id,
            tool_name=tool_name,
            input_summary=input_summary[:1000],
            result_summary=result_summary[:1000] if result_summary else None,
            status=status,
            completed_at=completed_at,
        )
        self.db.add(rec)
        await self.db.flush()
        return rec

    async def list_tool_executions(self, *, user_id: uuid.UUID, limit: int = 30) -> list[ToolExecution]:
        stmt = (
            select(ToolExecution)
            .where(ToolExecution.user_id == user_id)
            .order_by(ToolExecution.created_at.desc())
            .limit(limit)
        )
        return list((await self.db.execute(stmt)).scalars().all())

    async def create_feedback(
        self,
        *,
        user_id: uuid.UUID,
        conversation_id: uuid.UUID | None,
        message_id: uuid.UUID | None,
        rating: int,
        comment: str | None,
    ) -> Feedback:
        fb = Feedback(
            user_id=user_id,
            conversation_id=conversation_id,
            message_id=message_id,
            rating=rating,
            comment=comment.strip() if comment and comment.strip() else None,
        )
        self.db.add(fb)
        await self.db.flush()
        return fb
