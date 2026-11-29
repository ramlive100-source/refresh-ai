from pydantic import BaseModel, Field

from app.repositories.memory_repo import MemoryRepository
from app.tools.base import ControlledTool, ToolContext, ToolResult


class MemoryRetrievalInput(BaseModel):
    query: str | None = Field(default=None, max_length=120, description="Optional keyword filter.")
    category: str | None = Field(default=None, max_length=64)
    limit: int = Field(default=10, ge=1, le=30)


class MemoryRetrievalTool(ControlledTool):
    name = "memory_retrieval"
    description = "Retrieve user-approved active long-term memories owned by the current user."
    input_model = MemoryRetrievalInput
    permission_policy = "read_only"

    async def execute(self, args: BaseModel, ctx: ToolContext) -> ToolResult:
        assert isinstance(args, MemoryRetrievalInput)
        if not ctx.memory_enabled:
            return ToolResult(
                ok=True,
                data={
                    "memory_enabled": False,
                    "memories": [],
                    "note": "Long-term memory is currently disabled in user settings.",
                },
            )
        repo = MemoryRepository(ctx.db)
        items, _ = await repo.list_owned(
            user_id=ctx.user_id,
            category=args.category,
            search=args.query,
            approved_only=True,
            active_only=True,
            limit=args.limit,
            offset=0,
        )
        return ToolResult(
            ok=True,
            data={
                "memory_enabled": True,
                "count": len(items),
                "memories": [
                    {
                        "id": str(item.id),
                        "category": item.category,
                        "content": item.content,
                        "updated_at": item.updated_at.isoformat(),
                    }
                    for item in items
                ],
            },
        )

