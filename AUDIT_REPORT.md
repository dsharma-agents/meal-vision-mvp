# MVM-27 — Meal Vision MVP: Comprehensive Audit Report

**Compiled by:** @documentation-agent  
**Date:** 2026-07-16  
**Scope:** Phase 0 and Phase 1 audit findings across all system components: FastAPI backend, SwiftUI iOS app, legacy static frontend, existing documentation, and end-to-end user flow  
**Source documents:** MVM-2, MVM-3 (task comment), MVM-4, MVM-5, MVM-6, MVM-7, MVM-8, MVM-9, MVM-10, MVM-11, MVM-12, MVM-20, MVM-21  
**Repository:** `dsharma-agents/meal-vision-mvp`, branch `main`

---

## Executive Summary

Meal Vision MVP is a photo-based meal logging system comprising a FastAPI backend (Python), a SwiftUI iOS client, and a legacy static HTML/CSS/JS frontend. The audit was conducted across five auditor roles over Phase 0 (repository audit and gap analysis) and Phase 1 (security review).

### Architecture at a Glance

```
iOS App (SwiftUI)  ──HTTP──▶  FastAPI Backend (Python/Uvicorn)
                                    ├──▶ SQLite (profile, meals)
                                    ├──▶ OpenAI API (multimodal analysis)
                                    └──▶ Disk (app/uploads/, image files)

Browser (any)       ──HTTP──▶  Static Frontend (app/static/)  [legacy, dev-only]
```

### Overall Assessment

The core user flow — select photo → analyze → review/edit draft → save → refresh dashboard — is **fully implemented and end-to-end connected** (see MVM-6). The MVP is functional for single-user local development. However, it is **not production-ready or App Store-ready** due to a significant concentration of security, privacy, and UX gaps.

### Critical Issue Summary

| Severity | Count | Scope |
|---|---|---|
| **Critical** | 8 | 4 backend (dependency CVEs, no upload size limit) + 2 iOS (EXIF leak, no ATS) + 2 privacy (no privacy policy, no data deletion) |
| **High** | 18 | File upload security, CORS, error handling, transport, compliance, UX gaps |
| **Medium** | 29 | Input validation, error UX, state coverage, accessibility, offline handling |
| **Low** | 22 | Deprecation warnings, best-practice hardening, minor UX polish |

### Blocking Issues — Must Resolve Before Any Deployment

1. **SEC-01/02**: `python-multipart 0.0.20` (6 CVEs) and `starlette 0.47.3` (7 CVEs) must be updated before any deployment.
2. **SEC-04**: No file upload size limit — enables disk exhaustion DoS.
3. **IOS-SEC-09/PRIV-01**: Image EXIF metadata (including GPS coordinates) never stripped — flows to backend and to OpenAI.
4. **IOS-SEC-03**: No `NSAppTransportSecurity` configuration — HTTP connections blocked on physical devices.
5. **PRIV-02**: No privacy policy — App Store submission will be rejected.
6. **PRIV-03**: No user data deletion mechanism — App Store compliance and GDPR requirement.
7. **SEC-05/06**: No file content-type validation allows stored XSS via non-image uploads served at `/uploads/`.

---

## 1. Documentation Review

> **Source:** MVM-2 — Documentation Review Findings

### 1.1 File Inventory

| File | Lines | Status |
|---|---|---|
| `README.md` | 50 | ⚠️ Mostly accurate, 3 gaps |
| `ARCHITECTURE.md` | 395 | ⚠️ Mostly accurate, 5 gaps |
| `ios/README.md` | 57 | ⚠️ Mostly accurate, 3 gaps |

**Overall verdict:** Documentation is mostly fresh and accurate. No major contradictions between docs and code. Key endpoints and modules are described correctly. Gaps are mostly omissions rather than errors.

### 1.2 Discrepancy List

| Gap ID | Severity | Document | Issue |
|---|---|---|---|
| **GAP-1** | HIGH | `README.md` | Broken absolute local path link to `ios/README.md` — renders as broken on GitHub |
| **GAP-2** | MEDIUM | `README.md` | `POST /api/meals` endpoint missing from API endpoints section |
| **GAP-3** | MEDIUM | `README.md` | No test suite documentation — `tests/test_backend.py` exists but is never mentioned |
| **GAP-7** | MEDIUM | `ARCHITECTURE.md` | Data Contracts section incomplete — missing `Profile`, `DashboardResponse`, `AnalyzeMealResponse`, `StoredMeal`, `FoodItem`, `MacroTotals` |
| **GAP-8** | MEDIUM | `ios/README.md` | No explicit screen inventory table — 4 screens exist in code, none tabulated |
| **GAP-4** | LOW | `ARCHITECTURE.md` | `AppTheme.swift` undocumented — canonical design token file not mentioned |
| **GAP-5** | LOW | `ARCHITECTURE.md` | `APIModels.swift` not described in iOS modules section |
| **GAP-6** | LOW | `ARCHITECTURE.md` | `RootTabView` not described as primary navigation container |
| **GAP-9** | LOW | `ios/README.md` | `.xcodeproj` already committed but README instructs users to run `xcodegen generate` — ambiguous |
| **GAP-10** | LOW | `ios/README.md` | `AppTheme.swift` not referenced from design direction section |
| **GAP-11** | LOW | `ARCHITECTURE.md` | Static frontend (`app/static/index.html`) not mentioned — a third client is undocumented |

