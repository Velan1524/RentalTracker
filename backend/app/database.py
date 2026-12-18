from __future__ import annotations

from contextlib import contextmanager
import sqlite3
from typing import Iterator
from .config import settings


def get_connection(db_path: str | None = None) -> sqlite3.Connection:
    conn = sqlite3.connect(
        db_path or settings.database_path,
        timeout=15.0,
        isolation_level=None,
        check_same_thread=False,
    )
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON;")
    conn.execute("PRAGMA journal_mode = WAL;")
    return conn


@contextmanager
def db_transaction(db_path: str | None = None) -> Iterator[sqlite3.Connection]:
    conn = get_connection(db_path)
    try:
        conn.execute("BEGIN IMMEDIATE;")
        yield conn
        conn.execute("COMMIT;")
    except Exception:
        conn.execute("ROLLBACK;")
        raise
    finally:
        conn.close()


def init_db(db_path: str | None = None) -> None:
    conn = get_connection(db_path)
    try:
        conn.executescript(
            """
            CREATE TABLE IF NOT EXISTS users (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                firebase_uid TEXT UNIQUE NULL,
                full_name TEXT NOT NULL DEFAULT '',
                email TEXT NOT NULL UNIQUE,
                password_hash TEXT NOT NULL DEFAULT '',
                auth_provider TEXT NOT NULL DEFAULT 'password',
                profile_image_url TEXT NULL,
                token_version INTEGER NOT NULL DEFAULT 1,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL
            );

            CREATE TABLE IF NOT EXISTS password_reset_tokens (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                token_hash TEXT NOT NULL UNIQUE,
                expires_at INTEGER NOT NULL,
                used_at INTEGER NULL,
                created_at INTEGER NOT NULL
            );

            CREATE INDEX IF NOT EXISTS idx_prt_user_id
                ON password_reset_tokens(user_id);

            CREATE TABLE IF NOT EXISTS refresh_tokens (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                token_hash TEXT NOT NULL UNIQUE,
                expires_at INTEGER NOT NULL,
                revoked_at INTEGER NULL,
                created_at INTEGER NOT NULL
            );

            CREATE INDEX IF NOT EXISTS idx_rt_user_id
                ON refresh_tokens(user_id);
            """
        )

        # Safe additive migrations for existing databases created prior to Firebase integration.
        existing_columns = {
            row["name"] for row in conn.execute("PRAGMA table_info(users);").fetchall()
        }
        migrations = [
            ("firebase_uid", "ALTER TABLE users ADD COLUMN firebase_uid TEXT NULL;"),
            ("full_name", "ALTER TABLE users ADD COLUMN full_name TEXT NOT NULL DEFAULT '';"),
            ("auth_provider", "ALTER TABLE users ADD COLUMN auth_provider TEXT NOT NULL DEFAULT 'password';"),
            ("profile_image_url", "ALTER TABLE users ADD COLUMN profile_image_url TEXT NULL;"),
        ]
        for column_name, statement in migrations:
            if column_name not in existing_columns:
                conn.execute(statement)

        conn.execute(
            "CREATE UNIQUE INDEX IF NOT EXISTS idx_users_firebase_uid ON users(firebase_uid) WHERE firebase_uid IS NOT NULL;"
        )
    finally:
        conn.close()
