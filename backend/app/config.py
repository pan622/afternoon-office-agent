from functools import lru_cache
from pathlib import Path
import ast
import json

from pydantic_settings import BaseSettings, SettingsConfigDict
from pydantic import Field

PROJECT_ROOT = Path(__file__).resolve().parents[2]


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    deepseek_api_key: str = ""
    deepseek_base_url: str = "https://api.deepseek.com"
    deepseek_model: str = "deepseek-chat"
    deepseek_thinking_enabled: bool = False
    hard_rule_reply: str = "我也很爱你呀，小狗狗。"
    character_name: str = "主人"
    character_profile: str = "温柔、真诚、有耐心，了解并珍惜玩家扮演的小狗。回复自然简洁。"
    data_dir: Path = PROJECT_ROOT / "backend" / "data"
    memory_backend: str = "auto"
    legacy_config_path: Path = PROJECT_ROOT / "private" / "legacy_deepseek_config.py"
    personal_content_path: Path = PROJECT_ROOT / "game" / "personal_assets" / "personal_content.json"
    hard_rule_trigger: str = "爱你"
    hard_rules: list[dict[str, str]] = Field(default_factory=list)
    short_memory_turns: int = 10
    retrieval_limit: int = 5


@lru_cache
def get_settings() -> Settings:
    settings = Settings()
    if not settings.deepseek_api_key and settings.legacy_config_path.exists():
        # Read only literal assignments; never execute a legacy configuration module.
        tree = ast.parse(settings.legacy_config_path.read_text(encoding="utf-8"))
        values: dict[str, str] = {}
        for node in tree.body:
            if isinstance(node, ast.Assign) and len(node.targets) == 1 and isinstance(node.targets[0], ast.Name):
                try:
                    value = ast.literal_eval(node.value)
                except (ValueError, TypeError):
                    continue
                if isinstance(value, str):
                    values[node.targets[0].id] = value
        settings.deepseek_api_key = values.get("API_KEY", "")
        settings.deepseek_base_url = values.get("BASE_URL", settings.deepseek_base_url)
        settings.deepseek_model = values.get("MODEL", settings.deepseek_model)
    # DeepSeek retired the historical aliases after July 2026. Keep old personal
    # config files usable without asking the player to edit them by hand.
    if settings.deepseek_model in {"deepseek-chat", "deepseek-flash"}:
        settings.deepseek_model = "deepseek-v4-flash"
    if settings.personal_content_path.exists():
        personal = json.loads(settings.personal_content_path.read_text(encoding="utf-8"))
        owner = personal.get("owner", {})
        settings.character_name = owner.get("display_name", settings.character_name)
        settings.character_profile = owner.get("profile", settings.character_profile)
        rules = owner.get("hard_rules", [])
        if rules:
            settings.hard_rules = [rule for rule in rules if isinstance(rule, dict)]
            settings.hard_rule_trigger = rules[0].get("contains", settings.hard_rule_trigger)
            settings.hard_rule_reply = rules[0].get("reply", settings.hard_rule_reply)
    if not settings.hard_rules:
        settings.hard_rules = [{"contains": settings.hard_rule_trigger, "reply": settings.hard_rule_reply}]
    settings.data_dir.mkdir(parents=True, exist_ok=True)
    return settings
