# CareFlow AI

CareFlow AI is a Flutter Web and Flask project for discovering nearby hospitals, registering connected hospitals, managing digital queues, estimating waiting times, and providing an isolated college-demonstration booking workflow.

> This is a college demonstration application, not a clinically validated or production-ready healthcare platform.

## Problem and objectives

Healthcare visitors often need to identify a suitable hospital, department and expected wait. CareFlow AI combines device/GPS discovery, hospital/provider matching, queue management, synthetic machine-learning estimates and role-based administration. The project also provides demo booking for dynamically discovered hospitals without representing external facilities as real CareFlow partners.

## Features

- Patient registration/login, profile and session protection
- Actual browser/device GPS discovery and manual location search
- Geoapify/OpenStreetMap hospital discovery, radius and distance sorting
- Connected-hospital booking for approved hospital records
- Explicit isolated demo booking for external/discovered hospitals
- Synthetic demo departments, doctors and queue tokens
- My Tokens combines connected and demo histories with independent API errors
  and five-second automatic refresh
- Department recommendation and queue tracking
- Random Forest waiting-time estimates with rule-based fallback
- Hospital admin dashboard, departments, doctors, queues and analytics
- CSV export, release startup scripts and SQLite backup guidance

## Demo Booking Mode

When a discovered hospital is not registered and approved in CareFlow AI, it remains external. Patients may explicitly enter **Demo Booking Mode**. The backend creates isolated `demo_hospitals`, `demo_departments`, `demo_doctors` and `demo_queue_tokens` records keyed by the Geoapify provider identifier. Demo records are not included in real hospital analytics or real queue tables.

Persistent notice: “College Demonstration — This is a simulated booking. No actual hospital appointment has been scheduled.”

The patient token page displays connected and demo tokens together and labels
demo entries **DEMO BOOKING — NOT A REAL APPOINTMENT**. Demo queue positions
and estimates use only the selected demo hospital's active queue.

## Technology

- Flutter Web and Dart
- Flask, Flask-SQLAlchemy and Flask-CORS
- SQLite
- Python, scikit-learn, Joblib and NumPy
- Geoapify, OpenStreetMap and Geolocator
- FL Chart

## Structure

```text
CareFlow AI project/
  backend/
    app.py
    models.py
    ml/
    instance/
  frontend/
    lib/
    test/
  docs/
  scripts/
  AGENT_PROGRESS.md
  FINAL_COMPLETION_REPORT.md
```

## Requirements

- Windows
- Python 3.12 recommended
- Flutter 3.50 SDK or compatible
- Internet access for Geoapify and map tiles
- Geoapify API key

## Environment setup

Copy `backend/.env.example` to `backend/.env` and set the local key:

```text
GEOAPIFY_API_KEY=your_geoapify_api_key_here
```

Never commit `backend/.env`.

## Backend setup

```powershell
cd "C:\project\CareFlow AI project\backend"
.\venv\Scripts\python.exe -m pip install -r requirements.txt
.\venv\Scripts\python.exe app.py
```

Health endpoint: `http://127.0.0.1:5000/`

Database models are initialized with `db.create_all()`. Existing SQLite data is
not deleted or reset. The local SQLite database is Git-ignored; create an
SQLite backup before making database changes and never commit patient records.

## Frontend setup

```powershell
cd "C:\project\CareFlow AI project\frontend"
flutter pub get
flutter run -d web-server --web-hostname 127.0.0.1 --web-port 8080
```

Release build:

```powershell
cd "C:\project\CareFlow AI project\frontend"
flutter build web --release --dart-define=CAREFLOW_API_BASE_URL=http://127.0.0.1:5000
python -m http.server 8080 --bind 127.0.0.1
```

The scripts accept an optional API URL for hosted deployments:

```powershell
.\scripts\build-release.ps1 "https://api.example.com"
.\scripts\start-frontend.ps1 "https://api.example.com"
```

Set backend `CORS_ORIGINS` to the exact deployed frontend origin(s), comma
separated; do not use a public wildcard. Localhost and 127.0.0.1 development
origins with ports are allowed by the local CORS policy.

## Future online hosting (not deployed)

No hosting service has been created or configured for this project. For a
no-cost demonstration, the Flutter web output in `frontend/build/web` can be
served as a static site on [GitHub Pages](https://docs.github.com/en/pages/getting-started-with-github-pages/what-is-github-pages)
or [Cloudflare Pages](https://developers.cloudflare.com/pages/). Static hosting
does not run Flask; configure the frontend build with the HTTPS backend URL
using `scripts\build-release.ps1`, and allow only the deployed frontend origin
in the backend's `CORS_ORIGINS`. GitHub Pages project sites use a repository
path, so set Flutter's base href to match that path.

For a Python Flask demonstration backend, [Render's free web service](https://render.com/docs/free)
is an option, but it can spin down after 15 minutes without traffic and take
about a minute to start again. Free services have an ephemeral filesystem, so
SQLite changes can be lost on restart, redeploy or spin-down. Render's free
PostgreSQL instances expire after 30 days. These limits make that setup
unsuitable for persistent patient records.

A separate free PostgreSQL option is [Supabase Free](https://supabase.com/pricing):
the reviewed plan lists a 500 MB database limit, pauses projects after one week
of inactivity, and allows up to two active projects. This project has not been
migrated or validated against hosted PostgreSQL; a compatible driver, schema
migrations, backups and security review would be required first.

Free-plan quotas and terms can change; confirm them before use. This project
has not been publicly deployed, and no paid service has been purchased.

## Startup scripts

- `scripts\start-backend.ps1`
- `scripts\start-frontend.ps1`
- `scripts\build-release.ps1`
- `scripts\start-release.ps1`
- `scripts\start-demo.ps1`

The demo script checks whether ports 5000 and 8080 are occupied and does not terminate unrelated services.

## Admin account

Create or inspect administrator accounts through the provided backend scripts. Demonstration credentials must be changed before real deployment. Do not expose credentials in documentation or source.

## API summary

The authoritative route list is in `docs/API_DOCUMENTATION.md`. Major routes include:

- `GET /api/nearby-hospitals`
- `GET /api/search-location`
- `GET /api/hospitals`
- `POST /api/hospitals/register`
- `POST /api/register`
- `POST /api/login`
- `POST /api/queue`
- `GET /api/queue/my-tokens`
- `POST /api/demo/hospital/enable`
- `GET /api/demo/departments/<hospital_id>`
- `GET /api/demo/doctors/<department_id>`
- `POST /api/demo/queue`
- `GET /api/demo/queue/my-tokens`
- `GET /api/admin/dashboard`
- `GET /api/admin/analytics`

All protected routes require `Authorization: Bearer <token>`.

## Machine learning

The existing model is a Random Forest Regressor trained on 10,000 synthetic records: 8,000 training and 2,000 test records.

- MAE: 9.1246 minutes
- RMSE: 13.0478 minutes
- R-squared: 0.995156

MAE is average absolute wait-time error. RMSE emphasizes larger errors. R-squared measures variance explained by the synthetic regression model, not classification accuracy or clinical validity.

The trained Joblib model is included. To reproduce training, generate the
synthetic dataset and train the model from the backend directory:

```powershell
.\venv\Scripts\python.exe ml\generate_dataset.py
.\venv\Scripts\python.exe ml\train_model.py
```

The generated training CSV is local-only and Git-ignored.

## Testing

```powershell
cd "C:\project\CareFlow AI project\backend"
.\venv\Scripts\python.exe -m compileall -q .
cd "..\frontend"
flutter analyze
flutter test
flutter build web --release
```

Browser automation and actual GPS permission behavior require manual verification in a browser.
