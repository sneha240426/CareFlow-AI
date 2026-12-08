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
| QUEUE-02 | Admin queue UI actions | Change priority and advance queue status | Priority, start-consultation, and completion actions each returned HTTP 200; UI showed updated state | PASS |
| ANALYTICS-01 | Analytics UI | Open reports and analytics | Analytics request HTTP 200; report page rendered | PASS |
| ANALYTICS-02 | CSV export endpoint | Click export control and inspect response | UI request HTTP 200; isolated admin check confirmed `text/csv`, UTF-8 BOM, CSV rows and filename header | PASS |
| ANALYTICS-03 | Browser download | Confirm file saved by browser | Playwright download event not observed | NOT TESTED |
| API-03 | Booking/queue integration | Booking, duplicate protection, queue transitions | Real booking, duplicate rejection and status transitions passed in integration run | PASS |
| API-04 | Demo booking | Book at two independent demo hospitals on restarted backend | Two hospitals enabled; department/doctor lists returned; bookings HTTP 201; duplicate HTTP 409; token list contained both | PASS |
| API-05 | Predictions/analytics | Exercise predictions, dashboard, analytics and export APIs | Requests passed; CSV response checked | PASS |
| MAP-01 | Search/map | Search two cities and exercise map controls | Bengaluru returned 5 locations; Hyderabad returned 4; map/markers and controls previously exercised | PASS |
| MAP-02 | Granted GPS | Test successful location permission and device accuracy | Browser permission was denied; granted/device behavior unavailable | NOT TESTED |
| DB-01 | QA cleanup | Remove only disposable test fixtures | Exact QA rows removed; foreign-key check passed | PASS |
| DB-02 | Recovery checkpoint | Preserve source and database before QA cleanup | SQLite backup API checkpoint created and integrity check passed | PASS |
| PY-02 | Pylance workspace scan | Inspect current Python diagnostics | No diagnostics after preserving historical backups and generated helper outside the active workspace | PASS |
| REPO-01 | Git safety | Scan worktree/history and check ignore rules | No actionable credential/private-data matches; databases, exports, environments and backups excluded | PASS |

Temporary QA users, sessions, hospital, department, doctor, patient profiles,
queue tokens and two demo hospitals were removed by exact identifiers. The
pre-existing demo hospital and its token were preserved. The active database
passed `PRAGMA foreign_key_check` and `PRAGMA quick_check`.

## Pylance diagnostics

The initial workspace scan reported 146 errors and 36 hints, all from five
historical `app_before_*.py` snapshots and the generated iOS LLDB helper. Those
exact files, all other in-workspace source backups and the temporary
integration helper were preserved outside the workspace. A new
`workspace/diagnostic` scan returned no items; no diagnostics were suppressed.

Python `compileall` and Flutter analysis passed; the four Flutter tests passed
in the preceding verification run. Historical backups were not edited.

## Additional integration and UI checks

- Patient profiles; department and doctor selection; real queue booking;
  duplicate-booking protection; and queue transitions through In Progress and
  Completed were exercised. Admin UI buttons successfully changed priority,
  started consultation, and completed the QA token.
- AI waiting-time prediction and symptom-to-department recommendation APIs
  returned successfully.
- Admin dashboard, analytics and CSV export APIs returned successfully.
- Two newly created demo hospitals each exposed departments/doctors and
  produced a token; the duplicate booking was rejected with HTTP 409 and the
  patient's demo-token list returned both. Only synthetic QA locations were
  used.
- Location search returned results for Bengaluru and Hyderabad. Nearby
  discovery and manual Bengaluru search returned HTTP 200. The map
  rendered OpenStreetMap tiles and hospital markers; zoom, recenter, fit-all,
  reset and pan/scroll were exercised.
- Browser geolocation permission was denied by the integrated browser; the app
  displayed its location-access prompt. Successful GPS permission was not
  tested.
- Analytics CSV export returned HTTP 200. Its response was decoded with
  UTF-8-BOM handling and checked for `text/csv`, the report header, rows and
  attachment filename. The browser's local-file download event was not
  observed.
- Post-build checks confirmed the Flask and frontend local roots returned
  HTTP 200.

## Remaining limitations

- Successful GPS permission, real-device location accuracy and broader mobile
  visual checks remain untested.
- The browser download event was not observed even though the export endpoint
  and CSV response were verified.
- External hospital discovery depends on network access and a valid Geoapify
  key.
- Demo appointments are simulations, not real hospital appointments. The ML
  dataset is synthetic and is not clinically validated.
