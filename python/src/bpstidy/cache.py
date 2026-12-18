"""Local disk cache (SQLite TTL) agar hemat request dan patuh ToS BPS."""

from __future__ import annotations

import hashlib
import json
import sqlite3
import time
from contextlib import closing
from pathlib import Path
from typing import Any


class DiskCache:
    """Cache JSON respons API berdasarkan endpoint tanpa API key."""

    def __init__(self, cache_dir: Path, ttl_seconds: int = 86_400) -> None:
        self.cache_dir = cache_dir
        self.ttl_seconds = ttl_seconds
        self.db_path = self.cache_dir / "cache.sqlite3"
        self._ready = False

    def _connect(self) -> sqlite3.Connection:
        """Buat folder & tabel cache saat pertama dipakai (bukan saat client dibuat)."""
        if not self._ready:
            self.cache_dir.mkdir(parents=True, exist_ok=True)
        conn = sqlite3.connect(self.db_path, timeout=30)
        if not self._ready:
            conn.execute(
                """
                CREATE TABLE IF NOT EXISTS responses (
                    cache_key TEXT PRIMARY KEY,
                    created_at REAL NOT NULL,
                    payload TEXT NOT NULL
                )
                """
            )
            conn.commit()
            self._ready = True
        return conn

    @staticmethod
    def _hash_key(key: str) -> str:
        return hashlib.sha256(key.encode("utf-8")).hexdigest()

    def get(self, key: str) -> dict[str, Any] | None:
        if self.ttl_seconds <= 0:
            return None
        hashed = self._hash_key(key)
        now = time.time()
        with closing(self._connect()) as conn, conn:
            row = conn.execute(
                "SELECT created_at, payload FROM responses WHERE cache_key = ?",
                (hashed,),
            ).fetchone()
            if row is None:
                return None
            created_at, payload = row
            if now - created_at > self.ttl_seconds:
                conn.execute("DELETE FROM responses WHERE cache_key = ?", (hashed,))
                return None
            return json.loads(payload)

    def set(self, key: str, payload: dict[str, Any]) -> None:
        if self.ttl_seconds <= 0:
            return
        hashed = self._hash_key(key)
        with closing(self._connect()) as conn, conn:
            conn.execute(
                """
                INSERT OR REPLACE INTO responses (cache_key, created_at, payload)
                VALUES (?, ?, ?)
                """,
                (hashed, time.time(), json.dumps(payload, ensure_ascii=False)),
            )

    def clear(self) -> None:
        with closing(self._connect()) as conn, conn:
            conn.execute("DELETE FROM responses")
