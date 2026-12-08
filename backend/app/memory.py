from __future__ import annotations

import hashlib
import re
import sqlite3
import threading
from pathlib import Path

from .models import MemoryRecord, MemorySearchResult


def _tokens(text: str) -> set[str]:
    lowered = text.lower()
    latin = re.findall(r"[a-z0-9_]+", lowered)
    chinese = [lowered[i : i + 2] for i in range(len(lowered) - 1) if "\u4e00" <= lowered[i] <= "\u9fff"]
    return set(latin + chinese)


class MemoryStore:
    """SQLite is authoritative; Qdrant/FastEmbed is an optional semantic accelerator."""

    def __init__(self, data_dir: Path, backend: str = "auto") -> None:
        self.db_path = data_dir / "memories.sqlite3"
        self._lock = threading.RLock()
        self._init_db()
        self.vector = None
        self.embedder = None
        self.vector_error = ""
        if backend != "sqlite":
            try:
                from fastembed import TextEmbedding
                from qdrant_client import QdrantClient

                self.vector = QdrantClient(path=str(data_dir / "qdrant"))
                self.embedder = TextEmbedding(model_name="BAAI/bge-small-zh-v1.5")
                self._ensure_collection()
                self._sync_vectors()
            except Exception as exc:
                self.vector_error = str(exc)
                self.vector = None
                self.embedder = None
                if backend == "qdrant":
                    raise

    def _connect(self) -> sqlite3.Connection:
        conn = sqlite3.connect(self.db_path, timeout=15)
        conn.row_factory = sqlite3.Row
        return conn

    def _init_db(self) -> None:
        with self._connect() as conn:
            conn.executescript(
                """
                CREATE TABLE IF NOT EXISTS memories (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    timestamp TEXT NOT NULL DEFAULT '',
                    sender TEXT NOT NULL,
                    content TEXT NOT NULL,
                    source TEXT NOT NULL,
                    session_id TEXT NOT NULL,
                    memory_date TEXT NOT NULL DEFAULT '',
                    fingerprint TEXT NOT NULL UNIQUE
                );
                CREATE TABLE IF NOT EXISTS responses (
                    request_id TEXT PRIMARY KEY,
                    response_json TEXT NOT NULL,
                    created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
                );
                CREATE INDEX IF NOT EXISTS idx_memories_session ON memories(session_id, id DESC);
                """
            )
            columns = {row["name"] for row in conn.execute("PRAGMA table_info(memories)").fetchall()}
            if "memory_date" not in columns:
                conn.execute("ALTER TABLE memories ADD COLUMN memory_date TEXT NOT NULL DEFAULT ''")
            conn.execute(
                "UPDATE memories SET memory_date=substr(timestamp,1,10) "
                "WHERE memory_date='' AND length(timestamp)>=10"
            )
            conn.execute("CREATE INDEX IF NOT EXISTS idx_memories_date ON memories(memory_date, session_id, id DESC)")

    def _ensure_collection(self) -> None:
        from qdrant_client.models import Distance, VectorParams

        name = "companion_memories"
        names = {item.name for item in self.vector.get_collections().collections}
        if name not in names:
            self.vector.create_collection(name, vectors_config=VectorParams(size=512, distance=Distance.COSINE))

    def _sync_vectors(self) -> None:
        """Backfill SQLite rows created while the optional vector backend was unavailable."""
        vector_count = self.vector.count(collection_name="companion_memories", exact=True).count
        with self._connect() as conn:
            rows = conn.execute(
                "SELECT id,timestamp,sender,content,source,session_id,memory_date FROM memories ORDER BY id"
            ).fetchall()
        if vector_count >= len(rows):
            return
        for row in rows:
            record = MemoryRecord(
                timestamp=row["timestamp"],
                sender=row["sender"],
                content=row["content"],
                source=row["source"],
                session_id=row["session_id"],
                memory_date=row["memory_date"],
            )
            self._vector_upsert(int(row["id"]), record)

    @staticmethod
    def _fingerprint(record: MemoryRecord) -> str:
        raw = "\0".join((record.timestamp, record.sender, record.content, record.source, record.session_id))
        return hashlib.sha256(raw.encode("utf-8")).hexdigest()

    def add(self, record: MemoryRecord) -> int | None:
        memory_date = record.memory_date or (record.timestamp[:10] if len(record.timestamp) >= 10 else "")
        with self._lock, self._connect() as conn:
            cursor = conn.execute(
                "INSERT OR IGNORE INTO memories(timestamp,sender,content,source,session_id,memory_date,fingerprint) VALUES(?,?,?,?,?,?,?)",
                (record.timestamp, record.sender, record.content.strip(), record.source, record.session_id, memory_date, self._fingerprint(record)),
            )
            if cursor.rowcount == 0:
                return None
            memory_id = int(cursor.lastrowid)
        self._vector_upsert(memory_id, record)
        return memory_id

    def _vector_upsert(self, memory_id: int, record: MemoryRecord) -> None:
        if not self.vector or not self.embedder:
            return
        try:
            from qdrant_client.models import PointStruct

            vector = list(next(self.embedder.embed([record.content])))
            self.vector.upsert(
                collection_name="companion_memories",
                points=[PointStruct(id=memory_id, vector=vector, payload=record.model_dump())],
            )
        except Exception:
            pass

    def recent(self, session_id: str, limit: int = 20) -> list[dict]:
        with self._connect() as conn:
            rows = conn.execute(
                "SELECT id,timestamp,sender,content,source,memory_date FROM memories WHERE session_id=? ORDER BY id DESC LIMIT ?",
                (session_id, limit),
            ).fetchall()
        return [dict(row) for row in reversed(rows)]

    def by_date(self, memory_date: str, session_id: str = "", limit: int = 20) -> list[MemorySearchResult]:
        """Fetch a calendar day directly, without depending on semantic similarity."""
        with self._connect() as conn:
            if session_id:
                rows = conn.execute(
                    "SELECT id,timestamp,sender,content,source,memory_date FROM memories "
                    "WHERE memory_date=? AND (session_id=? OR session_id='imported') ORDER BY id DESC LIMIT ?",
                    (memory_date, session_id, limit),
                ).fetchall()
            else:
                rows = conn.execute(
                    "SELECT id,timestamp,sender,content,source,memory_date FROM memories "
                    "WHERE memory_date=? ORDER BY id DESC LIMIT ?",
                    (memory_date, limit),
                ).fetchall()
        return [MemorySearchResult(**dict(row), score=1.0) for row in reversed(rows)]

    def search(self, query: str, limit: int = 5) -> list[MemorySearchResult]:
        semantic = self._vector_search(query, limit)
        if semantic:
            return semantic
        query_tokens = _tokens(query)
        with self._connect() as conn:
            rows = conn.execute("SELECT id,timestamp,sender,content,source,memory_date FROM memories ORDER BY id DESC LIMIT 2000").fetchall()
        ranked = []
        for row in rows:
            tokens = _tokens(row["content"])
            score = len(query_tokens & tokens) / max(1, len(query_tokens | tokens))
            if score:
                ranked.append(MemorySearchResult(**dict(row), score=score))
        return sorted(ranked, key=lambda item: item.score, reverse=True)[:limit]

    def _vector_search(self, query: str, limit: int) -> list[MemorySearchResult]:
        if not self.vector or not self.embedder:
            return []
        try:
            vector = list(next(self.embedder.embed([query])))
            hits = self.vector.query_points(
                collection_name="companion_memories", query=vector, limit=limit, with_payload=True
            ).points
            return [MemorySearchResult(id=int(hit.id), score=hit.score, **hit.payload) for hit in hits]
        except Exception:
            return []

    def get_cached_response(self, request_id: str) -> str | None:
        with self._connect() as conn:
            row = conn.execute("SELECT response_json FROM responses WHERE request_id=?", (request_id,)).fetchone()
        return row[0] if row else None

    def cache_response(self, request_id: str, response_json: str) -> None:
        with self._connect() as conn:
            conn.execute("INSERT OR IGNORE INTO responses(request_id,response_json) VALUES(?,?)", (request_id, response_json))
