"""Windows built-in OCR: uploaded images stay local and are deleted after use."""
import json
import os
from pathlib import Path
import subprocess
import tempfile

MAX_UPLOAD = 8 * 1024 * 1024


def recognize_image(data: bytes) -> dict:
    if len(data) > MAX_UPLOAD:
        raise ValueError('截图不能超过 8 MB')
    if data.startswith(b'\x89PNG\r\n\x1a\n'):
        suffix = '.png'
    elif data.startswith(b'\xff\xd8\xff'):
        suffix = '.jpg'
    else:
        raise ValueError('请选择 PNG 或 JPEG 截图')
    if os.name != 'nt':
        raise ValueError('截图识别需要 Windows 本地 OCR')
    script = Path(__file__).resolve().parents[1] / 'scripts' / 'ocr_windows.ps1'
    powershell = str(Path(os.environ.get('SystemRoot', r'C:\Windows')) / 'System32/WindowsPowerShell/v1.0/powershell.exe')
    with tempfile.TemporaryDirectory(prefix='wechat-ocr-') as folder:
        path = Path(folder) / ('image' + suffix)
        path.write_bytes(data)
        try:
            result = subprocess.run([powershell, '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass',
                                     '-File', str(script), '-ImagePath', str(path)],
                                    capture_output=True, timeout=45, creationflags=subprocess.CREATE_NO_WINDOW)
        except subprocess.TimeoutExpired as exc:
            raise ValueError('截图识别超时，请裁剪图片后重试') from exc
        if result.returncode:
            raise ValueError('本地 OCR 无法识别。请检查 Windows OCR 语言包，并将图片裁剪到 2600 像素以内')
        payload = json.loads(result.stdout.decode('utf-8-sig'))
        return {'text': payload['text'], 'language': payload['language'],
                'notice': '请校正文字，并补全每段消息的日期和发送者；预览不会写入记忆。'}
