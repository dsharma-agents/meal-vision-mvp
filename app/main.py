from __future__ import annotations

import shutil
from datetime import date, datetime, timezone
from pathlib import Path
from typing import Optional

from fastapi import FastAPI, File, Form, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse
from fastapi.staticfiles import StaticFiles

from .config import get_settings, reload_settings
from .db import get_dashboard, get_meal, get_profile, init_db, insert_meal, update_profile
from .models import AnalyzeMealResponse, DashboardResponse, Profile, ProfileUpdate
from .services.openai_meal_analyzer import MealAnalyzer

app = FastAPI(title="Meal Vision MVP")
analyzer = MealAnalyzer()
initial_settings = get_settings()

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.on_event("startup")
def startup() -> None:
    settings = reload_settings()
    analyzer.reload(settings)
    Path(settings.upload_dir).mkdir(parents=True, exist_ok=True)
    init_db()


app.mount("/static", StaticFiles(directory=Path(__file__).resolve().parent / "static"), name="static")
app.mount("/uploads", StaticFiles(directory=Path(initial_settings.upload_dir)), name="uploads")


@app.get("/", include_in_schema=False)
def index() -> FileResponse:
    return FileResponse(Path(__file__).resolve().parent / "static" / "index.html")


@app.get("/api/health")
def health() -> dict:
    settings = get_settings()
    return {
        "status": "ok",
        "openai_enabled": bool(settings.openai_api_key),
        "model": settings.openai_model,
        "database_path": settings.database_path,
        "upload_dir": settings.upload_dir,
    }


@app.get("/api/profile", response_model=Profile)
def fetch_profile() -> Profile:
    return get_profile()


@app.put("/api/profile", response_model=Profile)
def save_profile(payload: ProfileUpdate) -> Profile:
    return update_profile(payload)


@app.get("/api/dashboard", response_model=DashboardResponse)
def dashboard(day: Optional[str] = None) -> DashboardResponse:
    target_day = date.fromisoformat(day) if day else date.today()
    return get_dashboard(target_day)


@app.post("/api/meals/analyze", response_model=AnalyzeMealResponse)
async def analyze_meal(
    meal_type: str = Form(...),
    consumed_at: Optional[str] = Form(None),
    image: UploadFile = File(...),
) -> AnalyzeMealResponse:
    settings = get_settings()
    if meal_type not in {"breakfast", "lunch", "dinner", "snack"}:
        raise HTTPException(status_code=400, detail="Invalid meal type")

    suffix = Path(image.filename or "meal.jpg").suffix or ".jpg"
    timestamp = datetime.utcnow().strftime("%Y%m%d%H%M%S%f")
    safe_name = f"{meal_type}_{timestamp}{suffix}"
    destination = Path(settings.upload_dir) / safe_name
    with destination.open("wb") as buffer:
        shutil.copyfileobj(image.file, buffer)

    try:
        analysis = analyzer.analyze(str(destination), meal_type)
    except Exception as exc:  # pragma: no cover
        raise HTTPException(status_code=500, detail=str(exc)) from exc

    consumed_dt = datetime.fromisoformat(consumed_at) if consumed_at else datetime.now(timezone.utc)
    if consumed_dt.tzinfo is None:
        consumed_dt = consumed_dt.replace(tzinfo=timezone.utc)
    meal_id = insert_meal(meal_type, consumed_dt, f"/uploads/{safe_name}", analysis)
    saved_meal = get_meal(meal_id)
    board = get_dashboard(consumed_dt.date())
    return AnalyzeMealResponse(meal=saved_meal, dashboard=board)
