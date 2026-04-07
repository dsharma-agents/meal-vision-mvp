# Meal Vision Architecture

## Overview

Meal Vision is a local-first MVP for photo-based meal logging. It has three main parts:

- A SwiftUI iOS client in `ios/MealVisionIOS`
- A FastAPI backend in `app/`
- A SQLite database in `meal_vision.db`

The primary workflow is:

1. User selects a meal photo in the iOS app
2. iOS uploads the image to the backend for analysis
3. Backend stores the image, calls OpenAI or demo fallback, and returns an editable draft
4. User reviews and edits the draft in the app
5. iOS sends the edited meal to the backend to persist
6. Backend stores the meal in SQLite and returns the refreshed dashboard

## High-Level Components

### iOS App

Location:

- `ios/MealVisionIOS/MealVisionIOSApp.swift`
- `ios/MealVisionIOS/RootTabView.swift`
- `ios/MealVisionIOS/AppViewModel.swift`
- `ios/MealVisionIOS/APIClient.swift`
- `ios/MealVisionIOS/APIModels.swift`

Responsibilities:

- Capture and preview meal photos using `PhotosPicker`
- Hold client-side app state with `AppViewModel`
- Call backend APIs
- Render dashboard, log meal flow, and profile editing
- Support a two-step analyze-then-save meal flow

Key screens:

- `DashboardView.swift`
- `LogMealView.swift`
- `ProfileView.swift`

### FastAPI Backend

Location:

- `app/main.py`
- `app/config.py`
- `app/db.py`
- `app/models.py`
- `app/services/`

Responsibilities:

- Expose HTTP API for profile, dashboard, analysis, and meal save
- Load environment configuration
- Persist profile and meals into SQLite
- Analyze uploaded images using OpenAI or demo fallback
- Build dashboard totals, remaining macros, streaks, and recommendations
- Log analyze/save activity for debugging

### SQLite Storage

Location:

- `meal_vision.db`

Tables:

- `profile`
- `meals`

Storage model:

- `profile.data` is stored as JSON
- `meals.analysis` is stored as JSON
- uploaded images are stored on disk in `app/uploads/`

## Request Flows

### 1. Bootstrap Flow

1. `MealVisionIOSApp` creates `AppViewModel`
2. `AppViewModel.bootstrap()` fetches:
   - `GET /api/profile`
   - `GET /api/dashboard`
3. The UI renders dashboard and profile state

### 2. Meal Draft Flow

Client:

1. User selects meal type, timestamp, and photo in `LogMealView`
2. App calls `APIClient.analyzeMeal(...)`
3. Backend returns a draft response
4. App binds that draft into editable UI fields

Backend:

1. `POST /api/meals/analyze`
2. Backend validates `meal_type`
3. Backend stores uploaded image in `app/uploads/`
4. Backend calls `MealAnalyzer.analyze(...)`
5. Backend normalizes totals
6. Backend rejects non-food images with `400`
7. Backend returns `AnalyzeMealDraftResponse`

### 3. Meal Save Flow

Client:

1. User edits summary/items/macros in `LogMealView`
2. App recomputes totals from edited line items
3. App sends `POST /api/meals`
4. UI updates with returned dashboard

Backend:

1. `POST /api/meals`
2. Backend validates `image_path` and `is_food_image`
3. Backend recomputes totals from items
4. Backend inserts meal row into SQLite
5. Backend rebuilds dashboard for the meal date
6. Backend returns saved meal plus dashboard

### 4. Dashboard Flow

1. `GET /api/dashboard?day=YYYY-MM-DD`
2. `db.get_dashboard(...)` loads meals for that day
3. `nutrition.summarize_day(...)` computes totals
4. `recommendations.compute_remaining_macros(...)` computes remaining macros
5. `recommendations.build_recommendations(...)` builds recommendation cards
6. `db.calculate_streaks(...)` computes streaks
7. Response returns all dashboard sections in one payload

## Backend Modules

### `app/config.py`

Purpose:

- Read env vars and `.env`
- Resolve database and upload paths
- Expose a mutable global settings object

Important fields:

- `OPENAI_API_KEY`
- `OPENAI_MODEL`
- `DATABASE_PATH`
- `UPLOAD_DIR`
- `APP_HOST`
- `APP_PORT`

### `app/main.py`

Purpose:

- Define FastAPI app and routes
- Parse timestamps
- Handle file uploads
- Return API models
- Log analyze/save events

Main endpoints:

