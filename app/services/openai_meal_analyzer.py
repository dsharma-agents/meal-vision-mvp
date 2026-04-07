from __future__ import annotations

import base64
import json
import logging
from pathlib import Path
from typing import Any, Dict, Optional

from ..config import Settings, get_settings
from ..models import FoodItem, MacroTotals, MealAnalysis

try:
    from openai import OpenAI
except ImportError:  # pragma: no cover
    OpenAI = None


logger = logging.getLogger("mealvision.analyzer")


SYSTEM_PROMPT = """
You analyze meal photos for a nutrition tracking app.
Return strict JSON with the shape:
{
  "is_food_image": true,
  "rejection_reason": null,
  "summary": "short meal summary",
  "items": [
    {
      "name": "food name",
      "estimated_portion": "human readable amount",
      "calories": 100,
      "protein_g": 0,
      "carbs_g": 0,
      "fat_g": 0,
      "confidence": 0.0
    }
  ],
  "assumptions": ["short bullet"],
  "totals": {
    "calories": 100,
    "protein_g": 0,
    "carbs_g": 0,
    "fat_g": 0
  }
}
Rules:
- If the image is not food, meal packaging, or a plated drink/snack intended for nutrition tracking, set "is_food_image" to false, set a short "rejection_reason", and return empty items with zero totals.
- Estimate portion sizes conservatively from the image.
- Focus on likely foods, not all possible foods.
- If the image is unclear, mention the uncertainty in assumptions.
- Use integers for calories and numbers for macros.
- Return JSON only.
""".strip()


def _mime_type_for(path: Path) -> str:
    suffix = path.suffix.lower()
    if suffix == ".png":
        return "image/png"
    if suffix == ".webp":
        return "image/webp"
    return "image/jpeg"


def _demo_analysis(meal_type: str, assumption: Optional[str] = None, source: str = "demo") -> MealAnalysis:
    templates: Dict[str, Dict[str, Any]] = {
        "breakfast": {
            "summary": "Oats bowl with fruit and nuts.",
            "items": [
                {
                    "name": "Rolled oats",
                    "estimated_portion": "1 medium bowl",
                    "calories": 220,
                    "protein_g": 8,
                    "carbs_g": 37,
                    "fat_g": 4,
                    "confidence": 0.78,
                },
                {
                    "name": "Banana slices",
                    "estimated_portion": "1 small banana",
                    "calories": 90,
                    "protein_g": 1,
                    "carbs_g": 23,
                    "fat_g": 0,
                    "confidence": 0.8,
                },
                {
                    "name": "Mixed nuts",
                    "estimated_portion": "1 tablespoon",
                    "calories": 60,
                    "protein_g": 2,
                    "carbs_g": 2,
                    "fat_g": 5,
                    "confidence": 0.67,
                },
            ],
        },
        "lunch": {
            "summary": "Rice plate with dal, vegetables, and paneer.",
            "items": [
                {
                    "name": "Steamed rice",
                    "estimated_portion": "1 cup",
                    "calories": 205,
                    "protein_g": 4,
                    "carbs_g": 45,
                    "fat_g": 0.5,
                    "confidence": 0.82,
                },
                {
                    "name": "Dal",
                    "estimated_portion": "3/4 cup",
                    "calories": 180,
                    "protein_g": 10,
                    "carbs_g": 24,
                    "fat_g": 4,
                    "confidence": 0.74,
                },
                {
                    "name": "Paneer curry",
                    "estimated_portion": "1 serving",
                    "calories": 260,
                    "protein_g": 16,
                    "carbs_g": 8,
                    "fat_g": 18,
                    "confidence": 0.69,
                },
                {
                    "name": "Sauteed vegetables",
                    "estimated_portion": "1/2 cup",
                    "calories": 70,
                    "protein_g": 2,
                    "carbs_g": 9,
                    "fat_g": 3,
                    "confidence": 0.77,
                },
            ],
        },
        "dinner": {
            "summary": "Protein-focused dinner plate with vegetables.",
            "items": [
                {
                    "name": "Grilled chicken or tofu",
                    "estimated_portion": "150 g",
                    "calories": 240,
                    "protein_g": 32,
                    "carbs_g": 4,
                    "fat_g": 10,
                    "confidence": 0.66,
                },
                {
                    "name": "Mixed vegetables",
                    "estimated_portion": "1 cup",
                    "calories": 90,
                    "protein_g": 4,
                    "carbs_g": 12,
                    "fat_g": 3,
                    "confidence": 0.72,
                },
                {
                    "name": "Quinoa",
                    "estimated_portion": "1/2 cup",
                    "calories": 110,
                    "protein_g": 4,
                    "carbs_g": 20,
                    "fat_g": 2,
                    "confidence": 0.61,
                },
            ],
        },
        "snack": {
            "summary": "Snack plate with yogurt and fruit.",
            "items": [
                {
                    "name": "Greek yogurt",
                    "estimated_portion": "1 cup",
                    "calories": 130,
                    "protein_g": 17,
                    "carbs_g": 7,
                    "fat_g": 3,
                    "confidence": 0.82,
                },
                {
                    "name": "Mixed berries",
                    "estimated_portion": "1/2 cup",
                    "calories": 45,
                    "protein_g": 1,
                    "carbs_g": 11,
                    "fat_g": 0,
                    "confidence": 0.79,
                },
            ],
        },
    }
    payload = templates.get(meal_type, templates["lunch"])
    items = [FoodItem(**item) for item in payload["items"]]
    totals = MacroTotals(
        calories=sum(item.calories for item in items),
        protein_g=sum(item.protein_g for item in items),
        carbs_g=sum(item.carbs_g for item in items),
        fat_g=sum(item.fat_g for item in items),
    )
    return MealAnalysis(
        summary=payload["summary"],
        items=items,
        totals=totals,
        assumptions=[assumption] if assumption else [],
        source=source,
        is_food_image=True,
        rejection_reason=None,
    )


