> **⚠️ DRAFT — PROPOSED UPDATE**
> This is a proposed update to README.md produced by the documentation audit (MVM-30). It reflects findings from the Phase 0/1 comprehensive audit ([MVM-27 — Comprehensive Audit Report](AUDIT_REPORT.md)). It is not a final merge — it requires review and approval before replacing the current README.

---

# Meal Vision MVP

Meal Vision is a locally-deployed MVP for photo-based meal logging. Users select a meal photo in the native iOS app; the backend analyzes it with an OpenAI multimodal model, estimates calories and macros, stores the result in SQLite, and recommends what to eat next based on the user's daily goals.

**Current status:** The core user flow is **functional for single-user local development**. The project is **not production-ready and not App Store-ready**. A significant number of security, privacy, and UX gaps were identified in the Phase 0/1 audit and are tracked in the implementation backlogs below.

## Clients

| Client | Description | Status |
|---|---|---|
| **iOS app** (SwiftUI) | Primary frontend — photo capture, analysis review, dashboard, profile | ✅ Functional |
| **Legacy static frontend** (`app/static/`) | Browser-based HTML/CSS/JS client served at `/` | ⚠️ Partially broken — meal logging throws `TypeError` on every submit |

## Architecture overview

```
iOS App (SwiftUI)  ──HTTP──▶  FastAPI Backend (Python/Uvicorn)
                                    ├──▶ SQLite  (profile, meals)
                                    ├──▶ OpenAI API  (multimodal analysis)
                                    └──▶ Disk  (app/uploads/)

Browser (any)       ──HTTP──▶  Static Frontend (app/static/)  [legacy, dev-only]
```

See [ARCHITECTURE.md](ARCHITECTURE.md) for the full module breakdown, request flows, data contracts, and known architectural trade-offs.

## Features

### Implemented and working

- **Photo-based meal analysis** — select a photo in the iOS app; the backend analyzes it via OpenAI (`gpt-4.1-mini`) and returns estimated calories and macros per food item
- **Demo fallback** — when `OPENAI_API_KEY` is not set, a realistic demo analysis is returned so the rest of the product can be exercised without an API key
- **Non-food rejection** — images not recognized as food are flagged with `is_food_image: false`; demo and fallback modes do not currently enforce this (see Known Issues)
- **Meal save and dashboard** — confirmed meals are saved to SQLite; the dashboard returns totals, streaks, and remaining macro targets for the day
- **Streak tracking** — consecutive logging and on-target days are tracked and surfaced in the dashboard
- **Profile management** — user name, age, weight, height, goal, and calorie/macro targets are persisted as a singleton profile
- **AI recommendations** — personalized meal suggestions are generated based on remaining daily macros
- **Backend test suite** — `tests/test_backend.py` covers the core API endpoints; run with `pytest`

### Planned / not yet implemented

- **Onboarding flow** — no first-run or server setup screen; users must know to configure the server URL manually in the Profile tab
- **Historical date navigation** — the backend supports any date via `?day=YYYY-MM-DD` but the iOS UI always shows today with no date picker
- **Meal detail view** — tapping a meal card shows no detail screen
- **Meal deletion** — no delete endpoint exists on the backend or in the iOS UI
- **Offline support** — all operations require a live server connection; no local cache, retry logic, or offline indicators
- **Non-food rejection UI** — iOS shows a generic alert when analysis returns `is_food_image: false` instead of a dedicated recovery screen
- **Dashboard loading skeleton** — no spinner or skeleton appears while the dashboard loads on first launch
- **Save confirmation** — saving a meal shows no success feedback in the iOS UI
- **App icon** — the Xcode asset catalog `AppIcon` is empty; required for App Store submission
- **Accessibility** — zero accessibility modifiers exist in the codebase; Dynamic Type is not implemented; several color contrasts fail WCAG AA
- **HTTPS** — all traffic is over plain HTTP (blocked on physical iOS devices without ATS exception; see Known Issues)
- **Privacy policy and data deletion** — required for App Store submission and GDPR/CCPA compliance (see Known Issues)

## Setup (backend)

### Prerequisites

- Python 3.11+
- `uvicorn` (installed via `requirements.txt`)
- An OpenAI API key (optional — the app works with demo data without one)

### Steps

```bash
# 1. Create and activate a virtual environment
python3 -m venv .venv
source .venv/bin/activate   # Windows: .venv\Scripts\activate

# 2. Install dependencies
pip install -r requirements.txt

# 3. Configure environment
cp .env.example .env
# Edit .env and set OPENAI_API_KEY if you want real AI analysis (optional)

# 4. Start the backend
uvicorn app.main:app --reload
```

The backend starts at `http://127.0.0.1:8000`. Swagger UI is at `http://127.0.0.1:8000/docs`.

> **⚠️ Known setup issue:** `python-dotenv` is imported by `app/config.py` but is missing from `requirements.txt`. If you see `ModuleNotFoundError: No module named 'dotenv'` on a fresh install, run `pip install python-dotenv` manually. This is tracked as SEC-03 / BE-01 in the security remediation backlog.

### iOS setup