- `GET /api/health`
- `GET /api/profile`
- `PUT /api/profile`
- `GET /api/dashboard`
- `POST /api/meals/analyze`
- `POST /api/meals`

### `app/db.py`

Purpose:

- Own all SQLite access
- Initialize schema
- Read and write profile/meals
- Build dashboard responses

Design note:

- The app uses JSON blobs for flexibility instead of many normalized nutrition tables. This keeps the MVP simple but limits query ergonomics.

### `app/models.py`

Purpose:

- Define shared backend API and persistence models with Pydantic

Important model groups:

- `Profile`, `ProfileUpdate`
- `FoodItem`, `MealAnalysis`, `MacroTotals`
- `StoredMeal`
- `AnalyzeMealDraftResponse`
- `SaveMealRequest`
- `DashboardResponse`

### `app/services/openai_meal_analyzer.py`

Purpose:

- Convert an image into a structured meal draft
- Use OpenAI multimodal analysis when available
- Fall back to demo analysis when OpenAI fails or is unavailable
- Reject non-food images
- Log raw model output for debugging

Key behavior:

- Encodes image bytes as base64
- Sends a strict JSON-oriented prompt to the model
- Parses response text as JSON
- Falls back safely if upstream fails or the payload is malformed

### `app/services/nutrition.py`

Purpose:

- Aggregate meal totals across a day

### `app/services/recommendations.py`

Purpose:

- Compute remaining macros
- Produce recommendation cards from daily state and user goal

## iOS Modules

### `AppViewModel.swift`

Purpose:

- Hold app state for dashboard, profile, errors, and meal drafts
- Orchestrate network calls
- Manage analyze/save flow

State highlights:

- `dashboard`
- `profile`
- `mealDraft`
- `errorMessage`
- `serverURL`

### `APIClient.swift`

Purpose:

- Make HTTP calls to backend
- Handle JSON and multipart requests
- Decode ISO-8601 dates, including `Z` timestamps

Important calls:

- `fetchProfile`
- `updateProfile`
- `fetchDashboard`
- `analyzeMeal`
- `saveMeal`

### `LogMealView.swift`

Purpose:

- Photo selection
- Draft-generation trigger
- Editable review UI before saving

Current UX pattern:

- Analyze first
- Show prefilled draft
- Let user adjust summary and line items
- Recompute totals locally
- Save explicitly

## Logging and Observability

Current backend logging includes:

- Analyze completion events
- Save events
- Raw OpenAI response preview
- Fallback warnings when OpenAI fails or returns invalid JSON/payloads

Current limitation:

- Logs go to the backend terminal only
- There is no persistent structured log store

## Failure Modes

### OpenAI unavailable or malformed

Behavior:

- Backend falls back to demo/fallback analysis
- Request still completes unless a different route-level error occurs

### Non-food image uploaded

Behavior:

- Analyzer returns `is_food_image = false`
- Backend responds with `400`
- iOS surfaces the error message to the user

### Bad timestamp input

Behavior:

- Backend normalizes `Z` timestamps and supports UTC-style ISO input

### Invalid manual edits from client

Behavior:

- Backend recomputes totals from edited items before saving
- This prevents client-submitted totals from drifting away from item values

## Data Contracts

### Analyze Draft Response

Purpose:

- Return a temporary editable meal draft
- Do not persist to the DB yet

Contains:

- `meal_type`
- `consumed_at`
- `image_path`
- `analysis`

### Save Meal Request

Purpose:

- Persist the reviewed draft

Contains:

- `meal_type`
- `consumed_at`
- `image_path`
- `analysis`

## Security and Privacy Notes

Current MVP assumptions:

- CORS is fully open
- Images are stored locally on disk
- SQLite is local and unencrypted
- API key is loaded from `.env`

This is acceptable for local development, but not sufficient for production.

## Current Tradeoffs

Strengths:

- Very small stack
- Fast local iteration
- End-to-end functionality is easy to trace
- Draft-before-save flow reduces bad automatic entries

Known limitations:

- No auth or multi-user support
- SQLite JSON storage limits analytics/reporting depth
- No background jobs or queueing
- No persistent audit trail for model responses beyond terminal logs
- Non-food detection is model-driven rather than classifier-backed

## Suggested Next Steps

1. Add image compression and upload-size limits in iOS/backend
2. Persist structured request/response debug records for meal analysis
3. Add manual item add/remove/reorder polish in the iOS draft editor
4. Add explicit loading/success states around save
5. Introduce real user accounts and per-user data isolation
