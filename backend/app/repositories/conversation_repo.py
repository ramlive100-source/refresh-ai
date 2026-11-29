import uuid

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.errors import NotFoundError
from app.models.entities import Conversation, Message, utc_now


class ConversationRepository:
    def __init__(self, db: AsyncSession) -> None:
        self.db = db

    async def create(self, *, user_id: uuid.UUID, title: str = "New Conversation") -> Conversation:
        conv = Conversation(user_id=user_id, title=title.strip() or "New Conversation")
        self.db.add(conv)
        await self.db.flush()
        return conv

    async def get_owned(self, *, conversation_id: uuid.UUID, user_id: uuid.UUID) -> Conversation:
        stmt = select(Conversation).where(
            Conversation.id == conversation_id,
            Conversation.user_id == user_id,
        )
        result = await self.db.execute(stmt)
        conv = result.scalar_one_or_none()
        if conv is None:
            raise NotFoundError(message="Conversation not found.", code="conversation_not_found")
        return conv

    async def list_owned(
        self,
        *,
        user_id: uuid.UUID,
        status: str | None = None,
        search: str | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> tuple[list[tuple[Conversation, int, str | None]], int]:
        filters = [Conversation.user_id == user_id]
        if status in ("active", "archived"):
            filters.append(Conversation.status == status)
        if search and search.strip():
            filters.append(Conversation.title.ilike(f"%{search.strip()}%"))

        total_stmt = select(func.count(Conversation.id)).where(*filters)
        total = int((await self.db.execute(total_stmt)).scalar_one())

        stmt = (
            select(Conversation)
            .where(*filters)
            .order_by(Conversation.updated_at.desc(), Conversation.created_at.desc())
            .limit(limit)
            .offset(offset)
        )
        conversations = list((await self.db.execute(stmt)).scalars().all())
        if not conversations:
            return [], total

        conv_ids = [c.id for c in conversations]
        counts_stmt = (
            select(Message.conversation_id, func.count(Message.id))
            .where(Message.conversation_id.in_(conv_ids), Message.user_id == user_id)
            .group_by(Message.conversation_id)
        )
        count_map = {cid: int(cnt) for cid, cnt in (await self.db.execute(counts_stmt)).all()}

        preview_map: dict[uuid.UUID, str | None] = {}
        msg_stmt = (
            select(Message.conversation_id, Message.content)
            .where(Message.conversation_id.in_(conv_ids), Message.user_id == user_id)
            .order_by(Message.created_at.desc())
        )
        for cid, content in (await self.db.execute(msg_stmt)).all():
            if cid not in preview_map:
                preview_map[cid] = (content or "").strip()[:140] or None

        items = [
            (conv, count_map.get(conv.id, 0), preview_map.get(conv.id))
            for conv in conversations
        ]
        return items, total

    async def update(
        self,
        conv: Conversation,
        *,
        title: str | None = None,
        status: str | None = None,
        last_interaction_id: str | None = None,
    ) -> Conversation:
        if title is not None and title.strip():
            conv.title = title.strip()[:200]
        if status is not None:
            conv.status = status
        if last_interaction_id is not None:
            conv.last_interaction_id = last_interaction_id
        conv.updated_at = utc_now()
        await self.db.flush()
        return conv

    async def delete(self, conv: Conversation) -> None:
        await self.db.delete(conv)
        await self.db.flush()

    async def list_messages(self, *, conversation_id: uuid.UUID, user_id: uuid.UUID) -> list[Message]:
        stmt = (
            select(Message)
            .where(Message.conversation_id == conversation_id, Message.user_id == user_id)
            .order_by(Message.created_at.asc(), Message.id.asc())
        )
        return list((await self.db.execute(stmt)).scalars().all())

    async def get_message_by_client_request(
        self,
        *,
        conversation_id: uuid.UUID,
        user_id: uuid.UUID,
        role: str,
        client_request_id: str,
    ) -> Message | None:
        stmt = select(Message).where(
            Message.conversation_id == conversation_id,
            Message.user_id == user_id,
            Message.role == role,
            Message.client_request_id == client_request_id,
        )
        return (await self.db.execute(stmt)).scalar_one_or_none()

    async def get_owned_message(
        self,
        *,
        conversation_id: uuid.UUID,
        message_id: uuid.UUID,
        user_id: uuid.UUID,
    ) -> Message | None:
        stmt = select(Message).where(
            Message.id == message_id,
            Message.conversation_id == conversation_id,
            Message.user_id == user_id,
        )
        return (await self.db.execute(stmt)).scalar_one_or_none()

    async def require_owned_message(
        self,
        *,
        message_id: uuid.UUID,
        user_id: uuid.UUID,
        conversation_id: uuid.UUID | None = None,
    ) -> Message:
        filters = [Message.id == message_id, Message.user_id == user_id]
        if conversation_id is not None:
            filters.append(Message.conversation_id == conversation_id)
        msg = (await self.db.execute(select(Message).where(*filters))).scalar_one_or_none()
        if msg is None:
            raise NotFoundError(message="Message not found.", code="message_not_found")
        return msg

    async def create_message(
        self,
        *,
        conversation_id: uuid.UUID,
        user_id: uuid.UUID,
        role: str,
        content: str,
        status: str = "completed",
        model: str | None = None,
        token_usage: dict | None = None,
        client_request_id: str | None = None,
        error_code: str | None = None,
        error_message: str | None = None,
    ) -> Message:
        msg = Message(
            conversation_id=conversation_id,
            user_id=user_id,
            role=role,
            content=content,
            status=status,
            model=model,
            token_usage=token_usage,
            client_request_id=client_request_id,
            error_code=error_code,
            error_message=error_message,
        )
        self.db.add(msg)
        await self.db.flush()
        return msg

    async def search_messages(
        self,
        *,
        user_id: uuid.UUID,
        query: str,
        limit: int = 10,
    ) -> list[tuple[Message, str]]:
        stmt = (
            select(Message, Conversation.title)
            .join(Conversation, Conversation.id == Message.conversation_id)
            .where(
                Message.user_id == user_id,
                Conversation.user_id == user_id,
                Message.content.ilike(f"%{query.strip()}%"),
            )
            .order_by(Message.created_at.desc())
            .limit(limit)
        )
        return list((await self.db.execute(stmt)).all())