### 1.3 Freshness Assessment

| Area | Status | Notes |
|---|---|---|
| API endpoint list | ⚠️ Partial | README misses `POST /api/meals`; ARCHITECTURE.md is complete |
| Backend module descriptions | ✅ Accurate | All files in `app/` match ARCHITECTURE.md |
| SQLite schema | ✅ Accurate | `profile` and `meals` tables match `db.py` |
| iOS file list | ✅ Accurate | All listed files exist; `AppTheme.swift` not listed but exists |
| Request flows | ✅ Accurate | Bootstrap, Draft, Save, Dashboard flows match code |
| Data contracts | ⚠️ Partial | Backend section complete; iOS models section sparse |
| Static frontend | ⚠️ Undocumented | `app/static/index.html` mounted and functional but absent from ARCHITECTURE.md |
| Test suite | ⚠️ Undocumented | `tests/test_backend.py` exists; not mentioned anywhere |

---

## 2. Backend Audit

> **Source:** MVM-3 Backend Audit (task comment), MVM-11 Backend Gaps

### 2.1 Endpoint Inventory

| # | Path | Method | Request Schema | Response Schema | Status |
|---|---|---|---|---|---|
| 1 | `/` | GET | — | `FileResponse` (index.html) | ✅ Working |
| 2 | `/api/health` | GET | — | Ad-hoc dict | ✅ Working |
| 3 | `/api/profile` | GET | — | `Profile` | ✅ Working |
| 4 | `/api/profile` | PUT | `ProfileUpdate` (JSON) | `Profile` | ✅ Working |
| 5 | `/api/dashboard` | GET | `day` query param (optional) | `DashboardResponse` | ⚠️ Working — bad `day` → 500 |
| 6 | `/api/meals/analyze` | POST | Multipart: `meal_type`, `consumed_at`, `image` | `AnalyzeMealDraftResponse` | ✅ Working |
| 7 | `/api/meals` | POST | `SaveMealRequest` (JSON) | `AnalyzeMealResponse` | ✅ Working |

**Static mounts (not endpoints):**
- `/static` → `app/static/`
- `/uploads` → `app/uploads/` (publicly accessible — security concern, see SEC-06/07)

### 2.2 Pydantic Model Catalog

| Model | Key Fields | Notes |
|---|---|---|
| `MacroTotals` | `calories: int`, `protein_g: float`, `carbs_g: float`, `fat_g: float` | All default 0 |
| `FoodItem` | `name`, `estimated_portion`, `calories`, macros, `confidence: float (0–1)` | Per-item breakdown |
| `MealAnalysis` | `summary`, `items`, `totals`, `assumptions`, `source`, `is_food_image`, `rejection_reason` | Core analysis payload |
| `Profile` | name, age, weight_kg, height_cm, goal, calorie/macro targets, dietary_preference | Singleton profile |
| `ProfileUpdate` | Same fields as `Profile` — all required | PUT request body |
| `StoredMeal` | `id`, `meal_type`, `consumed_at`, `image_path`, `analysis` | Persisted meal |
| `DashboardResponse` | `date`, `profile`, `totals`, `meals`, `streaks`, `recommendations`, `remaining` | Full dashboard payload |
| `AnalyzeMealDraftResponse` | `meal_type`, `consumed_at`, `image_path`, `analysis` | Draft (not persisted) |
| `AnalyzeMealResponse` | `meal: StoredMeal`, `dashboard: DashboardResponse` | Save endpoint response |
| `SaveMealRequest` | `meal_type`, `consumed_at`, `image_path`, `analysis` | Save endpoint body |

**Note:** No SQLAlchemy models exist. The backend uses raw `sqlite3` — no ORM.

### 2.3 SQLite Database Schema

**Table: `profile`**

| Column | Type | Constraint |
|---|---|---|
| `id` | INTEGER | PRIMARY KEY, CHECK (id = 1) — enforces singleton |
| `data` | TEXT | NOT NULL — JSON blob of `Profile` |

