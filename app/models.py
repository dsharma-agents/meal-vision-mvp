from __future__ import annotations

from datetime import datetime
from typing import List, Literal, Optional

from pydantic import BaseModel, Field


MealType = Literal["breakfast", "lunch", "dinner", "snack"]
GoalType = Literal["fat_loss", "maintenance", "muscle_gain"]


class MacroTotals(BaseModel):
    calories: int = 0
    protein_g: float = 0
    carbs_g: float = 0
    fat_g: float = 0


class FoodItem(BaseModel):
    name: str
    estimated_portion: str
    calories: int
    protein_g: float = 0
    carbs_g: float = 0
    fat_g: float = 0
    confidence: float = Field(default=0.0, ge=0.0, le=1.0)


class MealAnalysis(BaseModel):
    summary: str
    items: List[FoodItem]
    totals: MacroTotals
    assumptions: List[str] = Field(default_factory=list)
    source: str = "demo"
    is_food_image: bool = True
    rejection_reason: Optional[str] = None


class Profile(BaseModel):
    name: str = "Guest"
    age: int = 28
    weight_kg: float = 72
    height_cm: float = 173
    goal: GoalType = "fat_loss"
    calorie_target: int = 2100
    protein_target: int = 130
    carb_target: int = 220
    fat_target: int = 70
    dietary_preference: str = "balanced"


class ProfileUpdate(BaseModel):
    name: str
    age: int
    weight_kg: float
    height_cm: float
    goal: GoalType
    calorie_target: int
    protein_target: int
    carb_target: int
    fat_target: int
    dietary_preference: str


class StoredMeal(BaseModel):
    id: int
    meal_type: MealType
    consumed_at: datetime
    image_path: str
    analysis: MealAnalysis


class Recommendation(BaseModel):
    title: str
    reason: str
    meal_ideas: List[str]


class Streaks(BaseModel):
    logging_days: int
    on_target_days: int


class DashboardResponse(BaseModel):
    date: str
    profile: Profile
    totals: MacroTotals
    meals: List[StoredMeal]
    streaks: Streaks
    recommendations: List[Recommendation]
    remaining: MacroTotals


class AnalyzeMealResponse(BaseModel):
    meal: StoredMeal
    dashboard: DashboardResponse


class AnalyzeMealDraftResponse(BaseModel):
    meal_type: MealType
    consumed_at: datetime
    image_path: str
    analysis: MealAnalysis


class SaveMealRequest(BaseModel):
    meal_type: MealType
    consumed_at: datetime
    image_path: str
    analysis: MealAnalysis
