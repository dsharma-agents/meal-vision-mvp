from __future__ import annotations

from typing import List

from ..models import MacroTotals, Profile, Recommendation


def compute_remaining_macros(profile: Profile, totals: MacroTotals) -> MacroTotals:
    return MacroTotals(
        calories=max(profile.calorie_target - totals.calories, 0),
        protein_g=max(profile.protein_target - totals.protein_g, 0),
        carbs_g=max(profile.carb_target - totals.carbs_g, 0),
        fat_g=max(profile.fat_target - totals.fat_g, 0),
    )


def build_recommendations(
    profile: Profile, totals: MacroTotals, remaining: MacroTotals
) -> List[Recommendation]:
    recs: List[Recommendation] = []

    if remaining.protein_g > 30:
        recs.append(
            Recommendation(
                title="Push protein higher tonight",
                reason="Your protein intake is behind target, so dinner should be protein-dense.",
                meal_ideas=[
                    "Grilled paneer or tofu bowl with sauteed vegetables",
                    "Greek yogurt with berries and chia seeds",
                    "Chicken salad with lentils or chickpeas",
                ],
            )
        )

    if remaining.calories < 400:
        recs.append(
            Recommendation(
                title="Keep dinner light",
                reason="You are close to your calorie target for the day.",
                meal_ideas=[
                    "Clear soup with tofu or chicken",
                    "Stir-fried vegetables with a small protein serving",
                    "Egg white omelet with salad",
                ],
            )
        )
    elif remaining.calories > 700:
        recs.append(
            Recommendation(
                title="You can still fit a full meal",
                reason="You still have room for a balanced dinner without overshooting your target.",
                meal_ideas=[
                    "Dal, rice, and cucumber salad",
                    "Salmon or paneer with quinoa and greens",
                    "Turkey or bean wrap with fruit",
                ],
            )
        )

    if profile.goal == "fat_loss":
        recs.append(
            Recommendation(
                title="Tomorrow morning",
                reason="For fat loss, start with a meal that is filling and high in protein.",
                meal_ideas=[
                    "Vegetable omelet with yogurt",
                    "Overnight oats with whey and nuts",
                    "Moong chilla with mint chutney",
                ],
            )
        )
    elif profile.goal == "muscle_gain":
        recs.append(
            Recommendation(
                title="Tomorrow morning",
                reason="For muscle gain, start with more energy and protein.",
                meal_ideas=[
                    "Oats with banana, peanut butter, and milk",
                    "Eggs with toast and fruit",
                    "Protein smoothie with oats and yogurt",
                ],
            )
        )
    else:
        recs.append(
            Recommendation(
                title="Tomorrow morning",
                reason="A balanced breakfast will support steady energy and adherence.",
                meal_ideas=[
                    "Poha with peanuts and curd",
                    "Avocado toast with eggs",
                    "Fruit bowl with yogurt and seeds",
                ],
            )
        )

    return recs[:3]