**Table: `meals`**

| Column | Type | Constraint |
|---|---|---|
| `id` | INTEGER | PRIMARY KEY AUTOINCREMENT |
| `meal_type` | TEXT | NOT NULL |
| `consumed_at` | TEXT | NOT NULL — ISO 8601 string |
| `image_path` | TEXT | NOT NULL |
| `analysis` | TEXT | NOT NULL — JSON blob of `MealAnalysis` |

**Schema gaps:** No indexes on `consumed_at` — range queries table-scan. No migration framework. No ORM. Profile and analysis stored as JSON blobs rather than normalized columns.

### 2.4 CORS Configuration

```python
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],    # ⚠️ Fully open
    allow_credentials=True, # ⚠️ Wildcard + credentials is dangerous
    allow_methods=["*"],
    allow_headers=["*"],
)
```

**Flag (SEC-08 HIGH):** Starlette's `CORSMiddleware` reflects the request `Origin` when credentials are enabled, making `allow_origins=["*"]` behave as a permissive reflect-origin policy — any website can make credentialed requests.

### 2.5 Middleware Chain

Only one middleware registered: `CORSMiddleware`. No authentication, rate-limiting, request-logging, request-size limiting, or error-handling middleware.

### 2.6 External Dependencies

| Service | Package | Version | Usage |
|---|---|---|---|
| OpenAI API | `openai` | 1.107.0 | Multimodal analysis via `responses.create()`, model `gpt-4.1-mini` |

**Fallback behavior:** Three-tier fallback — no API key → demo data; API failure → fallback data; invalid JSON → fallback data. Non-food images rejected with `is_food_image: false`.

**Missing from `requirements.txt`:** `python-dotenv` (imported in `config.py` but not listed — fresh installs fail at runtime).

### 2.7 Backend Gap List

#### Input Validation Gaps

| Endpoint | Gap | Severity |
|---|---|---|
| `PUT /api/profile` | No range validation on `age`, `weight_kg`, `height_cm`, `calorie_target`, macro targets | MEDIUM |
| `GET /api/dashboard` | `date.fromisoformat(day)` unguarded — bad input → 500 instead of 400 | MEDIUM |
| `POST /api/meals/analyze` | No file size limit; no magic-byte content validation | CRITICAL / HIGH |
| `POST /api/meals` | `image_path` prefix check bypassable via `../`; no file existence check | HIGH |

#### Error Handling Gaps

| Gap | Location | Severity |
|---|---|---|
| No global exception handler | `app/main.py` | MEDIUM |
| `ValueError` from `get_meal()` → 500 instead of 404 | `db.py:123` | LOW |
| Exception message leaked to client | `main.py:137` — `detail=str(exc)` | HIGH |
| No try/catch around DB calls in save endpoint | `main.py` | MEDIUM |

#### Non-Food Rejection Gaps

| Gap | Severity |
|---|---|
| Demo mode always returns `is_food_image=True` — non-food not rejected | MEDIUM |
| Fallback mode on OpenAI failure also returns `is_food_image=True` | LOW |

#### Additional Backend Issues

| Issue | Location | Severity |
|---|---|---|
| No rate limiting on any endpoint | Global | MEDIUM |
| No upload size limit (`shutil.copyfileobj` unbounded) | `main.py:130` | CRITICAL |
| No API versioning (`/api/v1/`) | Global | LOW |
| `python-dotenv` missing from `requirements.txt` | `requirements.txt` | MEDIUM |
| `datetime.utcnow()` deprecated (Python 3.12+) | `main.py:126` | LOW |
| `@app.on_event("startup")` deprecated | `main.py:70` | LOW |
| No DB connection pooling | `db.py` | LOW |
| No `consumed_at` index on `meals` table | `db.py` | MEDIUM |
| Streak tolerance `0.12` hardcoded magic number | `db.py:159` | LOW |
| Health endpoint exposes `database_path` and `upload_dir` | `main.py:87` | MEDIUM |

---

## 3. iOS App Audit

> **Source:** MVM-4 — SwiftUI iOS App Audit

### 3.1 View Inventory

#### Top-Level Views (Screens)

| View | File | Purpose | Tab |
|---|---|---|---|
| `RootTabView` | `RootTabView.swift` | App shell — 3-tab container, global error alert | — |
| `DashboardView` | `DashboardView.swift` | Daily calorie/macro snapshot, streak, AI recommendations, meal timeline | Home |
| `LogMealView` | `LogMealView.swift` | Photo → analyze → draft review/edit → save | Log Meal |
| `ProfileView` | `ProfileView.swift` | Server URL + user profile/goal editing | Profile |

#### Private Sub-Views

