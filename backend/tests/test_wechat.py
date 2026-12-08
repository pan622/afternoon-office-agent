import json
from pathlib import Path
from fastapi.testclient import TestClient
import pytest
from app.main import app
from app.memory import MemoryStore
from app.wechat import decode_text, parse_chat


@pytest.mark.parametrize('text', [
    '[2026-12-08 09:01] 主人: 公园散步\n带上水\n2026-12-08 09:02 我：好的',
    '2026/12/8 09:01 主人\n公园散步\n带上水\n我 2026/12/8 09:02\n好的',
    '2026年12月8日 09:01 主人: 公园散步\n带上水\n2026年12月8日 09:02 我: 好的',
])
def test_text_layouts(text):
    parsed = parse_chat(text)
    assert not parsed.issues
    assert [r.content for r in parsed.records] == ['公园散步\n带上水', '好的']
    assert parsed.records[0].memory_date == '2026-12-08'


def test_structured_and_encoding():
    row = {'timestamp': '2026-12-08 09:01', 'sender': '主人', 'content': '公园散步', 'source': 'gift', 'session_id': 'other'}
    for text in (json.dumps([row]), json.dumps({'records': [row]}), json.dumps(row)):
        record = parse_chat(text).records[0]
        assert record.source == 'wechat' and record.session_id == 'imported'
    assert parse_chat('timestamp,sender,content\n2026-12-08 09:01,主人,"你好,朋友"').records[0].content == '你好,朋友'
    for encoding in ('utf-8-sig', 'utf-16', 'gb18030'):
        assert decode_text('主人'.encode(encoding)) == '主人'
    row['timestamp'] = '2026-12-08T09:01:00+08:00'
    assert parse_chat(json.dumps(row)).records[0].memory_date == '2026-12-08'
    row['content'] = None
    assert not parse_chat(json.dumps(row)).records


def test_invalid_partial_and_missing_dates():
    parsed = parse_chat('未识别内容\n2026-02-30 09:01 主人: 无效日期\n2026-12-08 09:02 我: 有效')
    assert len(parsed.records) == 1 and len(parsed.issues) == 2
    assert not parse_chat('昨天 09:00\n主人\n你好').records
    assert len(parse_chat('{bad}\n{"timestamp":"2026-12-08","sender":"我","content":"你好"}').issues) == 1


def test_preview_confirm_deduplicate_and_retrieve(tmp_path: Path):
    store = MemoryStore(tmp_path, 'sqlite')
    import app.main as main
    original = main.get_memory
    main.get_memory = lambda: store
    try:
        client = TestClient(app)
        result = client.post('/v1/wechat/preview', json={'text': '2026-12-08 09:01 主人: 周末去公园散步'}).json()
        assert result['count'] == 1
        assert not store.search('公园散步')
        assert client.post('/v1/memories/import', json={'records': result['records']}).json() == {'imported': 1, 'skipped': 0, 'failed': 0}
        assert client.post('/v1/memories/import', json={'records': result['records']}).json()['skipped'] == 1
        assert store.search('公园散步')[0].source == 'wechat'
        assert store.by_date('2026-12-08', 'local-player')[0].sender == '主人'
        assert client.post('/v1/wechat/preview', json={'text': '[]', 'format': 'invalid'}).status_code == 422
        read = client.post('/v1/wechat/read', files={'file': ('chat.txt', '主人'.encode('gb18030'))})
        assert read.json()['text'] == '主人'
        assert client.post('/v1/wechat/ocr', files={'file': ('fake.png', b'bad')}).status_code == 422
    finally:
        main.get_memory = original


def test_imported_memory_reaches_agent_prompt_and_date_tool(tmp_path):
    import asyncio
    from app.chat import ChatService
    from app.config import Settings
    from app.models import ChatRequest
    store = MemoryStore(tmp_path, 'sqlite')
    for record in parse_chat('2026-12-07 09:01 主人: 周末一起去公园散步').records:
        store.add(record)
    service = ChatService(Settings(data_dir=tmp_path, memory_backend='sqlite', deepseek_api_key='test'), store)
    calls = []

    async def fake_post(payload):
        calls.append(payload)
        assert '[昨天][wechat] 主人: 周末一起去公园散步' in payload['messages'][0]['content']
        if len(calls) == 1:
            return {'content': None, 'tool_calls': [{'id': 'date', 'type': 'function',
                    'function': {'name': 'get_current_date', 'arguments': '{}'}}]}
        assert json.loads(payload['messages'][-1]['content'])['yesterday'] == '2026-12-07'
        return {'content': '昨天我们说过周末一起去公园散步。'}

    service._post_deepseek = fake_post
    response = asyncio.run(service.reply(ChatRequest(request_id='wechat-recall', session_id='local-player',
                           player_text='昨天我们说了什么', current_date='2026-12-08')))
    assert response.recalled_memory_ids and response.tools_used == ['get_current_date']
    assert len(calls) == 2
