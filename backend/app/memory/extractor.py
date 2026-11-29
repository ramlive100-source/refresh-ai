import re
from dataclasses import dataclass

from app.memory.sensitivity import detect_sensitive_content


@dataclass(frozen=True)
class MemoryCandidateDraft:
    category: str
    content: str
    confidence: float


_PATTERNS: list[tuple[str, re.Pattern[str], float]] = [
    (
        "communication_preferences",
        re.compile(
            r"\b(?:please\s+)?(?:respond|reply|talk|speak|answer|write)\s+(?:to\s+me\s+)?in\s+(english|hindi|hinglish|spanish|french|german|japanese|simple\s+terms|bullet\s+points)\b",
            re.IGNORECASE,
        ),
        0.78,
    ),
    (
        "communication_preferences",
        re.compile(
            r"\b(?:i\s+prefer|keep\s+(?:answers|responses)|explain\s+things)\s+(concisely|short|brief|briefly|detailed|step[\s-]by[\s-]step|in\s+bullet\s+points|in\s+hinglish|in\s+hindi|in\s+english|concise)\b",
            re.IGNORECASE,
        ),
        0.8,
    ),
    (
        "goals",
        re.compile(r"\bmy\s+(?:main\s+)?goal\s+is\s+(?:to\s+)?([^.!?\n]{6,140})", re.IGNORECASE),
        0.76,
    ),
    (
        "ongoing_projects",
        re.compile(r"\bi(?:'m|\s+am)\s+(?:currently\s+)?(?:building|working\s+on|developing)\s+([^.!?\n]{6,140})", re.IGNORECASE),
        0.72,
    ),
    (
        "personal_preferences",
        re.compile(r"\bi\s+(?:prefer|like|love|dislike|avoid)\s+([^.!?\n]{4,120})", re.IGNORECASE),
        0.68,
    ),
]


def extract_memory_candidates(user_text: str, existing_contents: set[str] | None = None) -> list[MemoryCandidateDraft]:
    """Identify non-sensitive candidate memories for explicit user confirmation."""
    text = user_text.strip()
    if len(text) < 8:
        return []

    is_sensitive, _ = detect_sensitive_content(text)
    if is_sensitive:
        return []

    seen = {item.lower().strip() for item in (existing_contents or set())}
    candidates: list[MemoryCandidateDraft] = []

    for category, pattern, confidence in _PATTERNS:
        match = pattern.search(text)
        if not match:
            continue
        snippet = match.group(0).strip().rstrip(".")
        if len(snippet) < 6 or len(snippet) > 220:
            continue
        sensitive_snippet, _ = detect_sensitive_content(snippet)
        if sensitive_snippet:
            continue
        normalized = snippet.lower()
        if normalized in seen:
            continue
        seen.add(normalized)
        candidates.append(MemoryCandidateDraft(category=category, content=snippet, confidence=confidence))
        if len(candidates) >= 2:
            break

    return candidates