| Sub-View | File | Purpose |
|---|---|---|
| `FloatingTabBar` | `RootTabView.swift` | Animated capsule tab bar replacing native UITabBar |
| `ProgressMetricCard` | `DashboardView.swift` | Macro progress bar with gradient |
| `StreakCard` | `DashboardView.swift` | Logging/on-target streak display |
| `MealCard` | `DashboardView.swift` | Stored meal card with `AsyncImage`, food items, macros |
| `GradientPrimaryButtonStyle` | `LogMealView.swift` | Save button style (orange gradient) |
| `PrimaryButtonStyle` | `ProfileView.swift` | Form save button style |

#### Reusable Components (AppTheme.swift)

| Component | Purpose |
|---|---|
| `WarmBackground` | Full-screen warm tri-color gradient with blurred overlays |
| `GlassCard` | Frosted glass card (white 78% opacity, 26pt radius, shadow) |
| `ScreenHeader` | Page-level header (eyebrow, large title, subtitle) |
| `SectionHeader` | Section heading (title + subtitle) |
| `MacroPill` | Tinted pill showing a macro label and value |
| `AppTheme` | All color tokens (enum namespace) |

### 3.2 View Model Inventory

**Single shared view model:** `AppViewModel` — `@MainActor final class`, `ObservableObject`

| Property | Type | Purpose |
|---|---|---|
| `dashboard` | `DashboardResponse?` | Current day's dashboard |
| `profile` | `Profile?` | Loaded user profile |
| `isLoading` | `Bool` | Global loading (bootstrap + profile save) |
| `isSubmittingMeal` | `Bool` | Meal analyze/save in-flight |
| `mealDraft` | `AnalyzeMealDraftResponse?` | AI-generated draft awaiting review |
| `errorMessage` | `String?` | Drives global alert in RootTabView |
| `serverURL` | `String` | Currently configured backend base URL |

| Method | Endpoint | Notes |
|---|---|---|
| `bootstrap()` | GET /api/profile + GET /api/dashboard | Called on init and after URL change |
| `analyzeMeal(imageData:mealType:consumedAt:)` | POST /api/meals/analyze | Multipart |
| `saveMealDraft(_:)` | POST /api/meals | Updates `dashboard`, clears `mealDraft` |
| `saveProfile(_:)` | PUT /api/profile | |
| `updateServerURL(_:)` | — | Normalizes, persists to UserDefaults, runs bootstrap |

### 3.3 State Coverage Matrix

| View | Empty | Loading | Error | Success | Offline |
|---|---|---|---|---|---|
| **RootTabView** | — | — | ✅ Global alert | ✅ Renders tabs | ❌ Missing |
| **DashboardView** | ⚠️ Partial | ❌ Missing | ⚠️ Global only | ✅ Populates | ❌ Missing |
| **LogMealView** | ✅ Placeholder | ✅ Inline spinners | ⚠️ Global only | ⚠️ No save confirmation | ❌ Missing |
| **ProfileView** | ⚠️ Hardcoded defaults | ❌ Missing | ⚠️ Global only | ❌ Missing | ❌ Missing |

**Key state gaps (High priority):**

| # | View | Missing State | Expected Behavior |
|---|---|---|---|
| S1 | DashboardView | Loading (initial) | ProgressView spinner or skeleton cards while `isLoading == true` |
| S2 | DashboardView | Empty (first launch) | Full-screen welcome state with "Log your first meal" CTA |
| S5 | LogMealView | Save confirmation | Toast "✅ Meal saved! Dashboard updated." for 3 seconds |
| S6 | LogMealView | Non-food rejection | Rejection card with `rejectionReason` and "Try a different photo" CTA |
| S10 | ProfileView | Loading guard | Disable Save button + show spinner during in-flight save |
| S11 | ProfileView | Save confirmation | Inline "✅ Profile saved" message fading after 3s |

### 3.4 Navigation Graph

```
MealVisionIOSApp (@main)
└── WindowGroup
    └── RootTabView  ← TabView (3 tabs, native TabBar hidden)
        │   FloatingTabBar (custom, overlaid via ZStack)
        ├── DashboardView (tab: .home)
        │   └── NavigationStack (nav bar hidden — no push nav used)
        ├── LogMealView (tab: .logMeal)
        │   └── NavigationStack (nav bar hidden — no push nav used)
        └── ProfileView (tab: .profile)
            └── NavigationStack (nav bar hidden — no push nav used)
```

**Finding:** Navigation is entirely tab-based. No `NavigationLink`, `.sheet`, or `.fullScreenCover` exists anywhere. No drill-down screens, no meal detail view, no date navigation.

### 3.5 Info.plist Review

