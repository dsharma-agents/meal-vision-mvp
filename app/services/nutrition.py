from __future__ import annotations

from typing import Iterable

from ..models import MacroTotals, StoredMeal


def empty_macros() -> MacroTotals:
    return MacroTotals(calories=0, protein_g=0, carbs_g=0, fat_g=0)


def summarize_day(meals: Iterable[StoredMeal]) -> MacroTotals:
    totals = empty_macros()
    for meal in meals:
        totals.calories += meal.analysis.totals.calories
        totals.protein_g += meal.analysis.totals.protein_g
        totals.carbs_g += meal.analysis.totals.carbs_g
        totals.fat_g += meal.analysis.totals.fat_g
    return totals
