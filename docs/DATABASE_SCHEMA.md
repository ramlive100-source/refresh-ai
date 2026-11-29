# REFRESH AI Database Schema

Managed exclusively via **Alembic** migrations (`backend/migrations/versions/20261128_0001_initial_schema.py`). PostgreSQL uses native `UUID` and `JSONB` types.

## Tables & Relationships

1. **`users`**:
   - `id` (UUID PK), `firebase_uid` (VARCHAR(128), UNIQUE, indexed), `email` (VARCHAR(320), indexed), `display_name`, `photo_url`, `created_at`, `updated_at`.
2. **`conversations`**:
   - `id` (UUID PK), `user_id` (UUID FK -> `users.id` ON DELETE CASCADE), `title`, `status` (`active` | `archived`), `last_interaction_id`, `created_at`, `updated_at`.
   - Index: `ix_conversations_user_status_updated (user_id, status, updated_at)`.
3. **`messages`**:
   - `id` (UUID PK), `conversation_id` (FK -> `conversations.id` ON DELETE CASCADE), `user_id` (FK -> `users.id` ON DELETE CASCADE), `role` (`user` | `assistant` | `system`), `content` (TEXT), `status` (`pending` | `streaming` | `completed` | `cancelled` | `failed`), `model`, `token_usage` (JSONB), `client_request_id`, `error_code`, `error_message`, `created_at`.
   - Unique constraint: `uq_messages_conv_role_client_req (conversation_id, role, client_request_id)` prevents duplicate message rows on retries.
   - Index: `ix_messages_conversation_created (conversation_id, created_at)`.
4. **`memories`**:
   - `id` (UUID PK), `user_id` (FK -> `users.id` ON DELETE CASCADE), `category`, `content` (TEXT), `source` (`user_created` | `assistant_suggested`), `confidence`, `user_approved` (BOOLEAN), `is_active` (BOOLEAN), `created_at`, `updated_at`.
   - Indexes: `ix_memories_user_approved_active (user_id, user_approved, is_active)`, `ix_memories_user_category (user_id, category)`.
5. **`user_preferences`**:
   - `id` (UUID PK), `user_id` (FK -> `users.id` ON DELETE CASCADE), `key`, `value` (JSONB), `updated_at`.
   - Unique constraint: `uq_user_preferences_user_key (user_id, key)`.
6. **`tool_executions`**:
   - `id` (UUID PK), `user_id` (FK -> `users.id` ON DELETE CASCADE), `conversation_id` (nullable FK -> `conversations.id` ON DELETE SET NULL), `tool_name`, `input_summary`, `result_summary`, `status`, `created_at`, `completed_at`.
7. **`usage_records`**:
   - `id` (UUID PK), `user_id` (FK -> `users.id` ON DELETE CASCADE), `conversation_id` (nullable FK -> `conversations.id` ON DELETE SET NULL), `provider`, `model`, `input_tokens`, `output_tokens`, `estimated_cost` (NUMERIC(12, 6)), `latency_ms`, `created_at`.
8. **`feedback`**:
   - `id` (UUID PK), `user_id` (FK -> `users.id` ON DELETE CASCADE), `conversation_id` (nullable FK -> `conversations.id` ON DELETE SET NULL), `message_id` (nullable FK -> `messages.id` ON DELETE SET NULL), `rating`, `comment`, `created_at`.