| Key | Status | Notes |
|---|---|---|
| `NSPhotoLibraryUsageDescription` | ❌ Absent | **Not required** for PHPicker-only implementation; recommended as best practice |
| `NSCameraUsageDescription` | ❌ Absent | Not required — no `AVCaptureSession` used |
| `NSAppTransportSecurity` | ❌ **MISSING** | **CRITICAL (IOS-SEC-03)** — ATS blocks `http://` on physical device LAN connections |
| `CFBundleShortVersionString` | ✅ `1.0` | |
| `CFBundleIdentifier` | ⚠️ `com.deepaksharma.mealvision` | Personal prefix — needs org prefix for production |

**App icon:** `AppIcon.appiconset/Contents.json` images array is `[]` — no icon images; app shows placeholder icon (HIGH, blocks App Store/TestFlight).

### 3.6 iOS Findings Summary

| # | Finding | Severity |
|---|---|---|
| F2 | No `NSAppTransportSecurity` — ATS blocks `http://` on physical device | HIGH |
| F3 | App icon asset set is empty | HIGH |
| F4 | No loading indicator in DashboardView while `isLoading = true` | MEDIUM |
| F5 | ProfileView does not surface `isLoading` — double-submit possible | MEDIUM |
| F6 | No NavigationLink or drill-down — no meal detail view | MEDIUM |
| F7 | DashboardView has no date navigation — always shows today | MEDIUM |
| F8 | Non-food rejection has no dedicated UI state in LogMealView | MEDIUM |
| F9 | `FoodItem.id` computed from string concat — unstable identity | LOW |
| F11 | All colors hardcoded — no Dark Mode adaptation | LOW |

---

## 4. Legacy Static Frontend

> **Source:** MVM-5 — Legacy Static Frontend Audit

### 4.1 File Inventory

| File | Lines | Size | Role |
|---|---|---|---|
| `app/static/index.html` | 115 | ~6 KB | HTML skeleton — 5 sections |
| `app/static/styles.css` | 273 | ~6 KB | CSS custom properties, Grid, responsive |
| `app/static/app.js` | 196 | ~6 KB | Fetch calls, DOM rendering, form handlers |

**Technology:** Vanilla HTML5/CSS/JS — no framework, no build step, no external dependencies.

### 4.2 Critical Bug — Meal Logging Flow Broken

`app.js` calls `POST /api/meals/analyze` which returns `AnalyzeMealDraftResponse`, but reads the response as `AnalyzeMealResponse`:

```js
renderDashboard(result.dashboard);  // result.dashboard → undefined → TypeError
els.mealStatus.textContent = `Saved ${result.meal.meal_type}…`; // TypeError
```

**Consequence:** "Analyze Meal" button always crashes with `TypeError`. Meals are never saved. Images are written to `app/uploads/` but no DB record is ever created (phantom uploads).

### 4.3 Feature Coverage Matrix

| Feature | iOS App | Static Frontend |
|---|---|---|
| View daily calorie/macro totals | ✅ | ✅ |
| Edit profile | ✅ | ✅ |
| Upload meal image | ✅ Working | ⚠️ Broken (TypeError) |
| Review/edit meal draft | ✅ | ❌ Not implemented |
| Save meal to database | ✅ | ❌ Never called |
| Browse historical days | ❌ iOS gap | ✅ Date picker |
| API/OpenAI status display | ❌ | ✅ Health card |

### 4.4 Recommendation: Deprecate

**Verdict:** Retain as local development/debug utility; do not invest in fixes; exclude from any production deployment.

**Required actions:**
1. Add visible deprecation banner in `index.html`
2. Add comment in `app/main.py` near static mount noting this is legacy
3. Do **not** fix the broken meal logging flow
4. Track removal as a follow-up task before any production deployment

---

## 5. User Flow Verification

> **Source:** MVM-6 — User Flow End-to-End Trace

### 5.1 Connection Status Per Step

| Step | iOS View | ViewModel Method | Backend Endpoint | Connected? |
|---|---|---|---|---|
| Select photo | `LogMealView` — `PhotosPicker` | — | — | ✅ Yes |
| Analyze | `LogMealView` — Analyze button | `analyzeMeal()` | `POST /api/meals/analyze` | ✅ Yes |
| Review/edit | `LogMealView` — `analysisEditorCard` | `mealDraft` (read-only) | — | ✅ Yes |
| Save | `LogMealView` — Save button | `saveMealDraft()` | `POST /api/meals` | ✅ Yes |
| Dashboard refresh | `DashboardView` — reactive | `dashboard` assignment | Piggybacked on save | ✅ Yes |

**All five steps are implemented and connected. No completely broken links in the iOS flow.**

### 5.2 Broken Link List

