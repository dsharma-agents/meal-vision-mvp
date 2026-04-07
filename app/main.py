from __future__ import annotations

import logging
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
from .models import AnalyzeMealDraftResponse, AnalyzeMealResponse, DashboardResponse, MacroTotals, Profile, ProfileUpdate, SaveMealRequest
from .services.openai_meal_analyzer import MealAnalyzer

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("mealvision.api")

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


def _parse_consumed_at(value: Optional[str]) -> datetime:
    if not value:
        return datetime.now(timezone.utc)

    normalized = value.strip()
    if normalized.endswith("Z"):
        normalized = normalized[:-1] + "+00:00"

    parsed = datetime.fromisoformat(normalized)
    if parsed.tzinfo is None:
        parsed = parsed.replace(tzinfo=timezone.utc)
    return parsed


def _normalize_analysis(analysis):
    if analysis.items:
        totals = MacroTotals(
            calories=sum(item.calories for item in analysis.items),
            protein_g=sum(item.protein_g for item in analysis.items),
            carbs_g=sum(item.carbs_g for item in analysis.items),
            fat_g=sum(item.fat_g for item in analysis.items),
        )
        return analysis.model_copy(update={"totals": totals})
    return analysis.model_copy(
        update={
            "totals": MacroTotals(
                calories=0,
                protein_g=0,
                carbs_g=0,
                fat_g=0,
            )
        }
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


@app.post("/api/meals/analyze", response_model=AnalyzeMealDraftResponse)
async def analyze_meal(
    meal_type: str = Form(...),
    consumed_at: Optional[str] = Form(None),
    image: UploadFile = File(...),
) -> AnalyzeMealDraftResponse:
    settings = get_settings()
    if meal_type not in {"breakfast", "lunch", "dinner", "snack"}:
        raise HTTPException(status_code=400, detail="Invalid meal type")

    suffix = Path(image.filename or "meal.jpg").suffix or ".jpg"
    timestamp = datetime.utcnow().strftime("%Y%m%d%H%M%S%f")
    safe_name = f"{meal_type}_{timestamp}{suffix}"
    destination = Path(settings.upload_dir) / safe_name
    with destination.open("wb") as buffer:
        shutil.copyfileobj(image.file, buffer)

    consumed_dt = _parse_consumed_at(consumed_at)
    try:
        analysis = analyzer.analyze(str(destination), meal_type)
    except Exception as exc:  # pragma: no cover
        logger.exception("meal analyze failed", extra={"meal_type": meal_type, "image_path": str(destination)})
        raise HTTPException(status_code=500, detail=str(exc)) from exc

    analysis = _normalize_analysis(analysis)
    logger.info(
        "meal analyze completed meal_type=%s source=%s is_food_image=%s image_path=%s summary=%s rejection_reason=%s",
        meal_type,
        analysis.source,
        analysis.is_food_image,
        f"/uploads/{safe_name}",
        analysis.summary[:160],
        analysis.rejection_reason,
    )

    if not analysis.is_food_image:
        raise HTTPException(
            status_code=400,
            detail=analysis.rejection_reason or "The uploaded image does not look like a food photo.",
        )

    return AnalyzeMealDraftResponse(
        meal_type=meal_type,
        consumed_at=consumed_dt,
        image_path=f"/uploads/{safe_name}",
        analysis=analysis,
    )


@app.post("/api/meals", response_model=AnalyzeMealResponse)
def save_meal(payload: SaveMealRequest) -> AnalyzeMealResponse:
    if payload.image_path.startswith("/uploads/") is False:
        raise HTTPException(status_code=400, detail="Invalid image path")
    if not payload.analysis.is_food_image:
        raise HTTPException(status_code=400, detail=payload.analysis.rejection_reason or "Image is not a food photo")

    analysis = _normalize_analysis(payload.analysis)
    meal_id = insert_meal(payload.meal_type, payload.consumed_at, payload.image_path, analysis)
    saved_meal = get_meal(meal_id)
    board = get_dashboard(payload.consumed_at.date())
    logger.info(
        "meal saved meal_id=%s meal_type=%s image_path=%s calories=%s source=%s",
        meal_id,
        payload.meal_type,
        payload.image_path,
        saved_meal.analysis.totals.calories,
        saved_meal.analysis.source,
    )
    return AnalyzeMealResponse(meal=saved_meal, dashboard=board)
