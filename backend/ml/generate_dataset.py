import csv
from pathlib import Path
import numpy as np

# Reproducible synthetic dataset
rng = np.random.default_rng(42)

TOTAL_RECORDS = 10000

OUTPUT_FILE = Path(__file__).resolve().parent / "training_data.csv"

columns = [
    "patients_ahead",
    "emergency_ahead",
    "avg_consultation_minutes",
    "ongoing_consultation",
    "hour_of_day",
    "waiting_time_minutes"
]

with OUTPUT_FILE.open(
    "w", newline="", encoding="utf-8"
) as file:

    writer = csv.writer(file)
    writer.writerow(columns)

    for _ in range(TOTAL_RECORDS):

        patients_ahead = int(rng.integers(0, 41))

        ongoing_consultation = (
            int(rng.integers(0, 2))
            if patients_ahead > 0 else 0
        )

        waiting_ahead = (
            patients_ahead - ongoing_consultation
        )

        emergency_ahead = int(
            rng.integers(
                0, min(waiting_ahead, 8) + 1
            )
        )

        avg_consultation_minutes = round(
            float(rng.uniform(5, 20)), 2
        )

        hour_of_day = int(rng.integers(0, 24))

        normal_ahead = (
            waiting_ahead - emergency_ahead
        )

        normal_wait = (
            normal_ahead * avg_consultation_minutes
        )

        emergency_wait = (
            emergency_ahead
            * avg_consultation_minutes
            * 1.25
        )

        remaining_consultation = (
            ongoing_consultation
            * avg_consultation_minutes
            * float(rng.uniform(0.1, 1.0))
        )

        peak_factor = (
            1.15 if 9 <= hour_of_day <= 13 else 1.0
        )

        noise = float(rng.normal(0, 3))

        waiting_time = (
            normal_wait
            + emergency_wait
            + remaining_consultation
        ) * peak_factor + noise

        waiting_time = (
            max(0, round(waiting_time, 2))
            if patients_ahead > 0 else 0.0
        )

        writer.writerow([
            patients_ahead,
            emergency_ahead,
            avg_consultation_minutes,
            ongoing_consultation,
            hour_of_day,
            waiting_time
        ])

print("=" * 50)
print("CareFlow AI - Synthetic Dataset Generation")
print("=" * 50)
print("Dataset generated successfully!")
print("Total records:", TOTAL_RECORDS)
print("Input features:", len(columns) - 1)
print("Target: waiting_time_minutes")
print("Dataset location:", OUTPUT_FILE)
print("Data source: Synthetic demonstration data")
print("=" * 50)