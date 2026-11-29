# REFRESH AI API Reference (v1)

Base prefix: `/api/v1` (except health probes at root).
All `/api/v1/*` endpoints require `Authorization: Bearer <firebase_id_token>`.

## Health & Readiness

- `GET /health`: Liveness check returning version, environment, provider status, and integration flags.
- `GET /ready`: Readiness check verifying database connectivity (`SELECT 1`).

## Authentication & Account

- `POST /api/v1/auth/sync`: Upserts or updates authenticated user profile from verified Firebase token (`display_name`, optional `photo_url`).
- `GET /api/v1/auth/me`: Returns current authenticated user record.
- `GET /api/v1/auth/export`: Exports user profile, preferences, conversations, messages, memories, and usage summary as JSON.
- `DELETE /api/v1/auth/me`: Permanently deletes the user and cascades all owned records (`204 No Content`).

## Conversations & Streaming Chat

- `POST /api/v1/conversations`: Create a new conversation (`title` optional).
- `GET /api/v1/conversations`: List owned conversations (`status=active|archived`, `search`, `limit`, `offset`).
- `GET /api/v1/conversations/{id}`: Retrieve owned conversation metadata and chronological messages.
- `PATCH /api/v1/conversations/{id}`: Rename `title` or archive/unarchive `status`.
- `DELETE /api/v1/conversations/{id}`: Delete owned conversation and its messages.
- `POST /api/v1/conversations/{id}/messages`: Send prompt and receive full JSON response (`user_message`, `assistant_message`, `memory_candidates`). Supports `client_request_id` idempotency and `regenerate_message_id`.
- `POST /api/v1/conversations/{id}/stream`: Server-Sent Events (`text/event-stream`) stream emitting:
  - `message_start`: `{ request_id, conversation_id, user_message, assistant_message_id, model }`
  - `token`: `{ delta }`
  - `tool_call` / `tool_result`: tool invocation telemetry
  - `message_done`: `{ assistant_message, memory_candidates }`
  - `error`: `{ code, message, partial_content, status, assistant_message_id }`

## Long-Term Memory

- `GET /api/v1/memories`: List owned memories (`category`, `search`, `approved_only`, `active_only`, `limit`, `offset`).
- `POST /api/v1/memories`: Create memory (`category`, `content`, `source`, `user_approved`). Rejects sensitive credentials (`422 sensitive_memory_blocked`).
- `PATCH /api/v1/memories/{id}`: Edit content/category, approve candidate (`user_approved=true`), or toggle `is_active`.
- `DELETE /api/v1/memories/{id}`: Delete a single memory.
- `DELETE /api/v1/memories`: Clear all memories for the authenticated user (`{ deleted_count }`).

## Settings, Usage, Tools & Feedback

- `GET /api/v1/settings`: Retrieve user profile and persisted preferences (`theme`, `language`, `response_style`, `memory_enabled`, `memory_auto_suggest`, `refresh_integration_consent`).
- `PATCH /api/v1/settings`: Update profile and preferences.
- `GET /api/v1/usage/summary`: Retrieve aggregated requests, input/output tokens, estimated cost, average latency, per-model breakdown, and recent records.
- `GET /api/v1/tools`: List registered tools, schemas, enabled flags, and permission policies.
- `GET /api/v1/tools/executions`: List user's tool execution audit log.
- `POST /api/v1/tools/{name}/execute`: Validate arguments and execute controlled tool (enforces `confirmed=true` for `requires_confirmation` tools).
- `POST /api/v1/feedback`: Submit message/conversation rating (`1..5`) and optional comment.

