import uuid
from datetime import datetime
from decimal import Decimal

from pydantic import BaseModel


class UsageModelBreakdown(BaseModel):
    provider: str
    model: str
    requests: int
    input_tokens: int
    output_tokens: int
    estimated_cost_usd: Decimal


class UsageRecordResponse(BaseModel):
    id: uuid.UUID
    conversation_id: uuid.UUID | None
    provider: str
    model: str
    input_tokens: int
    output_tokens: int
    estimated_cost: Decimal
    latency_ms: int | None
    created_at: datetime

    model_config = {"from_attributes": True}


class UsageSummaryResponse(BaseModel):
    total_requests: int
    total_input_tokens: int
    total_output_tokens: int
    total_tokens: int
    estimated_cost_usd: Decimal
    average_latency_ms: float | None
    by_model: list[UsageModelBreakdown]
    recent_records: list[UsageRecordResponse]

