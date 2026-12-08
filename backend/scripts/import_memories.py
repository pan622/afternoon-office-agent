"""Recognize and import local WeChat exports; use --dry-run to preview."""
from __future__ import annotations
import argparse
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from app.wechat import decode_text, parse_chat


def read_records(path: Path, fmt: str = 'auto'):
    parsed = parse_chat(decode_text(path.read_bytes()), fmt)
    for issue in parsed.issues:
        print(issue, file=sys.stderr)
    return parsed.records


def main() -> int:
    parser = argparse.ArgumentParser(description='导入微信聊天记录（截图请从游戏中识别校正）')
    parser.add_argument('path', type=Path)
    parser.add_argument('--format', choices=('auto', 'json', 'jsonl', 'csv', 'txt'), default='auto')
    parser.add_argument('--dry-run', action='store_true')
    args = parser.parse_args()
    try:
        records = read_records(args.path, args.format)
    except (ValueError, OSError) as exc:
        print(str(exc), file=sys.stderr)
        return 2
    if args.dry_run:
        for record in records:
            print(record.model_dump_json())
        print(f'预览：{len(records)} 条，未写入记忆')
        return 0 if records else 1
    from app.config import get_settings
    from app.memory import MemoryStore
    settings = get_settings()
    store = MemoryStore(settings.data_dir, settings.memory_backend)
    imported = sum(store.add(record) is not None for record in records)
    print(f'导入完成：新增 {imported}，重复 {len(records) - imported}')
    return 0 if records else 1


if __name__ == '__main__':
    raise SystemExit(main())