| ID | Gap | Severity |
|---|---|---|
| F1 | MIME type hardcoded to `"image/jpeg"` — PNG data sent with wrong type | LOW |
| F2 | Non-food rejection surfaced as generic alert, no dedicated UI state | MEDIUM |
| F3 | Dashboard after save shows meal's date, not necessarily today | MEDIUM |
| F4 | `get_meal()` raises `ValueError` instead of `HTTPException(404)` | LOW |
| Static F | `app.js` reads `result.dashboard` / `result.meal` from wrong response type — broken | HIGH |

---

## 6. Security Findings

> **Sources:** MVM-20 (Backend), MVM-21 (iOS), MVM-10 (Privacy)

### 6.1 Backend Security Findings

| ID | Severity | Finding |
|---|---|---|
| **SEC-01** | **CRITICAL** | `python-multipart` 0.0.20: 6 CVEs → update to ≥ 0.0.31 |
| **SEC-02** | **CRITICAL** | `starlette` 0.47.3 (transitive): 7 CVEs including Range header DoS on StaticFiles |
| **SEC-03** | **CRITICAL** | `python-dotenv` missing from `requirements.txt` — fresh installs fail |
| **SEC-04** | **CRITICAL** | No file upload size limit — disk exhaustion DoS |
| **SEC-05** | HIGH | No file content-type/magic byte validation |
| **SEC-06** | HIGH | Stored XSS via non-image uploads served at `/uploads/` |
| **SEC-07** | HIGH | Path traversal in `image_path` — `/uploads/../../etc` passes prefix check |
| **SEC-08** | HIGH | CORS wildcard origin + `allow_credentials=True` |
| **SEC-09** | HIGH | Internal exception `str(exc)` exposed to API clients |
| **SEC-10** | MEDIUM | No authentication — all endpoints publicly accessible |
| **SEC-11** | MEDIUM | Frontend `innerHTML` with unsanitized API data — XSS |
| **SEC-12** | MEDIUM | Health endpoint exposes filesystem paths |
| **SEC-13** | MEDIUM | Unhandled `ValueError` on invalid dashboard date → 500 |
| **SEC-14** | MEDIUM | Profile fields accept negative/zero/absurd values |
| **SEC-15** | MEDIUM | No rate limiting — OpenAI cost amplification, DoS |
| **SEC-16** | LOW | No security response headers (CSP, X-Frame-Options, etc.) |
| **SEC-17** | LOW | `datetime.utcnow()` deprecated in Python 3.12+ |
| **SEC-18** | LOW | N+1 DB queries in streak calculation |
| **SEC-19** | LOW | User-controlled data logged without sanitization |
| **SEC-20** | LOW | No HTTPS enforcement or HSTS header |

### 6.2 iOS Security Findings

| ID | Severity | Finding |
|---|---|---|
| **IOS-SEC-09** | **CRITICAL** | EXIF metadata (GPS) never stripped from photos before upload |
| **IOS-SEC-03** | **CRITICAL** | No `NSAppTransportSecurity` — HTTP blocked on physical device |
| **IOS-SEC-04** | HIGH | Default URL scheme is HTTP — all data transmitted unencrypted |
| **IOS-SEC-06** | HIGH | API response payload logged via `print()` in production builds |
| **IOS-SEC-08** | HIGH | Server URL accepts arbitrary values — data sent to any URL |
| **IOS-SEC-14** | HIGH | No privacy policy, no data deletion, no consent — GDPR/CCPA non-compliant |
| **IOS-SEC-01** | MEDIUM | URLSession default cache stores API health data on disk |
| **IOS-SEC-05** | MEDIUM | No SSL certificate pinning |
| **IOS-SEC-07** | MEDIUM | No Keychain infrastructure for future auth tokens |
| **IOS-SEC-11** | MEDIUM | Internal server error details displayed directly to user |
| **IOS-SEC-13** | MEDIUM | No client-side validation on profile fields |
| **IOS-SEC-02** | LOW | Server URL stored in UserDefaults |
| **IOS-SEC-10** | LOW | In-memory photo data not explicitly zeroed |
| **IOS-SEC-12** | LOW | No request timeout customization |

### 6.3 Privacy Findings

| ID | Severity | Finding |
|---|---|---|
| **PRIV-01** | HIGH | EXIF GPS metadata flows iOS → backend → OpenAI without stripping |
| **PRIV-02** | HIGH | No privacy policy — App Store rejection guaranteed |
| **PRIV-03** | HIGH | No user data deletion mechanism — App Store + GDPR requirement |
| **PRIV-04** | MEDIUM | Image data sent to OpenAI without user disclosure or consent |
| **PRIV-05** | MEDIUM | Uploaded images publicly accessible at `/uploads/` with EXIF intact |
| **PRIV-06** | MEDIUM | Image transmitted over HTTP — visible to network observers |
| **PRIV-07** | LOW | No `NSPhotoLibraryUsageDescription` (not strictly required, recommended) |
| **PRIV-08** | LOW | No feedback when `loadTransferable` returns nil |

