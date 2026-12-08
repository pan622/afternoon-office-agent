import json
from functools import lru_cache

import httpx
from fastapi import FastAPI, HTTPException, Query, UploadFile, File
from pydantic import BaseModel, Field

from .chat import ChatService
from .config import get_settings
from .memory import MemoryStore
from .models import ChatRequest, ChatResponse, MemoryImportRequest, MemoryImportResponse, MemorySearchResult

app = FastAPI(title="小狗陪伴游戏本地服务", version="0.1.0")
BACKEND_VERSION = "wechat-import-v1"


class WechatPreviewRequest(BaseModel):
    text: str = Field(max_length=2_000_000)
    format: str = 'auto'


@app.post('/v1/wechat/preview')
def preview_wechat(payload: WechatPreviewRequest):
    from .wechat import parse_chat
    try:
        parsed = parse_chat(payload.text, payload.format)
    except ValueError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc
    return {'format': parsed.format, 'records': [r.model_dump() for r in parsed.records],
            'issues': parsed.issues, 'count': len(parsed.records)}


@app.post('/v1/wechat/ocr')
def ocr_wechat(file: UploadFile = File(...)):
    from .ocr import recognize_image, MAX_UPLOAD
    try:
        return recognize_image(file.file.read(MAX_UPLOAD + 1))
    except ValueError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc


@app.post('/v1/wechat/read')
def read_wechat_file(file: UploadFile = File(...)):
    from .ocr import recognize_image, MAX_UPLOAD
    from .wechat import decode_text
    data = file.file.read(MAX_UPLOAD + 1)
    try:
        if len(data) > MAX_UPLOAD:
            raise ValueError('文件不能超过 8 MB')
        if data.startswith((b'\x89PNG', b'\xff\xd8\xff')):
            return recognize_image(data)
        if (file.filename or '').lower().endswith(('.png', '.jpg', '.jpeg')):
            raise ValueError('图片数据无效')
        return {'text': decode_text(data), 'language': '', 'notice': '请预览并确认记录后导入。'}
    except ValueError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc


@lru_cache
def get_memory() -> MemoryStore:
    settings = get_settings()
    return MemoryStore(settings.data_dir, settings.memory_backend)


@app.get("/health")
def health() -> dict:
    settings = get_settings()
    memory = get_memory()
    return {
        "status": "ok",
        "backend_version": BACKEND_VERSION,
        "deepseek_configured": bool(settings.deepseek_api_key),
        "deepseek_thinking_enabled": settings.deepseek_thinking_enabled,
        "memory_backend": "qdrant" if memory.vector else "sqlite-fallback",
    }


@app.post("/v1/chat", response_model=ChatResponse)
async def chat(request: ChatRequest) -> ChatResponse:
    try:
        return await ChatService(get_settings(), get_memory()).reply(request)
    except httpx.HTTPStatusError as exc:  # type: ignore[name-defined]
        raise HTTPException(status_code=502, detail=f"DeepSeek 返回错误：{exc.response.status_code}") from exc
    except (httpx.RequestError, RuntimeError, ValueError, KeyError) as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


@app.get("/v1/memories/search", response_model=list[MemorySearchResult])
def search_memories(q: str = Query(min_length=1, max_length=500), limit: int = Query(5, ge=1, le=20)):
    return get_memory().search(q, limit)


@app.post("/v1/memories/import", response_model=MemoryImportResponse)
def import_memories(payload: MemoryImportRequest) -> MemoryImportResponse:
    imported = skipped = failed = 0
    for record in payload.records:
        try:
            if get_memory().add(record) is None:
                skipped += 1
            else:
                imported += 1
        except Exception:
            failed += 1
    return MemoryImportResponse(imported=imported, skipped=skipped, failed=failed)
