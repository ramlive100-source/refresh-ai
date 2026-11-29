from app.ai.interface import ChatTurn
from app.models.entities import Message


def build_context_history(
    messages: list[Message],
    *,
    max_messages: int,
    max_chars: int,
    exclude_message_ids: set | None = None,
) -> list[ChatTurn]:
    """Build bounded chronological model turns from canonical DB message history."""
    excluded = exclude_message_ids or set()
    eligible = [
        m
        for m in messages
        if m.id not in excluded
        and m.role in ("user", "assistant")
        and m.status == "completed"
        and bool(m.content and m.content.strip())
    ]

    selected_reversed: list[ChatTurn] = []
    total_chars = 0

    for msg in reversed(eligible):
        if len(selected_reversed) >= max_messages:
            break
        text = msg.content.strip()
        if total_chars + len(text) > max_chars and selected_reversed:
            break
        if len(text) > max_chars:
            text = text[-max_chars:]
        total_chars += len(text)
        selected_reversed.append(
            ChatTurn(
                role="user" if msg.role == "user" else "model",
                content=text,
            )
        )

    selected_reversed.reverse()
    return selected_reversed