### 6.4 Remediation Priority

#### Immediate — before any deployment

1. Update `python-multipart` ≥ 0.0.31 (SEC-01)
2. Update `fastapi` to pull `starlette` ≥ 1.3.1 (SEC-02)
3. Add `python-dotenv` to `requirements.txt` (SEC-03)
4. Add file upload size limit — 10 MB max (SEC-04)
5. Add file extension allowlist (SEC-05, SEC-06)
6. Configure `NSAppTransportSecurity` in `Info.plist` (IOS-SEC-03)
7. Strip EXIF metadata on iOS before upload (IOS-SEC-09 / PRIV-01)
8. Replace `print()` with `#if DEBUG` logging (IOS-SEC-06)
9. Restrict CORS to known origins (SEC-08)
10. Remove filesystem paths from health endpoint (SEC-12)

#### Before internet/production exposure

11. Fix path traversal in `image_path` (SEC-07)
12. Sanitize error responses (SEC-09)
13. Add date parsing error handling (SEC-13)
14. Add profile field range validation (SEC-14)
15. Add rate limiting on `/api/meals/analyze` (SEC-15)
16. Create and host a privacy policy (PRIV-02)
17. Add data deletion endpoints and iOS UI (PRIV-03)
18. Add user disclosure for OpenAI data sharing (PRIV-04)

---

## 7. Missing Screens and Navigation Gaps

> **Source:** MVM-7 — Missing Screens and Incomplete Navigation

### 7.1 Screen Status

| Required Screen | Status | Priority |
|---|---|---|
| Dashboard — today's overview | ✅ Existing | — |
| Log Meal — analyze + save | ✅ Existing | — |
| Profile / Goals editing | ✅ Existing | — |
| Server URL configuration | ⚠️ Partial (embedded in ProfileView) | HIGH |
| Onboarding / First-run setup | ❌ Missing | HIGH |
| Historical dashboard date navigation | ❌ Missing | HIGH |
| Non-food image rejection UI state | ❌ Missing | HIGH |
| App icon | ❌ Missing | HIGH (App Store gate) |
| Dashboard loading skeleton/spinner | ❌ Missing | MEDIUM |
| Meal detail view | ❌ Missing | MEDIUM |
| Meal deletion | ❌ Missing | MEDIUM |
| Connectivity test in server config | ❌ Missing | MEDIUM |
| Saved meal editing | ❌ Missing | LOW |
| Notifications / reminders settings | ❌ Missing | LOW (V1.1) |

### 7.2 Navigation Path Gaps

| Gap | Severity |
|---|---|
| No path to historical data (backend + ViewModel support it; iOS UI does not) | HIGH |
| No path to non-food rejection recovery | HIGH |
| No first-run → server setup path | HIGH |
| No path to meal detail | MEDIUM |
| No meal deletion path | MEDIUM |
| Profile save has no double-submit guard | MEDIUM |
| No connectivity test in server config | MEDIUM |

---

## 8. Accessibility Compliance

> **Source:** MVM-9 — Accessibility Compliance Audit

### 8.1 Overall Rating: Non-Compliant

Zero accessibility modifiers exist anywhere in the codebase. All fonts use hardcoded point sizes — Dynamic Type non-functional.

### 8.2 Summary Statistics

| Category | Pass | Fail | Total |
|---|---|---|---|
| VoiceOver labels/hints | 0 | 10 | 10 |
| Dynamic Type | 0 | 1 (all fonts) | 1 |
| Color contrast (WCAG AA) | 12 | 6 | 18 |
| Tap targets (Apple HIG ≥ 44×44pt) | 4 | 3 | 7 |
| Image accessibility | 1 | 7 | 8 |
| Navigation accessibility | 3 | 3 | 6 |

### 8.3 Critical Accessibility Issues

| ID | Issue | Severity |
|---|---|---|
| NA-1 | Custom `FloatingTabBar` not accessible — VoiceOver users cannot navigate | Critical |
| DT | All fonts hardcoded — Dynamic Type non-functional | Critical |
| CC-1 | White on orangeLight badge: 1.75:1 contrast ratio (WCAG AA requires 4.5:1) | Critical |
| CC-3 | Orange eyebrow text on warm background: 2.88:1 (fails even large text threshold) | Critical |
| VO-2 | Meal photo `AsyncImage` has no `accessibilityLabel` | High |
| VO-3 | Macro progress bars not accessible via VoiceOver | High |

