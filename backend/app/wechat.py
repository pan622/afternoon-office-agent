"""Local, deterministic parsing of exported chat records. No model calls."""
from __future__ import annotations

import csv
import io
import json
import re
from dataclasses import dataclass, field
from datetime import datetime

from .models import MemoryRecord

DATE = r"\d{4}[-/.年]\d{1,2}[-/.月]\d{1,2}日?"
STAMP = rf"{DATE}[ T]\d{{1,2}}:\d{{2}}(?::\d{{2}})?"
HEADER = re.compile(rf"^\[?(?P<timestamp>{STAMP})\]?\s+(?P<sender>[^：:\t]{{1,128}}?)(?:[：:\t]\s*(?P<content>.*))?$")
REVERSED = re.compile(rf"^(?P<sender>.+?)\s+(?P<timestamp>{STAMP})$")


@dataclass
class ParsedChat:
    format: str
    records: list[MemoryRecord] = field(default_factory=list)
    issues: list[str] = field(default_factory=list)


def normalize_timestamp(value: str) -> str:
    value = re.sub(r"[/.年月]", "-", value.strip()).replace("日", "").replace("T", " ")
    try:
        return datetime.fromisoformat(value.replace('Z', '+00:00')).isoformat(sep=' ', timespec='seconds')
    except ValueError:
        pass
    for fmt in ("%Y-%m-%d %H:%M:%S", "%Y-%m-%d %H:%M", "%Y-%m-%d"):
        try:
            parsed = datetime.strptime(value, fmt)
            return parsed.strftime("%Y-%m-%d %H:%M:%S")
        except ValueError:
            continue
    raise ValueError("日期无效，需要明确的年月日")


def decode_text(data: bytes) -> str:
    if data.startswith((b'\xff\xfe', b'\xfe\xff')):
        return data.decode('utf-16')
    for encoding in ('utf-8-sig', 'gb18030'):
        try:
            return data.decode(encoding)
        except UnicodeDecodeError:
            continue
    raise ValueError('无法识别文本编码，请保存为 UTF-8')


def parse_chat(text: str, fmt: str = 'auto') -> ParsedChat:
    if len(text) > 2_000_000:
        raise ValueError('文本不能超过 200 万字符')
    text = text.lstrip('\ufeff').replace('\r\n', '\n')
    if fmt == 'auto':
        stripped = text.lstrip()
        if stripped.startswith('[') and re.match(r'\[\s*(?:\{|\])', stripped):
            fmt = 'json'
        elif stripped.startswith('{'):
            try:
                payload = json.loads(stripped)
                fmt = 'json' if isinstance(payload, dict) and 'records' in payload else 'jsonl'
            except json.JSONDecodeError:
                fmt = 'jsonl'
        elif all(key in text.split('\n')[0] for key in ('timestamp', 'sender', 'content')):
            fmt = 'csv'
        else:
            fmt = 'txt'
    result = ParsedChat(fmt)

    def add(row: dict, line: int):
        try:
            if any(not isinstance(row.get(key), str) for key in ('timestamp', 'sender', 'content')):
                raise ValueError('日期、发送者和内容必须为文本')
            stamp = normalize_timestamp(str(row.get('timestamp', '')))
            sender = str(row.get('sender', '')).strip()
            content = str(row.get('content', '')).strip()
            if not sender or not content:
                raise ValueError('发送者和内容不能为空')
            result.records.append(MemoryRecord(timestamp=stamp, memory_date=stamp[:10], sender=sender,
                                               content=content, source='wechat', session_id='imported'))
        except (ValueError, TypeError):
            result.issues.append(f'第 {line} 行/条：日期、发送者或内容无效，未导入')

    if fmt in ('json', 'jsonl', 'csv'):
        if fmt == 'json':
            try:
                rows = json.loads(text)
                if isinstance(rows, dict):
                    rows = rows.get('records')
                if not isinstance(rows, list):
                    raise ValueError('JSON 须为记录数组或含 records 数组的对象')
            except json.JSONDecodeError as exc:
                raise ValueError('JSON 格式不完整') from exc
        elif fmt == 'csv':
            rows = list(csv.DictReader(io.StringIO(text)))
        else:
            rows = []
            for number, line in enumerate(text.splitlines(), 1):
                if not line.strip():
                    continue
                try:
                    row = json.loads(line)
                except json.JSONDecodeError:
                    result.issues.append(f'第 {number} 行：JSON 无效，未导入')
                    continue
                if isinstance(row, dict):
                    add(row, number)
                else:
                    result.issues.append(f'第 {number} 行：需要 JSON 对象，未导入')
            return result
        for number, row in enumerate(rows, 1):
            if isinstance(row, dict):
                add(row, number)
            else:
                result.issues.append(f'第 {number} 条：记录无效，未导入')
        return result
    if fmt != 'txt':
        raise ValueError('不支持的格式')
    pending = None
    start = 0
    for number, line in enumerate(text.splitlines(), 1):
        match = HEADER.match(line.strip()) or REVERSED.match(line.strip())
        if match:
            if pending:
                add(pending, start)
            pending = match.groupdict()
            pending['content'] = pending.get('content') or ''
            start = number
        elif pending and line.strip():
            # A malformed date/header must never silently become message content.
            if re.match(r'^\[?\d{4}[-/.年]', line.strip()):
                add(pending, start)
                pending = None
                result.issues.append(f'第 {number} 行：无法识别日期头，未导入')
            else:
                pending['content'] += ('\n' if pending['content'] else '') + line
        elif line.strip():
            result.issues.append(f'第 {number} 行：缺少明确的时间和发送者，未导入')
    if pending:
        add(pending, start)
    return result
