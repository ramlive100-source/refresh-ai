# REFRESH AI Global 20-Device Limit & Access Control

## Policy Summary

- **Global Cap (`MAX_REGISTERED_DEVICES=20`):** Maximum **20 active registered devices total** across **all** users combined (e.g., 10 users with 2 phones each = 20 slots occupied; the 21st device is rejected with `403 DEVICE_LIMIT_REACHED`).
- **Owner Self-Revocation (Option A):** Any authenticated user can view their own registered devices (`GET /api/v1/devices`) and revoke one of their own active devices (`DELETE /api/v1/devices/{id}`) with confirmation, freeing its slot immediately. A user can never view or revoke another user's device.
- **Admin Governance:** Users whose verified `firebase_uid` matches server-side `ADMIN_FIREBASE_UIDS` can view all platform device slots (`GET /api/v1/admin/devices`), audit history (`GET /api/v1/admin/devices/audit`), and revoke/block any device (`POST /api/v1/admin/devices/{id}/revoke`). Admin credentials are never embedded in the APK.

## Database Schema & Atomic Slot Allocation

Migration [`20261129_0002_device_registrations.py`](file:///C:/Users/arjun/.gemini/antigravity/scratch/refresh_ai/backend/migrations/versions/20261129_0002_device_registrations.py) creates:
- `users.is_admin`: Boolean synced from `ADMIN_FIREBASE_UIDS` during Firebase token verification.
- `device_slots`: Pre-seeded with **exactly 20 rows** (`slot_number CHECK (slot_number BETWEEN 1 AND 20)`, `device_id UNIQUE NULL FK`).
- `device_registrations`: Stores HMAC-SHA256 `installation_id_hash` (`DEVICE_ID_HASH_SECRET`), friendly label (`display_name`), `platform`, `status` (`active` / `revoked` / `blocked`), `slot_number`, `created_at`, `last_seen_at`, `revoked_at`, `revoked_by_uid`, `revocation_reason`, and partial unique indexes `uq_dev_reg_active_user_install` + `uq_dev_reg_active_slot`.
- `device_audit_logs`: Records `enroll_success`, `enroll_reenroll`, `enroll_rejected_limit`, `enroll_rejected_blocked`, `revoke_self`, `revoke_admin`, and `block_admin`.

### Concurrency Guarantee
1. On **PostgreSQL**, enrollment acquires a transaction-scoped advisory lock per `(user_id, install_hash)` and executes `SELECT ... FROM device_slots WHERE device_id IS NULL AND slot_number <= 20 ORDER BY slot_number LIMIT 1 FOR UPDATE SKIP LOCKED`. Two simultaneous requests competing for slot #20 cannot double-allocate; one commits slot #20 and the other receives `DEVICE_LIMIT_REACHED`.
2. Re-enrolling the same already-active installation is idempotent and reuses the existing slot.
3. Protected routes (`/conversations*`, `/memories*`, `/settings*`, `/tools*`, `/usage*`, `/feedback`) enforce `require_active_device`, returning `DEVICE_NOT_REGISTERED` or `DEVICE_REVOKED`.

## Privacy & Known Limitations

- **Minimal Metadata Only:** Android generates a random UUID v4 stored in Android Keystore-backed `flutter_secure_storage`. REFRESH AI **never** collects IMEI, SIM serial, phone numbers, Wi-Fi/Bluetooth MACs, hardware serials, contacts, or location. Raw installation UUIDs are HMAC-hashed on the backend before storage.
- **Reinstall Limitation:** Uninstalling the app or clearing app storage regenerates the client installation UUID. This software installation ID is not hardware DRM and does not prevent determined tampering; server enforcement relies on Firebase Auth, enrollment rate limits (`10/min`), audit logging of repeated enrollments, and admin block/revocation.

