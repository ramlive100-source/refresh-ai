from pydantic import BaseModel, Field

from app.repositories.conversation_repo import ConversationRepository
from app.tools.base import ControlledTool, ToolContext, ToolResult


class ConversationSearchInput(BaseModel):
    query: str = Field(..., min_length=1, max_length=120, description="Keyword to search your own past messages.")
    limit: int = Field(default=5, ge=1, le=20)


class ConversationSearchTool(ControlledTool):
    name = "conversation_search"
    description = "Search the authenticated user's saved conversation messages by keyword."
    input_model = ConversationSearchInput
    permission_policy = "read_only"

    async def execute(self, args: BaseModel, ctx: ToolContext) -> ToolResult:
        assert isinstance(args, ConversationSearchInput)
        repo = ConversationRepository(ctx.db)
        rows = await repo.search_messages(user_id=ctx.user_id, query=args.query, limit=args.limit)
        matches = [
            {
                "conversation_id": str(msg.conversation_id),
                "conversation_title": title,
                "role": msg.role,
                "snippet": msg.content[:240],
                "created_at": msg.created_at.isoformat(),
            }
            for msg, title in rows
        ]
        return ToolResult(ok=True, data={"query": args.query, "count": len(matches), "matches": matches})

