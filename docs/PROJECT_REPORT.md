# CareFlow AI Project Report

## Abstract

CareFlow AI is a college demonstration system for patient-side hospital discovery and queue navigation plus hospital-side queue administration. It combines Flutter Web, Flask REST APIs, SQLite, Geoapify/OpenStreetMap, Geolocator and a synthetic Random Forest regression model.

## Problem statement

Hospital visitors may lack a practical way to discover nearby facilities, understand department choices and estimate waits. The proposed system provides digital discovery and simulated queue workflows, while clearly distinguishing connected, external and demo facilities.

## Existing and proposed systems

The existing system is a collection of manually used hospital websites and physical queues. The proposed system centralizes discovery and live queue information for registered hospitals and provides isolated demo records for unregistered discovered hospitals.

## Objectives

1. Discover hospitals by actual GPS or manual location.
2. Preserve connected-hospital approval and ownership.
3. Provide isolated demo booking for demonstrations.
4. Support duplicate-safe queue token creation.
5. Estimate waits with a transparent synthetic model.
6. Provide admin queue and analytics functions.

## Scope

The system covers demonstration healthcare navigation and queue management. It does not schedule real appointments, provide clinical triage, validate medical devices or replace medical professionals.

## Literature references

- Breiman, L. (2001). “Random Forests.” Machine Learning 45, 5–32.
- Flask documentation: https://flask.palletsprojects.com/
- Flutter documentation: https://docs.flutter.dev/
- Flask-SQLAlchemy documentation: https://flask-sqlalchemy.readthedocs.io/
- SQLite documentation: https://sqlite.org/docs.html
- Geoapify Places API: https://www.geoapify.com/places-api
- OpenStreetMap: https://www.openstreetmap.org/
- Geolocator package: https://pub.dev/packages/geolocator
- Flutter Map: https://pub.dev/packages/flutter_map

## Database design

Core tables include `users`, `auth_sessions`, `patient`, `hospital`, `departments`, `doctors`, `queue_token`, `demo_hospitals`, `demo_departments`, `demo_doctors` and `demo_queue_tokens`. Unique partial indexes prevent duplicate active tokens and duplicate in-progress queue entries.

## Architecture

Flutter Web calls Flask REST endpoints. Flask validates bearer sessions and role, accesses SQLite and calls Geoapify for discovery. ML inference uses a local Joblib model or rule-based fallback.

## Results

Python syntax compilation passed. The Flutter release build succeeded. The backend health endpoint responded successfully. An isolated demo workflow successfully enabled a demo hospital, loaded four synthetic departments and created a token. Meta Hospital remained present and the original hospital/patient record counts were unchanged.

## Limitations and conclusion

The app requires manual browser/GPS verification for permission and map behavior. Browser test runner compatibility needs Chrome-specific validation. Model estimates are synthetic. The application is suitable as a reproducible college demonstration and is not production healthcare software.
