<!--
  PROPOSED UPDATE — DRAFT (MVM-31)
  Compiled by: @documentation-agent, 2026-07-16
  Based on: MVM-27 Comprehensive Audit Report and all Phase 0 / Phase 1 audit documents
  Status: Awaiting review by @dsharma074 and @pm before merge
-->

# Meal Vision Architecture

> **DRAFT — PROPOSED UPDATE**
> This document is a proposed revision to `ARCHITECTURE.md` produced as deliverable MVM-31.
> It incorporates all findings from the Phase 0 / Phase 1 audit (MVM-27) and CEO decisions
> DEC-05 and DEC-07 (2026-07-16). Changes from the previous version are called out
> explicitly in the [Discrepancy Log](#discrepancy-log) at the end.

---

## Overview

Meal Vision is a **locally-deployed** MVP for photo-based meal logging. It has three components:

- A **SwiftUI iOS client** in `ios/MealVisionIOS/`
- A **FastAPI backend** in `app/`
- A **legacy static web frontend** in `app/static/` (development use only)

The backend is the system authority for all data: the iOS app and static frontend are
stateless clients that communicate exclusively through the REST API. The app requires a live
server connection for every operation — there is no local data store, offline queue, or
optimistic-write layer.

**Deployment target:** App Store (iOS) first. Android Play Store is deferred to a future
sprint after end-to-end iOS testing is complete. The REST API backend is intentionally
platform-agnostic to support a future Android client without architectural changes.

### Primary Workflow

1. User selects a meal photo in the iOS app.
2. iOS uploads the image to the backend for analysis.
3. Backend stores the image to disk, calls OpenAI (or a demo fallback), and returns an
   editable draft.
4. User reviews and edits the draft in the app.
5. iOS sends the confirmed draft to the backend to persist.
6. Backend inserts the meal into SQLite and returns the refreshed dashboard.

---

## High-Level Components

```
iOS App (SwiftUI)    --HTTP-->  FastAPI Backend (Python / Uvicorn)
                                       +--> SQLite  (meal_vision.db)
                                       +--> OpenAI API (gpt-4.1-mini)
                                       +--> Disk    (app/uploads/)

Browser (any)        --HTTP-->  Static Frontend (app/static/index.html)
                                       +--> Same FastAPI backend above
```

The static frontend is mounted at `GET /` and `/static` and served as a `FileResponse` /
`StaticFiles` mount. It shares the same backend but is a **separate, legacy client** used
only during local development. Its meal-logging flow is currently broken (see
[Legacy Static Frontend](#legacy-static-frontend)).

---

## iOS App

### File Inventory

| File | Responsibility |
|---|---|
| `MealVisionIOSApp.swift` | App entry point (`@main`); owns `AppViewModel` as `@StateObject`; injects it via `.environmentObject` |
| `RootTabView.swift` | 3-tab navigation shell; hides native tab bar; overlays custom `FloatingTabBar`; hosts global error alert |
| `DashboardView.swift` | Daily calorie/macro snapshot, streak display, AI recommendations, meal timeline |
| `LogMealView.swift` | Photo selection -> AI analysis -> draft review/edit -> save |
| `ProfileView.swift` | Server URL configuration; user profile and goal editing |
| `AppViewModel.swift` | Single `ObservableObject`; all app state and API orchestration |
| `APIClient.swift` | HTTP client; JSON and multipart requests; ISO-8601 date decoding |
| `APIModels.swift` | All `Codable` data transfer objects used by the iOS app |
| `AppTheme.swift` | Design token namespace (`AppTheme` enum) and reusable view components |
| `Info.plist` | App permissions and transport security configuration |

### View Hierarchy and Navigation

```
MealVisionIOSApp (@main)
+-- WindowGroup
    +-- RootTabView        <- TabView (3 tabs, native tab bar hidden)
        |   FloatingTabBar (custom capsule bar, ZStack overlay)
        +-- DashboardView  (tab: Home)
        |   +-- NavigationStack (nav bar hidden -- no push navigation used)
        +-- LogMealView    (tab: Log Meal)
        |   +-- NavigationStack (nav bar hidden -- no push navigation used)
        +-- ProfileView    (tab: Profile)
            +-- NavigationStack (nav bar hidden -- no push navigation used)
```

Navigation is entirely tab-based. No `NavigationLink`, `.sheet`, or `.fullScreenCover` is
used anywhere. There are no drill-down or detail screens.

### Reusable UI Components (AppTheme.swift)

`AppTheme.swift` is the canonical file for all design tokens and shared UI components.
Contributors making visual changes should start here.

| Component | Type | Purpose |
|---|---|---|
| `AppTheme` | `enum` (namespace) | All color tokens (see Color Tokens table below) |
| `WarmBackground` | `View` | Full-screen warm tri-color gradient with blurred blob overlays |
| `GlassCard` | Generic `View` | Frosted glass card (white 78% opacity, 26pt radius, shadow) |
| `ScreenHeader` | `View` | Page-level header: eyebrow label, large title, subtitle |
| `SectionHeader` | `View` | Section-level heading: title + subtitle row |
| `MacroPill` | `View` | Tinted pill badge showing a macro label and value |

**Color Tokens:**

| Token | Approx. Hex | Usage |
|---|---|---|
| `background` | `#F7F2EB` | Page backgrounds |
| `card` | White @ 78% | `GlassCard` fill |
| `textPrimary` | `#29201A` | Headings, primary text |
| `textSecondary` | `#695750` | Labels, secondary text |
| `orange` | `#E0633A` | Primary brand accent, buttons, highlights |
| `orangeLight` | `#F8B869` | Secondary accent, macro pills |
| `green` | `#4F9761` | Protein tint, on-track streak |
| `cream` | `#FCF9F5` | Draft hero card background |
| `shadow` | Black @ 12% | Card shadows |
| `surface` | White @ 94% | `FloatingTabBar` fill |

All colors are defined programmatically — the asset catalogue contains no named colors.
There is currently no Dark Mode adaptation.

### State Management

| Pattern | Usage |
|---|---|
| `ObservableObject` | `AppViewModel` is the only observable; all shared state lives here |
| `@StateObject` | `MealVisionIOSApp` owns `AppViewModel` |
| `@EnvironmentObject` | All screens consume `AppViewModel` via environment injection |
| `@Published` | `dashboard`, `profile`, `isLoading`, `isSubmittingMeal`, `mealDraft`, `errorMessage`, `serverURL` |
| `@State` | Local view state: selected tab, photo picker selection, draft edits, profile form fields |
| `@Binding` | `FloatingTabBar` receives `selectedTab: Binding<AppTab>` from `RootTabView` |
| `@MainActor` | `AppViewModel` is `@MainActor` — all UI mutations happen on the main thread |
| `UserDefaults` | `serverURL` persisted under key `"mealvision.serverURL"` |
| `Task {}` | Bridges sync button closures to async API calls |

**AppViewModel published properties:**

| Property | Type | Purpose |
|---|---|---|
| `dashboard` | `DashboardResponse?` | Current day's dashboard |
| `profile` | `Profile?` | Loaded user profile |
| `isLoading` | `Bool` | Global loading flag (bootstrap + profile save) |
| `isSubmittingMeal` | `Bool` | Meal analyze/save in-flight flag |
| `mealDraft` | `AnalyzeMealDraftResponse?` | AI-generated draft awaiting user review |
| `errorMessage` | `String?` | Last error message; drives the global alert in `RootTabView` |
| `serverURL` | `String` | Currently configured backend base URL |

**AppViewModel methods:**

| Method | Endpoint | Notes |
|---|---|---|
| `bootstrap()` | GET /api/profile + GET /api/dashboard | Called on init and after server URL change |
| `analyzeMeal(imageData:mealType:consumedAt:)` | POST /api/meals/analyze | Multipart; sets `mealDraft` |
| `saveMealDraft(_:)` | POST /api/meals | Updates `dashboard`, clears `mealDraft` |
| `saveProfile(_:)` | PUT /api/profile | Updates `profile` |
| `updateServerURL(_:)` | -- | Normalizes URL, persists to UserDefaults, re-runs bootstrap |
| `discardMealDraft()` | -- | Sets `mealDraft = nil` |
| `imageURL(for:)` | -- | Constructs full URL from relative `imagePath` + `serverURL` |

### Network Layer (APIClient.swift)

`APIClient` has no hardcoded base URL. Every method accepts `baseURL: String` from
`AppViewModel.serverURL`. The default is `http://127.0.0.1:8000`, overridable via the
Profile tab.

| Request type | Mechanism |
|---|---|
| GET | `URLSession.data(from: URL)` |
| PUT / POST JSON | `URLRequest` with `Content-Type: application/json`; body via `JSONEncoder` (`.convertToSnakeCase`) |
| POST multipart | Manual boundary; `appendMultipartField` / `appendMultipartFile` Data extensions |

Response decoding uses `.convertFromSnakeCase` and a custom date strategy supporting
ISO 8601 with and without fractional seconds, and naive timestamps suffixed with `Z`.

### Photo Capture

Photo selection uses `PhotosPicker` (`PHPickerViewController`, out-of-process). This API
does **not** require `NSPhotoLibraryUsageDescription` in `Info.plist` on iOS 14+. The
selected image data (`Data`) is passed directly to the multipart upload without EXIF
stripping (see Security Notes).

### Transport Configuration (Info.plist)

The app connects to an HTTP backend by default. The following key must be present in
`Info.plist` for physical-device connections to a LAN server to succeed:

| Key | Required value | Reason |
|---|---|---|
| `NSAppTransportSecurity` | `{ NSAllowsLocalNetworking: YES }` | ATS blocks `http://` on physical devices; the local networking exception allows LAN connections without opening all HTTP globally |

For production deployment (cloud backend, HTTPS) the ATS exception should be removed and
HTTPS enforced instead.

---

## FastAPI Backend

### File Inventory

| File | Responsibility |
|---|---|
| `app/config.py` | Read env vars and `.env` (via `python-dotenv`); resolve database and upload paths; expose mutable global settings |
| `app/main.py` | FastAPI app, all routes, file upload handling, middleware registration |
| `app/db.py` | All SQLite access; schema initialization; profile/meal CRUD; dashboard assembly |
| `app/models.py` | All Pydantic request/response models |
| `app/services/openai_meal_analyzer.py` | OpenAI multimodal analysis; demo fallback; non-food rejection |
| `app/services/nutrition.py` | Daily macro aggregation |
| `app/services/recommendations.py` | Remaining macro computation; recommendation card generation |

### Middleware

| Middleware | Configuration |
|---|---|
| `CORSMiddleware` | `allow_origins=["*"]`, `allow_credentials=True`, `allow_methods=["*"]`, `allow_headers=["*"]` |

No authentication, rate-limiting, request-size-limiting, or structured error-handling
middleware is registered. See Security Notes.

### Static Mounts

| Mount path | Source | Notes |
|---|---|---|
| `GET /` | `app/static/index.html` | `FileResponse` -- serves the legacy frontend |
| `/static` | `app/static/` | `StaticFiles` mount |
| `/uploads` | `app/uploads/` | `StaticFiles` mount -- publicly accessible, no authentication |

### External Dependencies

| Service | Package | Version | Usage |
|---|---|---|---|
| OpenAI API | `openai` | 1.107.0 | Multimodal analysis via `responses.create()`, model `gpt-4.1-mini` |

`python-dotenv` is used in `app/config.py` but was absent from `requirements.txt` at the
time of audit; fresh installs fail at runtime without it (SEC-03 -- must be fixed before
any deployment).

### OpenAI Fallback Behavior

The backend has a three-tier fallback:

1. No `OPENAI_API_KEY` set -> returns demo analysis data (`source: "demo"`).
2. API failure -> returns fallback analysis data (`source: "fallback"`).
3. Invalid JSON in API response -> returns fallback analysis data.

Non-food images are rejected with `is_food_image: false` in live OpenAI mode.
Demo and fallback modes always return `is_food_image: true` -- non-food rejection is inactive
in those modes.

---

## SQLite Database Schema

**Database file:** `meal_vision.db` (path configurable via `DATABASE_PATH` env var)

No ORM is used. The backend accesses SQLite directly via Python's `sqlite3` module.
Profile and meal analysis objects are stored as JSON blobs rather than normalized columns.

### Table: `profile`

| Column | Type | Constraint |
|---|---|---|
| `id` | `INTEGER` | `PRIMARY KEY`, `CHECK (id = 1)` -- enforces singleton row |
| `data` | `TEXT` | `NOT NULL` -- full `Profile` object serialized as JSON |

### Table: `meals`

| Column | Type | Constraint |
|---|---|---|
| `id` | `INTEGER` | `PRIMARY KEY AUTOINCREMENT` |
| `meal_type` | `TEXT` | `NOT NULL` |
| `consumed_at` | `TEXT` | `NOT NULL` -- ISO 8601 string |
| `image_path` | `TEXT` | `NOT NULL` -- relative path under `app/uploads/` |
| `analysis` | `TEXT` | `NOT NULL` -- `MealAnalysis` object serialized as JSON |

**Schema limitations:** No index on `consumed_at` -- date-range queries perform a full
table scan. No migration framework. JSON blobs limit analytics and query ergonomics.

---

## API Endpoint Inventory

| # | Path | Method | Request | Response | Notes |
|---|---|---|---|---|---|
| 1 | `/` | GET | -- | `FileResponse` | Serves `app/static/index.html` |
| 2 | `/api/health` | GET | -- | Ad-hoc dict | Exposes filesystem paths -- see Security Notes |
| 3 | `/api/profile` | GET | -- | `Profile` | Returns singleton profile |
| 4 | `/api/profile` | PUT | `ProfileUpdate` (JSON) | `Profile` | Replaces all profile fields |
| 5 | `/api/dashboard` | GET | `day` query param (optional, `YYYY-MM-DD`) | `DashboardResponse` | Invalid `day` -> HTTP 500 (known bug; expected: 400) |
| 6 | `/api/meals/analyze` | POST | Multipart: `meal_type`, `consumed_at`, `image` | `AnalyzeMealDraftResponse` | Image stored to disk; analysis via OpenAI or fallback |
| 7 | `/api/meals` | POST | `SaveMealRequest` (JSON) | `AnalyzeMealResponse` | Persists meal; returns saved meal + refreshed dashboard |

---

## Data Contracts

All backend models are defined in `app/models.py` (Pydantic).
All iOS models are defined in `APIModels.swift` (Codable).
Backend uses `snake_case`; the iOS decoder uses `.convertFromSnakeCase` -- no manual key mapping needed.

### Primitive Types

#### `MacroTotals`

| Field | Backend type | iOS type (camelCase) | Default |
|---|---|---|---|
| `calories` | `int` | `Int` | 0 |
| `protein_g` | `float` | `Double` (`proteinG`) | 0 |
| `carbs_g` | `float` | `Double` (`carbsG`) | 0 |
| `fat_g` | `float` | `Double` (`fatG`) | 0 |

#### `FoodItem`

| Field | Backend type | iOS type (camelCase) |
|---|---|---|
| `name` | `str` | `String` |
| `estimated_portion` | `str` | `String` (`estimatedPortion`) |
| `calories` | `int` | `Int` |
| `protein_g` | `float` | `Double` (`proteinG`) |
| `carbs_g` | `float` | `Double` (`carbsG`) |
| `fat_g` | `float` | `Double` (`fatG`) |
| `confidence` | `float` (0-1) | `Double` |

#### `MealAnalysis`

| Field | Backend type | iOS type (camelCase) |
|---|---|---|
| `summary` | `str` | `String` |
| `items` | `list[FoodItem]` | `[FoodItem]` |
| `totals` | `MacroTotals` | `MacroTotals` |
| `assumptions` | `list[str]` | `[String]` |
| `source` | `str` | `String` |
| `is_food_image` | `bool` (default `True`) | `Bool` (`isFoodImage`, default `true`) |
| `rejection_reason` | `str or None` | `String?` (`rejectionReason`) |

### Profile Models

#### `Profile` / `ProfileUpdate`

`ProfileUpdate` has the same fields as `Profile`. All fields are required on PUT.

| Field | Backend type | iOS type (camelCase) |
|---|---|---|
| `name` | `str` | `String` |
| `age` | `int` | `Int` |
| `weight_kg` | `float` | `Double` (`weightKg`) |
| `height_cm` | `float` | `Double` (`heightCm`) |
| `goal` | `str` | `GoalType` enum |
| `calorie_target` | `int` | `Int` (`calorieTarget`) |
| `protein_target` | `int` | `Int` (`proteinTarget`) |
| `carb_target` | `int` | `Int` (`carbTarget`) |
| `fat_target` | `int` | `Int` (`fatTarget`) |
| `dietary_preference` | `str` | `String` (`dietaryPreference`) |

`GoalType` enum values: `fat_loss` (iOS: `fatLoss`), `maintenance`, `muscle_gain` (iOS: `muscleGain`).

### Meal Models

#### `StoredMeal`

| Field | Backend type | iOS type (camelCase) |
|---|---|---|
| `id` | `int` | `Int` |
| `meal_type` | `str` | `MealType` enum (`mealType`) |
| `consumed_at` | `str` | `Date` (`consumedAt`, ISO 8601) |
| `image_path` | `str` | `String` (`imagePath`) |
| `analysis` | `MealAnalysis` | `MealAnalysis` |

`MealType` enum values: `breakfast`, `lunch`, `dinner`, `snack`.

#### `AnalyzeMealDraftResponse`

Returned by `POST /api/meals/analyze`. Represents a draft **not yet persisted** to the database.

| Field | Type |
|---|---|
| `meal_type` | `str` |
| `consumed_at` | `str` |
| `image_path` | `str` |
| `analysis` | `MealAnalysis` |

#### `SaveMealRequest`

Request body for `POST /api/meals`. The client submits the reviewed draft for persistence.

| Field | Type |
|---|---|
| `meal_type` | `str` |
| `consumed_at` | `str` |
| `image_path` | `str` |
| `analysis` | `MealAnalysis` |

#### `AnalyzeMealResponse`

Returned by `POST /api/meals` after the meal is persisted.

| Field | Type |
|---|---|
| `meal` | `StoredMeal` |
| `dashboard` | `DashboardResponse` |

### Dashboard Model

#### `DashboardResponse`

Returned by `GET /api/dashboard` and piggybacked on `POST /api/meals`.

| Field | Type |
|---|---|
| `date` | `str` (YYYY-MM-DD) |
| `profile` | `Profile` |
| `totals` | `MacroTotals` |
| `meals` | `list[StoredMeal]` |
| `streaks` | `Streaks` |
| `recommendations` | `list[Recommendation]` |
| `remaining` | `MacroTotals` |

#### `Streaks`

| Field | Type |
|---|---|
| `logging_days` | `int` |
| `on_target_days` | `int` |

---

## Request Flows

### 1. Bootstrap Flow

1. `MealVisionIOSApp` creates `AppViewModel` as `@StateObject`.
2. `AppViewModel.bootstrap()` is called on init; it fetches `GET /api/profile` and
   `GET /api/dashboard` concurrently.
3. Published properties update; the UI re-renders reactively.

### 2. Meal Draft Flow

**Client:**

1. User selects a photo (`PhotosPicker`), meal type, and timestamp in `LogMealView`.
2. App calls `AppViewModel.analyzeMeal(imageData:mealType:consumedAt:)`.
3. `APIClient.analyzeMeal()` sends a multipart `POST /api/meals/analyze`.
4. On success, `mealDraft` is set; `LogMealView` reveals the analysis editor card.

**Backend:**

1. Validates `meal_type`; generates a UUID filename for the upload.
2. Saves the raw image bytes (including EXIF) to `app/uploads/`.
3. Calls `MealAnalyzer.analyze()` (OpenAI or fallback).
4. Normalizes totals; rejects non-food images with `400` when `is_food_image = false` in live mode.
5. Returns `AnalyzeMealDraftResponse` (not yet persisted).

**Data flow (including known privacy gap):**

```
PhotosPicker (PHPicker, out-of-process)
  -> imageData: Data  [includes EXIF -- GPS coordinates if location was enabled]
      -> multipart POST /api/meals/analyze
            -> image saved to disk WITH EXIF intact   [privacy gap IOS-SEC-09]
            -> image sent to OpenAI WITH EXIF intact  [privacy gap PRIV-01]
            -> AnalyzeMealDraftResponse
                 -> viewModel.mealDraft
                      -> analysis editor card (user edits)
```

### 3. Meal Save Flow

**Client:**

1. User edits the draft summary, food items, and macros in `LogMealView`.
2. App locally recomputes `MacroTotals` from edited line items.
3. App calls `AppViewModel.saveMealDraft()` -> `POST /api/meals`.
4. `mealDraft` is cleared; `dashboard` is updated with the response.

**Backend:**

1. Validates `image_path` (prefix check -- path traversal risk exists, see Security Notes).
2. Recomputes `MacroTotals` from `items` server-side (client-submitted totals are overwritten).
3. Inserts a row into the `meals` table.
4. Calls `db.get_dashboard(date)` -> `nutrition.summarize_day()` ->
   `recommendations.compute_remaining_macros()` -> `recommendations.build_recommendations()` ->
   `db.calculate_streaks()`.
5. Returns `AnalyzeMealResponse` with the saved `StoredMeal` and refreshed `DashboardResponse`.

### 4. Dashboard Flow

```
GET /api/dashboard?day=YYYY-MM-DD
  -> db.get_dashboard(day)
       -> SELECT * FROM meals WHERE consumed_at LIKE 'YYYY-MM-DD%'  (full table scan -- no index)
       -> nutrition.summarize_day(meals)                  -> MacroTotals (totals)
       -> recommendations.compute_remaining_macros(...)   -> MacroTotals (remaining)
       -> recommendations.build_recommendations(...)      -> [Recommendation]
       -> db.calculate_streaks()                          -> Streaks
  -> DashboardResponse
```

---

## Legacy Static Frontend

**Location:** `app/static/index.html`, `app/static/app.js`, `app/static/style.css`
**Served at:** `GET /` and `/static/`
**Purpose:** Browser-based meal-logging interface for local development only.

The static frontend is a third client for the same REST API. Its meal-logging flow is
**permanently broken**:

- `app.js` calls `POST /api/meals/analyze` and receives `AnalyzeMealDraftResponse`.
- It attempts to read a field at an incorrect path, causing a `TypeError` that halts execution.
- `POST /api/meals` is never called; no meal is ever saved.
- A phantom upload file is created on disk from every analyze call.

The static frontend should be **deprecated and removed before production deployment**.
It is not part of the App Store product. Keep it only as a backend smoke-test tool if
desired, but document it as non-functional for meal logging.

---

## Backend Modules

### `app/config.py`

Reads env vars and `.env` (via `python-dotenv`). Resolves database and upload paths.
Exposes a mutable global settings object.

Important fields: `OPENAI_API_KEY`, `OPENAI_MODEL` (default: `gpt-4.1-mini`),
`DATABASE_PATH`, `UPLOAD_DIR`, `APP_HOST`, `APP_PORT`.

### `app/main.py`

Defines the FastAPI app and all six API routes. Handles file uploads (`UploadFile`),
timestamp parsing, and response assembly. Logs analyze/save events to the terminal.

### `app/db.py`

Owns all SQLite access. Initializes schema. Reads and writes profile and meals. Assembles
`DashboardResponse` by orchestrating `nutrition`, `recommendations`, and streak calculation.

Design note: JSON blobs (`profile.data`, `meals.analysis`) keep the MVP simple but limit
analytics and reporting depth.

### `app/models.py`

Defines all Pydantic request and response models (see Data Contracts section).

### `app/services/openai_meal_analyzer.py`

Encodes image bytes as base64. Sends a JSON-oriented prompt to OpenAI's `gpt-4.1-mini`
model. Parses the response. Falls back to demo data if the key is absent, the call fails,
or the payload is malformed. Rejects non-food images in live mode.

### `app/services/nutrition.py`

Aggregates `MacroTotals` across all meals in a day.

### `app/services/recommendations.py`

Computes remaining macros and produces `Recommendation` cards from daily state and user goal.

---

## Logging and Observability

**Backend (current):** Analyze events, save events, raw OpenAI response preview (first
500 chars), and fallback warnings are logged to the backend terminal only. No persistent
structured log store.

**iOS (current):** API response payloads -- including health data (profile, dashboard) --
are printed via `print()` in production builds. This is a security and privacy issue
(IOS-SEC-06). All logging should be gated behind `#if DEBUG` before App Store submission.

---

## Failure Modes

### OpenAI unavailable or malformed response

Backend falls back to demo/fallback analysis. The request completes successfully.

### Non-food image uploaded

Analyzer returns `is_food_image = false` in live mode; backend responds with `400`.
In demo or fallback mode `is_food_image` is always `true` -- rejection is inactive.
The iOS app surfaces this as a generic error alert; there is no dedicated rejection UI state.

### Bad timestamp input

`APIClient` normalizes naive timestamps by appending `Z`. The backend's `datetime.fromisoformat`
handles both ISO 8601 formats.

### Invalid `day` parameter on dashboard

An unparseable `day` string triggers an unguarded `ValueError` -> HTTP 500 (known bug;
expected: HTTP 400 with a descriptive message).

### Invalid manual edits from client

Backend recomputes `MacroTotals` from submitted `items` before saving, so client-edited
totals cannot drift away from the line-item values.

### Network failure (iOS)

All API calls are fire-and-forget with no retry. A failure sets `errorMessage`, surfaced as
a generic global alert. There is no offline cache, queued operation persistence,
`NWPathMonitor`, or custom request timeout (system defaults: 60 s request, 7-day resource).

---

## Security and Privacy Notes

The current posture is acceptable for local development. It is **not acceptable for App
Store submission or any internet-facing deployment**. The security remediation backlog
(MVM-25) tracks all required fixes; vulnerability remediation is always the top priority
(CEO DEC-06).

| Area | Current state | Required before deployment |
|---|---|---|
| CORS | `allow_origins=["*"]` + `allow_credentials=True` | Restrict to known origins |
| Authentication | None -- all endpoints public | Per-user auth for production |
| File upload size | Unbounded | 10 MB cap (SEC-04) |
| File type validation | None -- any file accepted | Extension + magic-byte allowlist (SEC-05/06) |
| Path traversal | `image_path` prefix check bypassable | Canonical path validation (SEC-07) |
| EXIF stripping | None -- GPS coordinates sent to OpenAI | Strip before upload (IOS-SEC-09/PRIV-01) |
| Transport (iOS) | HTTP by default | HTTPS for production; `NSAllowsLocalNetworking` for dev |
| Error exposure | `str(exc)` returned to client | Sanitized error messages (SEC-09) |
| Health endpoint | Exposes `database_path` and `upload_dir` | Remove filesystem paths (SEC-12) |
| Dependencies | `python-multipart` 0.0.20 (6 CVEs), `starlette` 0.47.3 (7 CVEs) | Update before any deployment (SEC-01/02) |
| `python-dotenv` | Missing from `requirements.txt` | Add to `requirements.txt` (SEC-03) |
| iOS debug logging | Health data printed in production | Gate all logging behind `#if DEBUG` (IOS-SEC-06) |
| Privacy policy | Absent | Required for App Store (PRIV-02) |
| Data deletion | No endpoint or UI | Required for App Store + GDPR (PRIV-03) |

### Deployment environment assumptions (current)

- SQLite database is local and unencrypted.
- Uploaded images are stored on local disk (`app/uploads/`) with no access control.
- The `/uploads/` static mount serves all uploaded files publicly with no authentication.
- API key is loaded from `.env`.

---

## Current Tradeoffs

### Strengths

- Small, auditable stack with fast local iteration.
- End-to-end flow is fully connected and functional for single-user local development.
- Draft-before-save pattern prevents accidental bad entries.
- Three-tier OpenAI fallback keeps the app usable without a valid API key.
- Platform-agnostic REST API backend supports a future Android client.

### Known Limitations

- No authentication or multi-user support.
- SQLite JSON blob storage limits analytics and query ergonomics.
- No background jobs or operation queuing.
- No offline capability -- all actions require a live server connection.
- No persistent structured log store (terminal-only).
- No EXIF stripping -- GPS coordinates flow to OpenAI.
- No app icon -- App Store submission gate.
- Accessibility is non-compliant (zero VoiceOver modifiers, hardcoded font sizes, contrast failures).
- Static frontend meal-logging flow is broken.

---

## Discrepancy Log

Every material difference between the previous `ARCHITECTURE.md` (395 lines, pre-audit)
and this proposed update. All findings reference the audit source document.

| Gap ID | Location in old doc | Old claim | Corrected claim | Source |
|---|---|---|---|---|
| **DEC-05** | Overview | "Meal Vision is a **local-first** MVP" | "Meal Vision is a **locally-deployed** MVP" -- the app is server-dependent with no offline capability | MVM-12 section 9.3, CEO DEC-05 |
| **GAP-11** | High-Level Components | Two clients shown (iOS app + backend) | Three clients: iOS app, FastAPI backend, and legacy static frontend (`app/static/`) | MVM-2 GAP-11, MVM-5 |
| **GAP-6** | Key screens list | `DashboardView`, `LogMealView`, `ProfileView` only | Added `RootTabView` as the primary 3-tab navigation shell | MVM-2 GAP-6, MVM-4 section 5 |
| **GAP-4** | iOS Modules | `AppTheme.swift` not mentioned | `AppTheme.swift` documented as the canonical design token file and reusable component library | MVM-2 GAP-4, MVM-4 section 1 |
| **GAP-5** | iOS Modules | `APIModels.swift` listed but not described | `APIModels.swift` documented with all Codable structs and enums | MVM-2 GAP-5, MVM-4 section 4 |
| **GAP-7** | Data Contracts | Only `AnalyzeMealDraftResponse` and `SaveMealRequest` documented | All models now documented: `MacroTotals`, `FoodItem`, `MealAnalysis`, `Profile`, `ProfileUpdate`, `StoredMeal`, `AnalyzeMealDraftResponse`, `SaveMealRequest`, `AnalyzeMealResponse`, `DashboardResponse`, `Streaks` | MVM-2 GAP-7, MVM-27 section 2.2 |
| **API-7** | Endpoint list | `POST /api/meals` absent from README endpoint list | `POST /api/meals` included in the full endpoint inventory table with request/response schema | MVM-2 GAP-2 |
| **Schema** | SQLite Storage | Tables listed by name only | Full column definitions added for both tables including constraints and storage model notes | MVM-27 section 2.3 |
| **Nav** | iOS App | Navigation not described beyond tab mentions | Full navigation hierarchy documented; confirmed tab-only (no `NavigationLink`, `.sheet`, or `.fullScreenCover`) | MVM-4 section 5 |
| **State** | iOS App | State management not described | `AppViewModel` published properties, methods, and all state patterns documented | MVM-4 section 8 |
| **EXIF** | Request Flows | Data flow did not mention EXIF | EXIF/GPS metadata flowing to backend and OpenAI explicitly noted as a privacy gap | MVM-21, MVM-10 |
| **ATS** | iOS App | `Info.plist` not described | `NSAppTransportSecurity` requirement documented; `NSAllowsLocalNetworking` recommended for local dev | MVM-4 section 7, MVM-21 |
| **PHPicker** | iOS App | Photo library permission not described | Clarified that PHPicker (iOS 14+) does not require `NSPhotoLibraryUsageDescription` | MVM-8 (correction of MVM-4 finding F1) |
| **StaticFE** | Failure Modes | Static frontend not mentioned | Static frontend documented with its broken meal-logging flow explained | MVM-5 |
| **Logging** | Logging | Only backend logging described | iOS `print()` logging of health data in production noted as a security issue | MVM-21 |
| **Deployment** | Overview / Next Steps | No deployment roadmap | App Store (iOS) first; Android Play Store deferred; backend stays REST API for cross-platform support | CEO DEC-05, DEC-07 |

---

*This proposed update was compiled by @documentation-agent on behalf of the project team,
based on the comprehensive audit report (MVM-27) and all Phase 0 / Phase 1 source documents.
It is submitted for review by @dsharma074 and @pm before merge into `main`.*