See [ios/README.md](ios/README.md) for Xcode project setup, build instructions, and how to point the app at a backend running on your local network.

## Running tests

```bash
# From the repository root, with the virtual environment active:
pytest tests/test_backend.py -v
```

The test suite covers the core API endpoints. It requires no API key — tests use the demo fallback mode.

## API endpoints

| Method | Path | Description |
|---|---|---|
| `GET` | `/api/health` | Health check — returns backend status and OpenAI config |
| `GET` | `/api/profile` | Fetch the user profile |
| `PUT` | `/api/profile` | Update the user profile |
| `POST` | `/api/meals/analyze` | Upload a meal image and return an editable AI-generated draft |
| `POST` | `/api/meals` | Save a confirmed meal draft to the database |
| `GET` | `/api/dashboard?day=YYYY-MM-DD` | Fetch the dashboard for a given day (defaults to today) |

Full request/response schemas are documented in [ARCHITECTURE.md](ARCHITECTURE.md) and in the Swagger UI at `/docs`.

## Known issues

The following critical and high-severity issues were identified in the Phase 0/1 audit. They are tracked in the linked backlogs and must be resolved before any deployment.

### Deployment blockers

| ID | Severity | Issue |
|---|---|---|
| SEC-01 / BE-01 | **Critical** | `python-multipart 0.0.20` has 6 known CVEs (path traversal, DoS, HTTP smuggling) — update to ≥0.0.31 |
| SEC-02 / BE-01 | **Critical** | `starlette 0.47.3` (transitive via FastAPI) has 7 known CVEs including Range header DoS |
| SEC-03 / BE-01 | **Critical** | `python-dotenv` imported but missing from `requirements.txt` — fresh installs fail at runtime |
| SEC-04 / BE-04 | **Critical** | No file upload size limit — enables disk exhaustion DoS |
| IOS-SEC-09 / SR-01 | **Critical** | EXIF metadata (including GPS coordinates) is never stripped from photos before upload — flows to backend, disk, and OpenAI |
| IOS-SEC-03 / SR-02 | **Critical** | No `NSAppTransportSecurity` configuration in `Info.plist` — HTTP connections are blocked on physical iOS devices |
| PRIV-02 / SR-06 | **High** | No privacy policy — App Store submission will be rejected |
| PRIV-03 / SR-06 | **High** | No user data deletion mechanism — required by GDPR Art. 17 and App Store guidelines |

### Other notable issues

| ID | Severity | Issue |
|---|---|---|
| SEC-05/06 / BE-05 | High | No file type or magic-byte validation — any file type accepted; non-image files served at `/uploads/` enabling stored XSS |
| SEC-07 / BE-06 | High | `image_path` path traversal — prefix check bypassable via `../` |
| SEC-08 / BE-03 | High | CORS configured with wildcard origin + `allow_credentials=True` |
| SEC-09 / BE-02 | High | Raw Python exception messages (`str(exc)`) returned to API clients |
| Legacy frontend | High | Meal logging is permanently broken — `POST /api/meals` is never called and `POST /api/meals/analyze` response is misread, causing `TypeError` on every analysis attempt |
| GAP-1 (fixed here) | High | Broken absolute local path link to `ios/README.md` in original README (now corrected to relative path) |
| MVM-7 nav gaps | High | No first-run onboarding path; no historical date navigation in iOS app; no non-food rejection UI |
| Accessibility | Medium | Zero accessibility modifiers; Dynamic Type not implemented; multiple color contrast WCAG AA failures |

## Key documents

| Document | Description |
|---|---|
| [ARCHITECTURE.md](ARCHITECTURE.md) | System architecture, modules, request flows, data contracts |
| [ios/README.md](ios/README.md) | iOS app setup, build instructions, screen inventory |
| [AUDIT_REPORT.md](AUDIT_REPORT.md) | Comprehensive Phase 0/1 audit report (all findings, cross-references) |
| [MVM-23 Backend Implementation Backlog](https://paca.app) | Sequenced 21-task backend implementation plan (Tiers 1–7) |
| [MVM-25 Security Remediation Backlog](https://paca.app) | Prioritized 32-task security remediation plan (Critical → Low) |

## Behavior notes

- Portion estimation from a single image is inherently approximate. The MVP surfaces estimates — it does not claim medical-grade accuracy.
- The current version stores one default user profile in SQLite to keep local development simple. Multi-user support is out of scope for the MVP.
- "Local-first" in the context of this project means *locally-deployed* — the app requires a live server connection for all operations. There is no offline data layer.

## Contributing

This repository is under active audit and planning. No code changes should be merged without PM review. Implementation follows the backlogs defined in MVM-23 (backend) and MVM-25 (security remediation).

Before submitting a change:
1. Verify the change corresponds to a backlog task (BE-xx or SR-xx).
2. Run `pytest tests/test_backend.py` and confirm all tests pass.
3. Open a PR referencing the Paca task number in the title.

---

*This README draft was produced by an AI agent (@documentation-agent) as part of MVM-30. It reflects the state of the repository as of the Phase 0/1 audit (2026-07-16). See the [Comprehensive Audit Report](AUDIT_REPORT.md) for full findings.*
