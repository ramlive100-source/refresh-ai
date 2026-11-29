import asyncio
import logging
from datetime import UTC

from sqlalchemy import delete

from app.database.session import get_session_factory
from app.models.entities import Conversation

logger = logging.getLogger(__name__)


async def purge_empty_abandoned_conversations(max_age_hours: int = 24) -> int:
    """Optional maintenance task skeleton for removing empty orphaned draft threads."""
    from datetime import datetime, timedelta

    from sqlalchemy import select

    from app.models.entities import Message

    cutoff = datetime.now(UTC) - timedelta(hours=max_age_hours)
    factory = get_session_factory()
    async with factory() as session:
        subq = select(Message.conversation_id).distinct()
        stmt = delete(Conversation).where(
            Conversation.updated_at < cutoff,
            ~Conversation.id.in_(subq),
        )
        res = await session.execute(stmt)
        await session.commit()
        count = int(res.rowcount or 0)
        logger.info("Purged %s empty abandoned conversations", count)
        return count


if __name__ == "__main__":
    asyncio.run(purge_empty_abandoned_conversations())