class MealAnalyzer:
    def __init__(self, settings: Optional[Settings] = None, client: Any = None) -> None:
        self.settings = settings or get_settings()
        self.client = client
        if self.client is None and self.settings.openai_api_key and OpenAI:
            self.client = OpenAI(api_key=self.settings.openai_api_key)

    def reload(self, settings: Optional[Settings] = None) -> None:
        self.settings = settings or get_settings()
        self.client = OpenAI(api_key=self.settings.openai_api_key) if self.settings.openai_api_key and OpenAI else None

    def _fallback_analysis(self, meal_type: str, reason: str) -> MealAnalysis:
        return _demo_analysis(
            meal_type,
            assumption=f"OpenAI analysis fallback used: {reason}",
            source="fallback",
        )

    def analyze(self, image_path: str, meal_type: str) -> MealAnalysis:
        if not self.client:
            return _demo_analysis(
                meal_type,
                assumption="Demo mode is active because no OpenAI API key is configured.",
                source="demo",
            )

        path = Path(image_path)
        base64_image = base64.b64encode(path.read_bytes()).decode("utf-8")
        mime_type = _mime_type_for(path)

        try:
            response = self.client.responses.create(
                model=self.settings.openai_model,
                input=[
                    {
                        "role": "system",
                        "content": [{"type": "input_text", "text": SYSTEM_PROMPT}],
                    },
                    {
                        "role": "user",
                        "content": [
                            {
                                "type": "input_text",
                                "text": f"Meal type: {meal_type}. Analyze the uploaded meal image.",
                            },
                            {
                                "type": "input_image",
                                "image_url": f"data:{mime_type};base64,{base64_image}",
                            },
                        ],
                    },
                ],
            )
        except Exception as exc:
            logger.warning("openai analyze fallback reason=%s meal_type=%s image_path=%s", str(exc), meal_type, image_path)
            return self._fallback_analysis(meal_type, str(exc))

        raw_text = getattr(response, "output_text", "") or ""
        logger.info("openai raw response meal_type=%s image_path=%s payload=%s", meal_type, image_path, raw_text[:1000])
        try:
            parsed = json.loads(raw_text)
        except json.JSONDecodeError as exc:
            logger.warning("openai analyze invalid json meal_type=%s image_path=%s", meal_type, image_path)
            return self._fallback_analysis(meal_type, f"invalid JSON response: {raw_text[:120]}")

        items = [FoodItem(**item) for item in parsed.get("items", [])]
        totals_payload = parsed.get("totals") or {}
        if not totals_payload:
            totals_payload = {
                "calories": sum(item.calories for item in items),
                "protein_g": sum(item.protein_g for item in items),
                "carbs_g": sum(item.carbs_g for item in items),
                "fat_g": sum(item.fat_g for item in items),
            }

        try:
            return MealAnalysis(
                is_food_image=bool(parsed.get("is_food_image", True)),
                rejection_reason=parsed.get("rejection_reason"),
                summary=parsed.get("summary", "Meal analysis"),
                items=items,
                totals=MacroTotals(**totals_payload),
                assumptions=parsed.get("assumptions", []),
                source="openai",
            )
        except Exception as exc:
            logger.warning("openai analyze invalid payload meal_type=%s image_path=%s reason=%s", meal_type, image_path, str(exc))
            return self._fallback_analysis(meal_type, f"invalid structured payload: {exc}")
