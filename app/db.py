from __future__ import annotations

import sqlite3
from datetime import date, datetime, timezone
from pathlib import Path
from typing import List

from .config import get_settings
from .models import (
    DashboardResponse,
    MealAnalysis,
    Profile,
    ProfileUpdate,
    Streaks,
    StoredMeal,
)
from .services.nutrition import empty_macros, summarize_day
from .services.recommendations import build_recommendations, compute_remaining_macros


def _coerce_datetime(value: str) -> datetime:
    parsed = datetime.fromisoformat(value)
    return parsed if parsed.tzinfo else parsed.replace(tzinfo=timezone.utc)


def get_connection() -> sqlite3.Connection:
    settings = get_settings()
    Path(settings.database_path).parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(settings.database_path)
    conn.row_factory = sqlite3.Row
    return conn


def init_db() -> None:
    with get_connection() as conn:
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS profile (
                id INTEGER PRIMARY KEY CHECK (id = 1),
                data TEXT NOT NULL
            )
            """
        )
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS meals (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                meal_type TEXT NOT NULL,
                consumed_at TEXT NOT NULL,
                image_path TEXT NOT NULL,
                analysis TEXT NOT NULL
            )
            """
        )
        existing = conn.execute("SELECT id FROM profile WHERE id = 1").fetchone()
        if not existing:
            conn.execute(
                "INSERT INTO profile (id, data) VALUES (1, ?)",
                (Profile().model_dump_json(),),
            )


def get_profile() -> Profile:
    with get_connection() as conn:
        row = conn.execute("SELECT data FROM profile WHERE id = 1").fetchone()
        return Profile.model_validate_json(row["data"])


def update_profile(payload: ProfileUpdate) -> Profile:
    profile = Profile(**payload.model_dump())
    with get_connection() as conn:
        conn.execute("UPDATE profile SET data = ? WHERE id = 1", (profile.model_dump_json(),))
    return profile


def insert_meal(meal_type: str, consumed_at: datetime, image_path: str, analysis: MealAnalysis) -> int:
    with get_connection() as conn:
        cursor = conn.execute(
            """
            INSERT INTO meals (meal_type, consumed_at, image_path, analysis)
            VALUES (?, ?, ?, ?)
            """,
            (meal_type, consumed_at.isoformat(), image_path, analysis.model_dump_json()),
        )
        return int(cursor.lastrowid)


def list_meals_for_day(day: date) -> List[StoredMeal]:
    start = datetime.combine(day, datetime.min.time()).isoformat()
    end = datetime.combine(day, datetime.max.time()).isoformat()
    with get_connection() as conn:
        rows = conn.execute(
            """
            SELECT id, meal_type, consumed_at, image_path, analysis
            FROM meals
            WHERE consumed_at BETWEEN ? AND ?
            ORDER BY consumed_at DESC
            """,
            (start, end),
        ).fetchall()

    meals: List[StoredMeal] = []
    for row in rows:
        meals.append(
            StoredMeal(
                id=row["id"],
                meal_type=row["meal_type"],
                consumed_at=_coerce_datetime(row["consumed_at"]),
                image_path=row["image_path"],
                analysis=MealAnalysis.model_validate_json(row["analysis"]),
            )
        )
    return meals


def get_meal(meal_id: int) -> StoredMeal:
    with get_connection() as conn:
        row = conn.execute(
            "SELECT id, meal_type, consumed_at, image_path, analysis FROM meals WHERE id = ?",
            (meal_id,),
        ).fetchone()
    if not row:
        raise ValueError(f"Meal {meal_id} not found")
    return StoredMeal(
        id=row["id"],
        meal_type=row["meal_type"],
        consumed_at=_coerce_datetime(row["consumed_at"]),
        image_path=row["image_path"],
        analysis=MealAnalysis.model_validate_json(row["analysis"]),
    )


def calculate_streaks(profile: Profile) -> Streaks:
    with get_connection() as conn:
        rows = conn.execute(
            """
            SELECT DISTINCT substr(consumed_at, 1, 10) AS meal_day
            FROM meals
            ORDER BY meal_day DESC
            """
        ).fetchall()

    if not rows:
        return Streaks(logging_days=0, on_target_days=0)

    days = [date.fromisoformat(row["meal_day"]) for row in rows]
    logging_days = 0
    current = date.today()
    day_set = set(days)

    while current in day_set:
        logging_days += 1
        current = current.fromordinal(current.toordinal() - 1)

    on_target_days = 0
    current = date.today()
    while current in day_set:
        totals = summarize_day(list_meals_for_day(current))
        if abs(totals.calories - profile.calorie_target) <= int(profile.calorie_target * 0.12):
            on_target_days += 1
            current = current.fromordinal(current.toordinal() - 1)
        else:
            break

    return Streaks(logging_days=logging_days, on_target_days=on_target_days)


def get_dashboard(day: date) -> DashboardResponse:
    profile = get_profile()
    meals = list_meals_for_day(day)
    totals = summarize_day(meals) if meals else empty_macros()
    remaining = compute_remaining_macros(profile, totals)
    recommendations = build_recommendations(profile, totals, remaining)
    streaks = calculate_streaks(profile)

    return DashboardResponse(
        date=day.isoformat(),
        profile=profile,
        totals=totals,
        meals=meals,
        streaks=streaks,
        recommendations=recommendations,
        remaining=remaining,
    )
