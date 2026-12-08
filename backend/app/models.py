from typing import Literal

from pydantic import BaseModel, Field


class ChatRequest(BaseModel):
    request_id: str = Field(min_length=1, max_length=128)
    session_id: str = Field(default="default", min_length=1, max_length=128)
    player_text: str = Field(min_length=1, max_length=2000)
    affinity: int = Field(default=0, ge=0, le=100)
    current_date: str = Field(default="", max_length=10, pattern=r"^$|^\d{4}-\d{2}-\d{2}$")


class ChatResponse(BaseModel):
    request_id: str
    reply: str
    rule_hit: bool = False
    recalled_memory_ids: list[int] = []
    tools_used: list[str] = []


class MemoryRecord(BaseModel):
    timestamp: str = ""
    sender: str = Field(min_length=1, max_length=128)
    content: str = Field(min_length=1, max_length=10000)
    source: Literal["wechat", "dialogue", "gift"] = "wechat"
    session_id: str = "imported"
    memory_date: str = Field(default="", max_length=10)


class MemoryImportRequest(BaseModel):
    records: list[MemoryRecord]


class MemoryImportResponse(BaseModel):
    imported: int
    skipped: int
    failed: int


class MemorySearchResult(BaseModel):
    id: int
    timestamp: str
    sender: str
    content: str
    source: str
    score: float
    memory_date: str = ""
