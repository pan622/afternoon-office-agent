import asyncio

from datetime import date

from app.chat import ChatService, affinity_stage, day_label, day_value, needs_date_tool, obsolete_date_refusal, referenced_date
from app.config import Settings
from app.memory import MemoryStore
from app.models import ChatRequest, MemoryRecord


def test_hard_rule_is_deterministic_and_idempotent(tmp_path):
    settings = Settings(data_dir=tmp_path, memory_backend="sqlite", hard_rule_trigger="爱你", hard_rule_reply="固定回复")
    store = MemoryStore(tmp_path, "sqlite")
    service = ChatService(settings, store)
    request = ChatRequest(request_id="same-id", player_text="我爱你", affinity=20)
    first = asyncio.run(service.reply(request))
    second = asyncio.run(service.reply(request))
    assert first.reply == "固定回复"
    assert first.rule_hit is True
    assert second == first
    assert len(store.recent("default", 20)) == 2


def test_affinity_stages_cover_boundaries():
    assert affinity_stage(0).startswith("初识")
    assert affinity_stage(21).startswith("熟悉")
    assert affinity_stage(41).startswith("友好")
    assert affinity_stage(61).startswith("亲密")
    assert affinity_stage(81).startswith("挚友")


def test_thinking_mode_defaults_to_disabled(tmp_path):
    settings = Settings(data_dir=tmp_path, memory_backend="sqlite")
    assert settings.deepseek_thinking_enabled is False


def test_memory_dates_use_day_precision_and_relative_labels():
    today = date(2026, 9, 10)
    assert day_value("2026-09-10T15:22:01+08:00") == "2026-09-10"
    assert day_label("2026-09-10", today) == "今天"
    assert day_label("2026-09-09T23:59:00+08:00", today) == "昨天"
    assert day_label("2026-09-08", today) == "前天"
    assert referenced_date("前天我们做了什么", today) == date(2026, 9, 8)


def test_current_date_question_uses_deepseek_tool_round_trip(tmp_path):
    settings = Settings(data_dir=tmp_path, memory_backend="sqlite", deepseek_api_key="test-key")
    service = ChatService(settings, MemoryStore(tmp_path, "sqlite"))
    payloads = []

    async def fake_post(payload):
        payloads.append(payload)
        if len(payloads) == 1:
            return {
                "role": "assistant",
                "content": None,
                "tool_calls": [{
                    "id": "call-date-1",
                    "type": "function",
                    "function": {"name": "get_current_date", "arguments": "{}"},
                }],
            }
        tool_message = next(message for message in payload["messages"] if message["role"] == "tool")
        assert '"today": "2026-09-11"' in tool_message["content"]
        return {"role": "assistant", "content": "今天是2026年9月11日。"}

    service._post_deepseek = fake_post
    request = ChatRequest(
        request_id="date-exact",
        session_id="local-player",
        player_text="今天是什么几月几号",
        affinity=20,
        current_date="2026-09-11",
    )
    response = asyncio.run(service.reply(request))
    assert response.reply == "今天是2026年9月11日。"
    assert response.rule_hit is False
    assert response.tools_used == ["get_current_date"]
    assert len(payloads) == 2
    assert payloads[0]["tool_choice"]["function"]["name"] == "get_current_date"
    assert payloads[1]["tool_choice"] == "none"
    assert needs_date_tool("今天几号")


def test_obsolete_date_refusals_are_recognized():
    assert obsolete_date_refusal("我这边看不到具体日期，你点开手机日历最准确。")
    assert not obsolete_date_refusal("今天是2026年9月12日。")


def test_yesterday_query_injects_date_indexed_memories(tmp_path):
    settings = Settings(data_dir=tmp_path, memory_backend="sqlite", deepseek_api_key="test-key")
    store = MemoryStore(tmp_path, "sqlite")
    store.add(MemoryRecord(timestamp="2026-09-10", sender="玩家", content="我答应带你去散步", source="dialogue", session_id="local-player"))
    store.add(MemoryRecord(timestamp="2026-09-09", sender="玩家", content="前天一起整理照片", source="dialogue", session_id="local-player"))
    service = ChatService(settings, store)
    captured = {}

    async def fake_call(request, recent, recalled):
        captured["recalled"] = recalled
        return "昨天你说过要带我去散步。", ["get_current_date"]

    service._call_deepseek = fake_call
    response = asyncio.run(service.reply(ChatRequest(
        request_id="relative-day",
        session_id="local-player",
        player_text="昨天我答应过你什么",
        current_date="2026-09-11",
    )))
    assert "昨天" in response.reply
    assert any(item.memory_date == "2026-09-10" and "散步" in item.content for item in captured["recalled"])
