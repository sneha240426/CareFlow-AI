# Viva Questions and Answers

1. **What is CareFlow AI?** A college demonstration healthcare discovery and queue-management application.
2. **Why is it not clinical software?** It uses synthetic demo data and estimates rather than validated medical recommendations.
3. **Which frontend is used?** Flutter Web with Dart.
4. **Which backend is used?** Python Flask REST APIs.
5. **Which database is used?** SQLite through Flask-SQLAlchemy.
6. **How is authentication implemented?** Bearer tokens stored as server-side session hash records with expiry and revocation.
7. **Why hash passwords?** Password hashes prevent plaintext password recovery if the database is inspected.
8. **What library performs password hashing?** Werkzeug password utilities.
9. **How are roles protected?** The backend validates an authenticated session role before patient/admin routes.
10. **How are hospitals isolated?** Approval, ownership and hospital IDs are validated before management or booking actions.
11. **What is a connected hospital?** A hospital record registered by an administrator and approved for online booking.
12. **What is an external hospital?** A discovered provider not registered and approved in the system.
13. **Can external hospitals accept real bookings?** No.
14. **What is Demo Booking Mode?** An explicit synthetic workflow for a dynamically discovered hospital.
15. **Why must demo mode be explicit?** To prevent users or UI flows from misrepresenting simulation as a real appointment.
16. **How are demo records isolated?** They use separate demo tables and do not join real queue or analytics records.
17. **How are demo duplicates prevented?** Provider place IDs and partial unique active-token indexes are used.
18. **How is location detected?** Browser/device Geolocator APIs request permission and report a position.
19. **What happens if GPS is denied?** Manual location search and map correction remain available.
20. **What is Haversine distance?** A spherical Earth formula used for straight-line distance.
21. **Why are hospitals sorted by distance?** It presents nearby facilities first.
22. **How is provider deduplication done?** Geoapify place IDs are placed in a seen set.
23. **What is a place ID?** A provider identifier for a stable external place.
24. **What if place IDs differ?** Matching is limited to exact normalized provider IDs and should be supplemented by verification in production.
25. **How are map markers distinguished?** Connected markers are green, external/demo markers are red, and selected markers are amber.
26. **How does map state remain stable?** A persistent MapController and post-frame movement prevent rebuild recreation.
27. **Why is stale response protection important?** Older search responses should not replace newer location results.
28. **What is Fit All Hospitals?** An explicit action that calculates a camera fit for the selected location and hospitals.
29. **How is the hospital list synchronized?** Card taps select the hospital and move/highlight the corresponding marker.
30. **What is a digital queue token?** A database-backed sequence number for an active hospital queue.
31. **How are token numbers assigned?** The latest token for the hospital is read and incremented inside a transaction.
32. **How are duplicate bookings prevented?** A partial unique index and application validation reject active duplicate patient-hospital tokens.
33. **What queue concurrency protection exists?** SQLite `BEGIN IMMEDIATE` and transaction rollback/retry behavior.
34. **Is each doctor queue independent?** No. The current implementation uses a hospital-wide queue.
35. **How is emergency priority modeled?** Emergency tokens have priority metadata and influence prediction features.
36. **What happens during ongoing consultation?** Ongoing consultation is represented as a model feature and influences wait estimates.
37. **Which ML algorithm is used?** Random Forest Regression.
38. **Why Random Forest?** It models nonlinear relationships and is suitable for a tabular demonstration dataset.
39. **How many records were used?** 10,000 synthetic records.
40. **What is MAE?** Mean absolute error, in minutes.
41. **What is RMSE?** Root mean squared error, emphasizing larger errors.
42. **What is R-squared?** The proportion of synthetic target variance explained by the model.
43. **Is R-squared accuracy?** No.
44. **What are current model metrics?** MAE 9.1246, RMSE 13.0478 and R-squared 0.995156.
45. **What is the fallback prediction?** A rule-based estimate used if model loading/prediction fails.
46. **How can XSS or SQL injection occur?** SQLAlchemy parameterized queries and JSON validation reduce SQL and input risks.
47. **How is CORS restricted?** The app allows localhost origins for development.
48. **Is debug mode enabled?** No in the local launch command.
49. **What are the main limitations?** Browser permissions, external API reliability, synthetic ML and lack of clinical validation.
50. **What is required before real deployment?** Production authentication, HTTPS, credentials/security review, real provider verification, database migration and clinical/product governance.
