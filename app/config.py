from __future__ import annotations

import os
from dataclasses import dataclass
from pathlib import Path
from typing import Optional

from dotenv import dotenv_values


PROJECT_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_ENV_PATH = PROJECT_ROOT / ".env"


@dataclass
class Settings:
    app_host: str
    app_port: int
    database_path: str
    openai_api_key: str
    openai_model: str
    upload_dir: str
    env_path: str


def _resolve_project_path(raw_path: str, fallback: Path) -> str:
    if not raw_path:
        return str(fallback)

    candidate = Path(raw_path).expanduser()
    if not candidate.is_absolute():
        candidate = PROJECT_ROOT / candidate
    return str(candidate.resolve())


def load_settings(env_path: Optional[str] = None) -> Settings:
    selected_env_path = Path(env_path).expanduser() if env_path else DEFAULT_ENV_PATH
    file_values = dotenv_values(selected_env_path) if selected_env_path.exists() else {}

    def _read(key: str, default: str) -> str:
        value = os.getenv(key)
        if value is not None:
            return value
        from_file = file_values.get(key)
        return str(from_file) if from_file is not None else default

    database_path = _resolve_project_path(
        _read("DATABASE_PATH", str(PROJECT_ROOT / "meal_vision.db")),
        PROJECT_ROOT / "meal_vision.db",
    )
    upload_dir = _resolve_project_path(
        _read("UPLOAD_DIR", str(PROJECT_ROOT / "app" / "uploads")),
        PROJECT_ROOT / "app" / "uploads",
    )

    return Settings(
        app_host=_read("APP_HOST", "127.0.0.1"),
        app_port=int(_read("APP_PORT", "8000")),
        database_path=database_path,
        openai_api_key=_read("OPENAI_API_KEY", ""),
        openai_model=_read("OPENAI_MODEL", "gpt-4.1-mini"),
        upload_dir=upload_dir,
        env_path=str(selected_env_path),
    )


settings = load_settings()


def get_settings() -> Settings:
    return settings


def reload_settings(env_path: Optional[str] = None) -> Settings:
    global settings
    settings = load_settings(env_path)
    return settings


def set_settings(new_settings: Settings) -> Settings:
    global settings
    settings = new_settings
    return settings
