# Meal Vision MVP

Meal Vision is a full-stack MVP for meal photo logging. Users upload a meal image from the native iOS app, the backend analyzes it with an OpenAI multimodal model, estimates calories and macros, stores the result, and recommends what to eat later based on the rest of the day's intake.

## What is included

- FastAPI backend
- Native iOS frontend in SwiftUI
- SQLite persistence
- OpenAI-based meal analysis with a demo fallback when no API key is set
- Daily summaries, streaks, calorie tracking, and meal recommendations

## Run locally

1. Create a virtual environment and install dependencies.
2. Copy `.env.example` to `.env`.
3. Set `OPENAI_API_KEY` if you want real image-based meal analysis.
4. Start the server.

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
uvicorn app.main:app --reload
```

The backend will run at `http://127.0.0.1:8000`.

The native iOS frontend is in [ios/README.md](/Users/deepaksharma/meal-vision-mvp/ios/README.md).

## MVP behavior

- If `OPENAI_API_KEY` is configured, uploaded meal images are sent to OpenAI for food recognition and rough portion estimation.
- If the API key is missing, the app returns a realistic demo analysis so the rest of the product can still be used.
- Recommendations use the remaining calories and macros for the day plus the user's goal.

## API endpoints

- `GET /api/health`
- `GET /api/profile`
- `PUT /api/profile`
- `POST /api/meals/analyze`
- `GET /api/dashboard?day=YYYY-MM-DD`

## Notes

- Portion estimation from a single image is inherently approximate. The MVP surfaces estimates rather than claiming medical-grade accuracy.
- The current version stores one default user profile in SQLite to keep onboarding simple.
- The repository still contains the original lightweight static frontend, but the intended product frontend is now the native iOS client.
