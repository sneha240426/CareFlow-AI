# API Documentation

Base URL: `http://127.0.0.1:5000`

Protected endpoints require:

```http
Authorization: Bearer <session-token>
Content-Type: application/json
```

## Location and discovery

| Method | Endpoint | Auth | Purpose |
|---|---|---|---|
| GET | `/` | No | Backend health |
| GET | `/api/search-location?query=<text>` | No | Geoapify location autocomplete |
| GET | `/api/nearby-hospitals?lat=<>&lon=<>&radius=<5|10|15|25>` | No | Discover and classify hospitals |

Nearby response includes `place_id`, name, address, phone, latitude, longitude, distance and `booking_status`.

## Accounts

| Method | Endpoint | Purpose |
|---|---|---|
| POST | `/api/register` | Register patient |
| POST | `/api/login` | Create bearer session |
| POST | `/api/logout` | Revoke bearer session |
| GET | `/api/me` | Current user |

## Real connected booking

| Method | Endpoint | Auth | Purpose |
|---|---|---|---|
| GET | `/api/hospitals` | No | Approved connected hospitals |
| POST | `/api/hospitals/register` | Admin | Register hospital by place ID |
| GET | `/api/departments/<hospital_id>` | Patient | Active departments |
| GET | `/api/departments/<department_id>/doctors` | Patient | Available doctors |
| POST | `/api/queue` | Patient | Create real queue token |
| GET | `/api/queue/my-tokens` | Patient | Patient token history |

## Demo booking

| Method | Endpoint | Auth | Purpose |
|---|---|---|---|
| POST | `/api/demo/hospital/enable` | Patient | Create isolated demo hospital after explicit confirmation |
| GET | `/api/demo/departments/<hospital_id>` | Patient | Synthetic departments |
| GET | `/api/demo/doctors/<department_id>` | Patient | Synthetic doctors |
| POST | `/api/demo/queue` | Patient | Create isolated demo token |
| GET | `/api/demo/queue/my-tokens` | Patient | Demo token history |

Demo token responses include `patients_ahead`, `estimated_wait_minutes`,
`prediction_method`, `consultation_duration_minutes` and `demo: true`.
Positions are calculated from active tokens at the same demo hospital only.
Wait estimates use configured demo-doctor consultation durations with the
Random Forest predictor and its rule-based fallback. Demo tokens remain in
separate tables and are excluded from connected-hospital analytics. Historical
tokens have null queue-position and wait-estimate fields. An active token with
no patients ahead has a zero wait and may have a null duration field.

Demo enable request:

```json
{
  "confirmed": true,
  "place_id": "stable-provider-id",
  "name": "Discovered Hospital",
  "address": "Address",
  "latitude": 13.0827,
  "longitude": 80.2707
}
```

Demo queue request:

```json
{
  "confirmed": true,
  "demo_hospital_id": 1,
  "department_id": 1,
  "doctor_id": 1,
  "emergency": false
}
```

## Admin

Admin routes provide dashboard statistics, hospital ownership management, department/doctor CRUD, queue status transitions, priorities and analytics export. They require an authenticated admin session and hospital ownership/approval checks.

## Error statuses

- `400` invalid input or coordinates
- `401` unauthorized or expired session
- `403` role/ownership/hospital verification failure
- `409` duplicate or conflict
- `500` server/internal failure
- `503` external service/database unavailable
