"""Add global 20-device cap tables and user admin flag.

Revision ID: 20261129_0002
Revises: 20261128_0001
Create Date: 2026-11-29 14:45:00
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision: str = "20261129_0002"
down_revision: str | None = "20261128_0001"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None

JSONVariant = sa.JSON().with_variant(postgresql.JSONB(), "postgresql")


def upgrade() -> None:
    op.add_column(
        "users",
        sa.Column("is_admin", sa.Boolean(), server_default=sa.false(), nullable=False),
    )

    op.create_table(
        "device_registrations",
        sa.Column("id", sa.Uuid(as_uuid=True), primary_key=True, nullable=False),
        sa.Column("user_id", sa.Uuid(as_uuid=True), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("firebase_uid", sa.String(length=128), nullable=False),
        sa.Column("installation_id_hash", sa.String(length=64), nullable=False),
        sa.Column("display_name", sa.String(length=80), nullable=True),
        sa.Column("platform", sa.String(length=24), nullable=False),
        sa.Column("app_version", sa.String(length=32), nullable=True),
        sa.Column("status", sa.String(length=24), nullable=False),
        sa.Column("slot_number", sa.Integer(), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("last_seen_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("revoked_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("revoked_by_uid", sa.String(length=128), nullable=True),
        sa.Column("revocation_reason", sa.String(length=300), nullable=True),
        sa.Column("metadata", JSONVariant, nullable=True),
    )
    op.create_index("ix_device_registrations_user_id", "device_registrations", ["user_id"], unique=False)
    op.create_index("ix_device_registrations_firebase_uid", "device_registrations", ["firebase_uid"], unique=False)
    op.create_index(
        "ix_device_registrations_installation_id_hash",
        "device_registrations",
        ["installation_id_hash"],
        unique=False,
    )
    op.create_index("ix_device_registrations_status", "device_registrations", ["status"], unique=False)
    op.create_index("ix_dev_reg_user_status", "device_registrations", ["user_id", "status"], unique=False)
    op.create_index("ix_dev_reg_firebase_status", "device_registrations", ["firebase_uid", "status"], unique=False)
    op.create_index(
        "uq_dev_reg_active_user_install",
        "device_registrations",
        ["user_id", "installation_id_hash"],
        unique=True,
        sqlite_where=sa.text("status = 'active'"),
        postgresql_where=sa.text("status = 'active'"),
    )
    op.create_index(
        "uq_dev_reg_active_slot",
        "device_registrations",
        ["slot_number"],
        unique=True,
        sqlite_where=sa.text("status = 'active'"),
        postgresql_where=sa.text("status = 'active'"),
    )

    op.create_table(
        "device_slots",
        sa.Column("slot_number", sa.Integer(), primary_key=True, nullable=False),
        sa.Column(
            "device_id",
            sa.Uuid(as_uuid=True),
            sa.ForeignKey("device_registrations.id", ondelete="SET NULL"),
            unique=True,
            nullable=True,
        ),
        sa.Column("assigned_at", sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint("slot_number >= 1 AND slot_number <= 20", name="ck_device_slots_range"),
    )
    device_slots_table = sa.table(
        "device_slots",
        sa.column("slot_number", sa.Integer()),
        sa.column("device_id", sa.Uuid(as_uuid=True)),
        sa.column("assigned_at", sa.DateTime(timezone=True)),
    )
    op.bulk_insert(
        device_slots_table,
        [{"slot_number": slot, "device_id": None, "assigned_at": None} for slot in range(1, 21)],
    )

    op.create_table(
        "device_audit_logs",
        sa.Column("id", sa.Uuid(as_uuid=True), primary_key=True, nullable=False),
        sa.Column(
            "device_id",
            sa.Uuid(as_uuid=True),
            sa.ForeignKey("device_registrations.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("actor_user_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("actor_firebase_uid", sa.String(length=128), nullable=False),
        sa.Column("target_firebase_uid", sa.String(length=128), nullable=True),
        sa.Column("installation_id_hash", sa.String(length=64), nullable=True),
        sa.Column("action", sa.String(length=48), nullable=False),
        sa.Column("details", JSONVariant, nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_device_audit_logs_created", "device_audit_logs", ["created_at"], unique=False)
    op.create_index("ix_device_audit_logs_actor_uid", "device_audit_logs", ["actor_firebase_uid"], unique=False)


def downgrade() -> None:
    op.drop_table("device_audit_logs")
    op.drop_table("device_slots")
    op.drop_table("device_registrations")
    op.drop_column("users", "is_admin")

