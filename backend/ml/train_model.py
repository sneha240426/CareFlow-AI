import json
from pathlib import Path

import numpy as np
import joblib

from sklearn.ensemble import RandomForestRegressor
from sklearn.model_selection import train_test_split
from sklearn.metrics import (
    mean_absolute_error,
    mean_squared_error,
    r2_score
)

BASE_DIR = Path(__file__).resolve().parent

DATASET_FILE = BASE_DIR / "training_data.csv"
MODEL_FILE = BASE_DIR / "waiting_time_model.joblib"
METRICS_FILE = BASE_DIR / "model_metrics.json"

FEATURES = [
    "patients_ahead",
    "emergency_ahead",
    "avg_consultation_minutes",
    "ongoing_consultation",
    "hour_of_day"
]

TARGET = "waiting_time_minutes"

print("=" * 55)
print("CareFlow AI - Random Forest Model Training")
print("=" * 55)

# 1. Load dataset
data = np.genfromtxt(
    DATASET_FILE,
    delimiter=",",
    names=True,
    dtype=float
)

# 2. Prepare input and target
X = np.column_stack([
    data[feature] for feature in FEATURES
])

y = data[TARGET]

if not np.isfinite(X).all() or not np.isfinite(y).all():
    raise ValueError("Dataset contains invalid values")

print("Total records:", len(X))

# 3. Split dataset
X_train, X_test, y_train, y_test = train_test_split(
    X,
    y,
    test_size=0.20,
    random_state=42
)

print("Training records:", len(X_train))
print("Testing records:", len(X_test))

# 4. Create Random Forest model
model = RandomForestRegressor(
    n_estimators=150,
    max_depth=18,
    min_samples_split=4,
    min_samples_leaf=2,
    random_state=42,
    n_jobs=-1
)

# 5. Train model
print("\nTraining model...")

model.fit(X_train, y_train)

print("Model training completed!")

# 6. Evaluate on unseen test data
predictions = model.predict(X_test)

mae = float(
    mean_absolute_error(y_test, predictions)
)

rmse = float(
    np.sqrt(mean_squared_error(y_test, predictions))
)

r2 = float(
    r2_score(y_test, predictions)
)

print("\nModel Evaluation Results")
print("-" * 40)
print(f"MAE  : {mae:.4f} minutes")
print(f"RMSE : {rmse:.4f} minutes")
print(f"R2   : {r2:.4f}")

# 7. Feature importance
feature_importance = {
    feature: float(importance)
    for feature, importance in zip(
        FEATURES,
        model.feature_importances_
    )
}

print("\nFeature Importance")

for feature, importance in sorted(
    feature_importance.items(),
    key=lambda item: item[1],
    reverse=True
):
    print(f"{feature}: {importance:.4f}")

# 8. Save trained model
joblib.dump(
    {
        "model": model,
        "features": FEATURES,
        "data_source": "synthetic"
    },
    MODEL_FILE
)

# 9. Save evaluation metrics
metrics = {
    "algorithm": "Random Forest Regression",
    "data_source": "Synthetic demonstration data",
    "total_records": int(len(X)),
    "training_records": int(len(X_train)),
    "testing_records": int(len(X_test)),
    "mae_minutes": mae,
    "rmse_minutes": rmse,
    "r2_score": r2,
    "feature_importance": feature_importance
}

with METRICS_FILE.open(
    "w", encoding="utf-8"
) as file:
    json.dump(metrics, file, indent=4)

# 10. Sample prediction
sample = np.array([
    [5, 1, 10, 1, 11]
])

estimated_wait = float(
    model.predict(sample)[0]
)

print("\nSample Prediction")
print("-" * 40)
print("Patients ahead: 5")
print("Emergency patients ahead: 1")
print("Average consultation: 10 minutes")
print("Ongoing consultation: Yes")
print("Hour of day: 11")
print(f"Estimated wait: {estimated_wait:.2f} minutes")

print("\nModel saved:", MODEL_FILE)
print("Metrics saved:", METRICS_FILE)
print("Training completed successfully!")
print("=" * 55)