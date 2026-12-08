# Algorithms

## Automatic GPS discovery

1. Check location permission.
2. Request high-accuracy position with a 30-second timeout.
3. Store reported latitude/longitude.
4. Send coordinates and selected radius to the backend.
5. Do not substitute hardcoded coordinates.

## Haversine distance

Compute latitude/longitude differences in radians and apply:

\[
a=\sin^2(dlat/2)+\cos(lat1)\cos(lat2)\sin^2(dlon/2)
\]

Distance = 6371 × 2 × asin(sqrt(a)). Complexity: O(n) for n discovered hospitals.

## Hospital sorting and filtering

Filter valid coordinates and radius, deduplicate by provider place ID, calculate distance, sort ascending, and annotate connected/demo status. Complexity: O(n log n) due to sorting.

## Department recommendation

Normalize symptom text and match configured keywords to department rules. Return emergency guidance when emergency terms are detected.

## Queue token generation

Begin an immediate SQLite transaction, verify patient/hospital/department/doctor, reject duplicate active tokens, find the maximum token number, increment it and commit. Complexity: O(n) for the last-token lookup in SQLite without a specialized index, although the model also has a hospital/token index.

## Duplicate booking prevention

Use application checks plus a partial unique SQLite index on patient, hospital and active statuses.

## Emergency priority

Mark emergency tokens separately and use emergency-patient features in waiting-time inputs. The current queue remains hospital-wide; it is not a separate doctor queue.

## Random Forest

Load 10,000 synthetic records, split 80/20, train 150 trees, depth 18, and evaluate MAE, RMSE and R-squared.

## Rule-based fallback

When model loading or prediction fails:

`patientsAhead × 10 + emergencyAhead × 15 + ongoingConsultation × 10`

Clamp to zero or above and return a clear prediction-method label.