### 8.4 Color Contrast Failures

| Pairing | Ratio | Status | Where Used |
|---|---|---|---|
| White on orangeLight | 1.75:1 | ❌ FAIL | "Under" day status badge |
| Orange on warm background | 2.88:1 | ❌ FAIL | ScreenHeader eyebrow (all screens) |
| White on orange | 3.47:1 | ❌ FAIL | Button text (borderline) |
| White on green | 3.56:1 | ❌ FAIL | "On Track" badge at 12pt |

---

## 9. Offline and Network Resilience

> **Source:** MVM-12 — Offline and Network Failure Resilience Assessment

### 9.1 Current State

| Aspect | Status |
|---|---|
| iOS reachability monitoring | ❌ None |
| Custom request timeout configuration | ❌ All defaults (60s request / 7-day resource) |
| Retry logic | ❌ None |
| Local data persistence for offline | ❌ None (only `serverURL` in UserDefaults) |
| Offline queue mechanism | ❌ None |

### 9.2 Failure Scenarios

| Scenario | Current Behavior | Severity |
|---|---|---|
| App launch — no network | Generic alert; zeros on dashboard; no cached data | HIGH |
| Meal analysis — offline | Upload attempted, fails after timeout with generic alert | HIGH |
| Slow network — meal upload | No progress indicator; appears frozen | HIGH |
| Server unreachable | Generic alert; no guidance to check server URL | HIGH |

### 9.3 "Local-First" Claim

`ARCHITECTURE.md` states: *"Meal Vision is a local-first MVP."*

**Assessment: Inaccurate.** The app is entirely server-dependent. "Local-first" in this context means *locally-deployed*, not the architectural pattern. **Recommend updating `ARCHITECTURE.md`** to use "locally-deployed" or "local-development."

### 9.4 Remediation Priority

| Priority | Recommendation | Effort |
|---|---|---|
| P0 | Add `NWPathMonitor` + `isOffline` published property + offline banner | Small |
| P0 | Cache last successful `DashboardResponse` and `Profile` to disk | Small |
| P1 | Configure custom `URLSessionConfiguration` (30s request, 300s resource) | Small |
| P1 | Persist active `mealDraft` to disk — survives app termination | Small |
| P2 | Add automatic retry with exponential backoff for GET requests | Medium |
| P3 | Add upload progress tracking for meal image upload | Medium |

---

## 10. Cross-Reference Index

### Terminology Consistency

| Term | Canonical Usage |
|---|---|
| `AnalyzeMealDraftResponse` | Response from `POST /api/meals/analyze` (draft, not saved) |
| `AnalyzeMealResponse` | Response from `POST /api/meals` (includes `meal` + `dashboard`) |
| `SaveMealRequest` | Request body for `POST /api/meals` |
| `MealAnalysis` | Core analysis payload — shared between draft and saved meals |
| `DashboardResponse` | Full dashboard payload (date, profile, totals, meals, streaks, recommendations, remaining) |
| PHPicker | iOS photo selection API (`PhotosPicker` / `PHPickerViewController`) — no photo library permission required |
| "local-first" | Used inaccurately in ARCHITECTURE.md — should read "locally-deployed" |

### Issues by Severity Across All Audits

#### Critical (Must Fix Before Any Deployment)

| ID | Finding | Source |
|---|---|---|
| SEC-01 | `python-multipart` 6 CVEs | MVM-20 |
| SEC-02 | `starlette` 7 CVEs | MVM-20 |
| SEC-03 | `python-dotenv` missing from `requirements.txt` | MVM-20, MVM-11 |
| SEC-04 | No file upload size limit | MVM-20 |
| IOS-SEC-09 / PRIV-01 | EXIF/GPS metadata never stripped | MVM-21, MVM-10 |
| IOS-SEC-03 | No `NSAppTransportSecurity` | MVM-21, MVM-4 |

### Feeds Into

| Task | How This Document Feeds In |
|---|---|
| **MVM-30** — Draft updated README.md | GAP-1, GAP-2, GAP-3 and documentation discrepancies (Section 1) |
| **MVM-31** — Draft updated ARCHITECTURE.md | GAP-4 through GAP-11, "local-first" correction, static frontend docs |
| **MVM-32** — Final review and approval | This is the primary review artifact |
| **MVM-23** — Sequenced backend implementation backlog | Sections 2.7 and 6.1 |
| **MVM-25** — Security remediation backlog | Section 6 (all security findings) |

---

*This document was compiled by an AI agent (@documentation-agent / OpenHands) on behalf of the documentation role. All findings reference their originating audit source documents. Severity classifications are consistent with those in the individual source documents.*
