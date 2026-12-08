import math
from pathlib import Path
from functools import lru_cache

import joblib
import numpy as np

BASE_DIR = Path(__file__).resolve().parent

MODEL_FILE = BASE_DIR / "waiting_time_model.joblib"

FEATURES = [
    "patients_ahead",
    "emergency_ahead",
    "avg_consultation_minutes",
    "ongoing_consultation",
    "hour_of_day"
]


@lru_cache(maxsize=1)
def load_model():

    if not MODEL_FILE.exists():
        raise FileNotFoundError(
            "Waiting-time model not found"
        )

    artifact = joblib.load(MODEL_FILE)

    if artifact["features"] != FEATURES:
        raise ValueError(
            "Model feature mismatch"
        )

    return artifact["model"]


def predict_waiting_time(
    patients_ahead,
    emergency_ahead,
    avg_consultation_minutes,
    ongoing_consultation,
    hour_of_day
):

    if type(patients_ahead) is not int:
        raise ValueError("Invalid patients ahead")

    if type(emergency_ahead) is not int:
        raise ValueError("Invalid emergency count")

    if not 0 <= patients_ahead <= 40:
        raise ValueError(
            "Queue size outside trained range"
        )

    if ongoing_consultation not in (0, 1):
        raise ValueError(
            "Invalid ongoing consultation value"
        )

    if ongoing_consultation > patients_ahead:
        raise ValueError(
            "Invalid ongoing consultation count"
        )

    waiting_ahead = (
        patients_ahead - ongoing_consultation
    )

    if not 0 <= emergency_ahead <= min(
        waiting_ahead, 8
    ):
        raise ValueError(
            "Emergency count outside trained range"
        )

    if not math.isfinite(avg_consultation_minutes):
        raise ValueError(
            "Invalid consultation duration"
        )

    if not 5 <= avg_consultation_minutes <= 20:
        raise ValueError(
            "Consultation duration outside trained range"
        )

    if type(hour_of_day) is not int:
        raise ValueError("Invalid hour")

    if not 0 <= hour_of_day <= 23:
        raise ValueError("Invalid hour")

    if patients_ahead == 0:
        return 0

    model = load_model()

    input_data = np.array([[
        patients_ahead,
        emergency_ahead,
        avg_consultation_minutes,
        ongoing_consultation,
        hour_of_day
    ]], dtype=float)

    prediction = float(
        model.predict(input_data)[0]
    )

    if not math.isfinite(prediction):
        raise ValueError("Invalid model prediction")

    return max(0, round(prediction))


if __name__ == "__main__":

    print("=" * 55)
    print("CareFlow AI - Prediction Engine Test")
    print("=" * 55)

    test_cases = [
        ("Empty queue", 0, 0, 10, 0, 10),
        ("Small queue", 2, 0, 10, 1, 10),
        ("Medium queue", 5, 1, 10, 1, 11),
        ("Large queue", 15, 2, 12, 1, 12),
        ("Emergency queue", 5, 3, 10, 1, 11)
    ]

    for name, patients, emergency, avg, ongoing, hour in test_cases:

        result = predict_waiting_time(
            patients,
            emergency,
            avg,
            ongoing,
            hour
        )

        print(f"\n{name}")
        print(f"Patients ahead: {patients}")
        print(f"Emergency ahead: {emergency}")
        print(f"Estimated wait: {result} minutes")

    print("\nPrediction engine test completed!")
    print("=" * 55)