from pathlib import Path
import sqlite3

from app.memory import MemoryStore
from app.models import MemoryRecord


def test_import_deduplicates_and_searches(tmp_path: Path):
    store = MemoryStore(tmp_path, "sqlite")
    record = MemoryRecord(timestamp="2026-01-01", sender="主人", content="周末一起去公园散步", source="wechat")
    assert store.add(record) is not None
    assert store.add(record) is None
    results = store.search("公园散步")
    assert results
    assert results[0].content == record.content


def test_recent_is_session_scoped_and_chronological(tmp_path: Path):
    store = MemoryStore(tmp_path, "sqlite")
    store.add(MemoryRecord(sender="玩家", content="第一句", source="dialogue", session_id="a"))
    store.add(MemoryRecord(sender="主人", content="第二句", source="dialogue", session_id="a"))
    store.add(MemoryRecord(sender="玩家", content="别的会话", source="dialogue", session_id="b"))
    assert [row["content"] for row in store.recent("a", 10)] == ["第一句", "第二句"]


def test_owner_gift_memory_keeps_calendar_date(tmp_path: Path):
    store = MemoryStore(tmp_path, "sqlite")
    record = MemoryRecord(
        timestamp="2026-09-10",
        sender="主人",
        content="2026-09-10，主人送出了礼物「爪印小纸条」。",
        source="gift",
        session_id="local-player",
    )
    assert store.add(record) is not None
    saved = store.recent("local-player", 1)[0]
    assert saved["timestamp"] == "2026-09-10"
    assert saved["memory_date"] == "2026-09-10"
    assert saved["source"] == "gift"


def test_date_index_returns_only_requested_day_and_session(tmp_path: Path):
    store = MemoryStore(tmp_path, "sqlite")
    store.add(MemoryRecord(timestamp="2026-09-10T21:30:00+08:00", sender="玩家", content="昨天的约定", source="dialogue", session_id="local-player"))
    store.add(MemoryRecord(timestamp="2026-09-09", sender="玩家", content="前天的事情", source="dialogue", session_id="local-player"))
    store.add(MemoryRecord(timestamp="2026-09-10", sender="玩家", content="其他会话", source="dialogue", session_id="other"))
    store.add(MemoryRecord(timestamp="2026-09-10", sender="主人", content="导入的现实聊天", source="wechat", session_id="imported"))
    rows = store.by_date("2026-09-10", "local-player")
    assert [row.content for row in rows] == ["昨天的约定", "导入的现实聊天"]
    assert rows[0].memory_date == "2026-09-10"


def test_existing_database_is_migrated_with_date_index(tmp_path: Path):
    db = tmp_path / "memories.sqlite3"
    with sqlite3.connect(db) as conn:
        conn.execute(
            "CREATE TABLE memories (id INTEGER PRIMARY KEY AUTOINCREMENT, timestamp TEXT NOT NULL DEFAULT '', "
            "sender TEXT NOT NULL, content TEXT NOT NULL, source TEXT NOT NULL, session_id TEXT NOT NULL, "
            "fingerprint TEXT NOT NULL UNIQUE)"
        )
        conn.execute("CREATE TABLE responses (request_id TEXT PRIMARY KEY, response_json TEXT NOT NULL, created_at TEXT)")
        conn.execute(
            "INSERT INTO memories(timestamp,sender,content,source,session_id,fingerprint) VALUES(?,?,?,?,?,?)",
            ("2026-09-10T08:00:00+08:00", "玩家", "旧记录", "dialogue", "local-player", "old-row"),
        )
    store = MemoryStore(tmp_path, "sqlite")
    assert store.by_date("2026-09-10", "local-player")[0].content == "旧记录"
    with sqlite3.connect(db) as conn:
        indexes = {row[1] for row in conn.execute("PRAGMA index_list(memories)")}
    assert "idx_memories_date" in indexes
