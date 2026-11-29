import re

_SENSITIVE_PATTERNS: list[tuple[str, re.Pattern[str]]] = [
    ("private_key", re.compile(r"-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----", re.IGNORECASE)),
    ("google_api_key", re.compile(r"\bAIza[0-9A-Za-z\-_]{20,}\b")),
    ("secret_token_prefix", re.compile(r"\b(?:sk-[A-Za-z0-9\-_]{16,}|ghp_[A-Za-z0-9]{20,}|xox[baprs]-[A-Za-z0-9\-]{10,})\b")),
    ("jwt_token", re.compile(r"\beyJ[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{10,}\b")),
    (
        "credential_phrase",
        re.compile(
            r"\b(?:my\s+)?(?:password|passcode|pin\s+code|api\s*key|secret\s*key|access\s*token|refresh\s*token|cvv|cvc|otp|seed\s*phrase|recovery\s*phrase)\b\s*(?:is|=|:)\s*\S+",
            re.IGNORECASE,
        ),
    ),
    ("payment_card", re.compile(r"\b(?:\d[ -]*?){13,19}\b")),
    ("ssn_pattern", re.compile(r"\b\d{3}-\d{2}-\d{4}\b")),
    (
        "financial_account",
        re.compile(
            r"\b(?:bank\s*account|routing\s*number|ifsc|iban|swift\s*code|aadhaar|pan\s*number)\b\s*(?:is|=|:)?\s*[A-Z0-9\-]{5,}",
            re.IGNORECASE,
        ),
    ),
]


def detect_sensitive_content(text: str) -> tuple[bool, str | None]:
    """Rejects credentials, financial secrets, and government IDs from memory storage."""
    cleaned = text.strip()
    if not cleaned:
        return False, None
    for label, pattern in _SENSITIVE_PATTERNS:
        if pattern.search(cleaned):
            return True, label
    return False, None

