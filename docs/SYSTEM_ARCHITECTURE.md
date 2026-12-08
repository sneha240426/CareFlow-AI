# System Architecture

## Architecture

```mermaid
flowchart LR
  P[Patient Browser / Flutter Web] -->|HTTPS/Local REST| F[Flask API]
  A[Hospital Admin Browser / Flutter Web] -->|Bearer REST| F
  F --> DB[(SQLite)]
  F --> G[Geoapify / OpenStreetMap]
  F --> ML[Random Forest Joblib Model]
  F --> RULE[Rule-Based Fallback]
```

## Data Flow — Level 0

```mermaid
flowchart LR
  Patient -->|Location, credentials, booking| System[CareFlow AI]
  Admin -->|Hospital, department, doctor, queue actions| System
  System -->|Hospitals, tokens, estimates, analytics| Patient
  System -->|Dashboard and reports| Admin
  System -->|Place search| Geoapify
  Geoapify -->|Hospital/location data| System
```

## Data Flow — Level 1

```mermaid
flowchart TD
  GPS[GPS or Manual Location] --> Discover[Hospital Discovery]
  Discover --> Match[Match Approved Provider ID]
  Match -->|Approved| Connected[Connected Booking]
  Match -->|External| DemoChoice{Patient confirms demo?}
  DemoChoice -->|No| External[Directions Only]
  DemoChoice -->|Yes| Demo[Isolated Demo Queue]
  Connected --> Queue[(Real QueueToken)]
  Demo --> DemoDB[(Demo QueueTables)]
  Queue --> Prediction[Waiting-Time Prediction]
  Demo --> Prediction
```

## ER Diagram

```mermaid
erDiagram
  USER ||--o| PATIENT : owns
  USER ||--o{ AUTH_SESSION : creates
  USER ||--o{ HOSPITAL : administers
  HOSPITAL ||--o{ DEPARTMENT : contains
  DEPARTMENT ||--o{ DOCTOR : includes
  HOSPITAL ||--o{ QUEUE_TOKEN : queues
  PATIENT ||--o{ QUEUE_TOKEN : creates
  DEMO_HOSPITAL ||--o{ DEMO_DEPARTMENT : contains
  DEMO_DEPARTMENT ||--o{ DEMO_DOCTOR : includes
  DEMO_HOSPITAL ||--o{ DEMO_QUEUE_TOKEN : queues
  PATIENT ||--o{ DEMO_QUEUE_TOKEN : creates
```

## Patient workflow

```mermaid
sequenceDiagram
  participant P as Patient
  participant UI as Flutter
  participant API as Flask
  participant G as Geoapify
  P->>UI: Open Nearby Hospitals
  UI->>UI: Request browser location
  UI->>API: Search coordinates/radius
  API->>G: Places request
  G-->>API: Hospital candidates
  API-->>UI: Sorted connected/external/demo-status results
  P->>UI: Select hospital
  UI->>API: Check provider match
  alt Connected
    UI->>API: Load departments/doctors
  else External
    UI->>P: Show explicit demo confirmation
  end
```
