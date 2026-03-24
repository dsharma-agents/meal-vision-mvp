from __future__ import annotations

import os
import tempfile
import unittest
from pathlib import Path

from fastapi.testclient import TestClient

from app import db, main
from app.config import get_settings, reload_settings
from app.models import MealAnalysis
from app.services.openai_meal_analyzer import MealAnalyzer


class _BoomResponses:
    def create(self, **_: object) -> object:
        raise RuntimeError("simulated upstream failure")


class _BoomClient:
    responses = _BoomResponses()


class BackendFlowTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp_dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp_dir.cleanup)

        self.original_env = {key: os.environ.get(key) for key in ["DATABASE_PATH", "UPLOAD_DIR", "OPENAI_API_KEY", "OPENAI_MODEL"]}
        self.addCleanup(self._restore_env)

        self.database_path = str(Path(self.temp_dir.name) / "test.db")
        self.upload_dir = str(Path(self.temp_dir.name) / "uploads")
        os.environ["DATABASE_PATH"] = self.database_path
        os.environ["UPLOAD_DIR"] = self.upload_dir
        os.environ["OPENAI_API_KEY"] = ""
        os.environ["OPENAI_MODEL"] = "gpt-4.1-mini"

        settings = reload_settings()
        Path(settings.upload_dir).mkdir(parents=True, exist_ok=True)
        main.analyzer.reload(settings)
        db.init_db()

    def _restore_env(self) -> None:
        for key, value in self.original_env.items():
            if value is None:
                os.environ.pop(key, None)
            else:
                os.environ[key] = value
        reload_settings()
        main.analyzer.reload(get_settings())

    def test_settings_reload_uses_current_environment(self) -> None:
        settings = get_settings()
        self.assertEqual(Path(settings.database_path).resolve(), Path(self.database_path).resolve())
        self.assertEqual(Path(settings.upload_dir).resolve(), Path(self.upload_dir).resolve())
        self.assertEqual(settings.openai_model, "gpt-4.1-mini")

    def test_profile_and_dashboard_flow(self) -> None:
        profile = db.get_profile()
        self.assertEqual(profile.name, "Guest")

        updated = db.update_profile(
            profile.model_copy(
                update={
                    "name": "Deepak",
                    "calorie_target": 2400,
                    "protein_target": 150,
                }
            )
        )
        self.assertEqual(updated.name, "Deepak")

        dashboard = db.get_dashboard(__import__("datetime").date.today())
        self.assertEqual(dashboard.profile.name, "Deepak")
        self.assertEqual(dashboard.totals.calories, 0)
        self.assertEqual(dashboard.streaks.logging_days, 0)

    def test_meal_analyzer_falls_back_when_openai_fails(self) -> None:
        analyzer = MealAnalyzer(settings=get_settings(), client=_BoomClient())
        image_path = Path(self.upload_dir) / "meal.jpg"
        image_path.write_bytes(b"fake-image")

        analysis = analyzer.analyze(str(image_path), "lunch")
        self.assertIsInstance(analysis, MealAnalysis)
        self.assertEqual(analysis.source, "fallback")
        self.assertGreater(analysis.totals.calories, 0)

    def test_analyze_endpoint_creates_meal_and_updates_dashboard(self) -> None:
        with TestClient(main.app) as client:
            response = client.post(
                "/api/meals/analyze",
                files={"image": ("meal.jpg", b"fake-image-bytes", "image/jpeg")},
                data={"meal_type": "lunch"},
            )

        self.assertEqual(response.status_code, 200, response.text)
        payload = response.json()
        self.assertEqual(payload["meal"]["meal_type"], "lunch")
        self.assertGreater(payload["meal"]["analysis"]["totals"]["calories"], 0)
        self.assertEqual(len(payload["dashboard"]["meals"]), 1)
        self.assertTrue(any(Path(self.upload_dir).iterdir()))

    def test_invalid_meal_type_is_rejected(self) -> None:
        with TestClient(main.app) as client:
            response = client.post(
                "/api/meals/analyze",
                files={"image": ("meal.jpg", b"fake-image-bytes", "image/jpeg")},
                data={"meal_type": "dessert"},
            )
        self.assertEqual(response.status_code, 400)


if __name__ == "__main__":
    unittest.main()
