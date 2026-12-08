# Test Report

## Latest verification

| ID | Module | Objective | Actual result | Status |
|---|---|---|---|---|
| PY-01 | Backend syntax | Compile the backend Python sources | `python -m compileall -q backend`: passed | PASS |
| FL-01 | Flutter analysis | Analyze the Flutter project | `flutter analyze`: no issues found | PASS |
| FL-02 | Flutter tests | Run the Flutter test suite | All 4 tests passed | PASS |
| FL-03 | Release build | Build the web release after final source edits | `flutter build web --release`: succeeded | PASS |
| API-01 | Backend availability | Request Flask root on port 5000 | HTTP 200; process remained running | PASS |
| WEB-01 | Frontend availability | Request release frontend on port 8080 | HTTP 200 after release build | PASS |
| API-02 | Login CORS | Preflight `/api/login` from `http://127.0.0.1:8080` | HTTP 200 with matching allowed origin | PASS |
| AUTH-01 | Patient UI registration/login/logout | Exercise auth through release UI | Registration HTTP 201; login/logout HTTP 200 | PASS |
| AUTH-02 | Admin UI login/dashboard | Login with temporary admin fixture | Dashboard loaded; dashboard request HTTP 200 | PASS |
| QUEUE-01 | Admin queue UI | Open queue management and inspect the QA token | Hospital/queue requests HTTP 200; token displayed | PASS |
| QUEUE-02 | Admin queue UI actions | Change priority/status using UI buttons | Not confirmed through UI | NOT TESTED |
| ANALYTICS-01 | Analytics UI | Open reports and analytics | Analytics request HTTP 200; report page rendered | PASS |
| ANALYTICS-02 | CSV export endpoint | Click export control and inspect response | Export endpoint HTTP 200; integration API test verified CSV type/header | PASS |
| ANALYTICS-03 | Browser download | Confirm file saved by browser | Playwright download event not observed | NOT TESTED |
| API-03 | Booking/queue integration | Booking, duplicate protection, queue transitions | Real booking, duplicate rejection and status transitions passed in integration run | PASS |
| API-04 | Demo booking | Book at two independent demo hospitals | Departments/doctors and separate tokens returned | PASS |
| API-05 | Predictions/analytics | Exercise predictions, dashboard, analytics and export APIs | Requests passed; CSV response checked | PASS |
| MAP-01 | Search/map | Search Bengaluru and exercise map controls | Search/discovery succeeded; map/markers rendered and controls exercised | PASS |
| MAP-02 | Granted GPS | Test successful location permission and device accuracy | Browser permission was denied; granted/device behavior unavailable | NOT TESTED |
| DB-01 | QA cleanup | Remove only disposable test fixtures | Exact QA rows removed; foreign-key check passed | PASS |
| PY-02 | Pylance workspace scan | Inspect current Python diagnostics | 234 diagnostics: 198 errors and 36 hints; breakdown below | NEEDS REVIEW |

Temporary QA users, sessions, hospital, department, doctor, patient and queue
token were removed by verified identifiers. Other database records and the
existing demo-hospital data were left untouched. The active database passed
`PRAGMA foreign_key_check`.

## Pylance diagnostics

The current workspace scan reports 198 errors and 36 hints across seven files:

- Active `backend/app.py`: 52 `reportCallIssue` errors, each stating that a
  SQLAlchemy model constructor has no named keyword parameter. Flask-SQLAlchemy
  uses a dynamic declarative constructor; these diagnostics are static
  signature gaps, not Python syntax failures. The 14 unused-result hints in
  this file were fixed without disabling diagnostics; it now has no hints.
- Five retained `app_before_*.py` snapshots: 145 errors and 32 hints combined.
  They are Git-ignored but still analyzed. They remain present and were not
  deleted or excluded from analysis.
- Generated `frontend/ios/Flutter/ephemeral/flutter_lldb_helper.py`: one
  missing-import error and four hints. This generated iOS helper is not used by
  the web release.

No Python syntax errors were found by `compileall`. Flutter analysis reported
no issues. Pylance findings above remain visible; no global diagnostics were
disabled.

## Additional integration and UI checks

- Patient profiles; department and doctor selection; two real queue tokens;
  duplicate-booking protection; priority updates; and queue transitions through
  In Progress and Completed were exercised in the API integration run.
- AI waiting-time prediction and symptom-to-department recommendation APIs
  returned successfully.
- Admin dashboard, analytics and CSV export APIs returned successfully.
- Two separate demo hospitals each exposed departments/doctors and produced a
  token; the patient's demo-token list returned both.
- Nearby discovery and manual Bengaluru search returned HTTP 200. The map
  rendered OpenStreetMap tiles and hospital markers; zoom, recenter, fit-all,
  reset and pan/scroll were exercised.
- Browser geolocation permission was denied by the integrated browser; the app
  displayed its location-access prompt. Successful GPS permission was not
  tested.
- Analytics CSV export returned HTTP 200 and the integration API test checked
  the response type and report header. The browser's local-file download event
  was not observed.

## Remaining limitations

- Granted GPS permission, real-device location accuracy, multi-city search and
  broader mobile visual checks remain untested.
- The running Flask process was intentionally not stopped or restarted. Source
  syntax was checked, but the currently running process may not have loaded the
  latest backend source edits; runtime requests prove the running instance, not
  that every source edit is active in memory.
- External hospital discovery depends on network access and a valid Geoapify
  key.
- Demo appointments are simulations, not real hospital appointments. The ML
  dataset is synthetic and is not clinically validated.
