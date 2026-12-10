from flask import Flask, jsonify, request
from flask_cors import CORS
from models import (
    db,
    Hospital,
    Patient,
    QueueToken,
    User,
    AuthSession,
    Department,
    Doctor,
    DemoHospital,
    DemoDepartment,
    DemoDoctor,
    DemoQueueToken,
    utcnow_naive
)
import requests
from ml.predict import predict_waiting_time
from department_recommendation import recommend_department
import math
import os
import re
from dotenv import load_dotenv
from werkzeug.security import generate_password_hash, check_password_hash
import secrets
import hashlib
from datetime import datetime, timedelta
from sqlalchemy.exc import IntegrityError, OperationalError

load_dotenv()

CORS_ORIGINS: list[str | re.Pattern[str]] = [
    origin.strip().rstrip("/")
    for origin in os.getenv("CORS_ORIGINS", "").split(",")
    if origin.strip()
]
CORS_ORIGINS.append(
    re.compile(r"^https?://(localhost|127\.0\.0\.1)(:\d+)?$")
)
GEOAPIFY_API_KEY = os.getenv("GEOAPIFY_API_KEY")
DATABASE_URL = os.getenv(
    "DATABASE_URL",
    "sqlite:///careflow.db"
)
if DATABASE_URL.startswith("postgres://"):
    DATABASE_URL = DATABASE_URL.replace(
        "postgres://", "postgresql+psycopg://", 1
    )
elif DATABASE_URL.startswith("postgresql://"):
    DATABASE_URL = DATABASE_URL.replace(
        "postgresql://", "postgresql+psycopg://", 1
    )

app = Flask(__name__)
CORS(app, resources={
    r"/": {
        "origins": CORS_ORIGINS
    },
    r"/api/*": {
        "origins": CORS_ORIGINS,
        "expose_headers": ["Content-Disposition"]
    },
})

app.config["SQLALCHEMY_DATABASE_URI"] = DATABASE_URL
app.config["SQLALCHEMY_TRACK_MODIFICATIONS"] = False
if DATABASE_URL.startswith("sqlite"):
    app.config["SQLALCHEMY_ENGINE_OPTIONS"] = {
        "connect_args": {"timeout": 30}
    }

if DATABASE_URL.startswith("postgresql+psycopg://"):
    app.config["SQLALCHEMY_ENGINE_OPTIONS"] = {
        "connect_args": {"connect_timeout": 20},
        "pool_pre_ping": True,
        "pool_recycle": 300
    }

print("CareFlow: Initializing database engine", flush=True)

db.init_app(app)

with app.app_context():
    print("CareFlow: Connecting to database", flush=True)

    with db.engine.connect() as connection:
        connection.execute(db.text("SELECT 1"))

    print("CareFlow: Database connection successful", flush=True)

    db.create_all()

    print("CareFlow: Database schema ready", flush=True)

    from sqlalchemy import inspect as inspect_schema

    with db.engine.begin() as connection:
        columns = {
            column["name"]
            for column in inspect_schema(connection).get_columns(
                "demo_queue_tokens"
            )
        }

        if "started_at" not in columns:
            connection.execute(db.text(
                "ALTER TABLE demo_queue_tokens "
                "ADD COLUMN started_at TIMESTAMP"
            ))
            print("Demo queue timestamp schema upgraded")

    # Preserve existing demo departments during schema upgrades.
    from sqlalchemy import inspect

    with db.engine.begin() as connection:
        columns = {
            column["name"]
            for column in inspect(connection).get_columns(
                "demo_departments"
            )
        }

        if "is_active" not in columns:
            connection.execute(db.text(
                "ALTER TABLE demo_departments "
                "ADD COLUMN is_active BOOLEAN NOT NULL DEFAULT TRUE"
            ))
            print("Demo department schema upgraded.", flush=True)


    # Secure administrator bootstrap for hosted deployment.
    import os as _admin_os
    from models import User as _AdminUser
    from werkzeug.security import generate_password_hash as _hash_password

    admin_email = _admin_os.getenv("CAREFLOW_ADMIN_EMAIL", "").strip().lower()
    admin_password = _admin_os.getenv("CAREFLOW_ADMIN_PASSWORD", "")

    if admin_email or admin_password:
        if (
            not admin_email
            or "@" not in admin_email
            or len(admin_email) > 150
            or not 12 <= len(admin_password) <= 128
        ):
            print(
                "Admin bootstrap skipped:",
                "email_present =", bool(admin_email),
                "email_valid =", "@" in admin_email and len(admin_email) <= 150,
                "password_length_valid =", 12 <= len(admin_password) <= 128,
                flush=True,
            )

        else:
            existing_admin = _AdminUser.query.filter_by(
                email=admin_email
            ).first()

            if existing_admin is None:
                new_admin = _AdminUser()
                new_admin.name = "CareFlow Admin"
                new_admin.email = admin_email
                new_admin.password_hash = _hash_password(admin_password)
                new_admin.role = "admin"

                try:
                    db.session.add(new_admin)
                    db.session.commit()
                    print("Hosted admin account created successfully.")
                except Exception:
                    db.session.rollback()
                    raise
            elif existing_admin.role != "admin":
                raise RuntimeError("Admin email conflicts with existing account")


@app.route("/")
@app.route("/api/health", methods=["GET"])
def home():
    return jsonify({
        "message": "CareFlow AI backend is running!",
        "database": "connected"
    })


@app.route("/api/hospitals", methods=["GET"])
def get_hospitals():
    hospitals = Hospital.query.filter_by(
        is_verified=True
    ).all()

    return jsonify([
        {
            "id": h.id,
            "name": h.name,
            "address": h.address,
            "latitude": h.latitude,
            "longitude": h.longitude,
            "place_id": h.place_id,
            "is_verified": h.is_verified
        }
        for h in hospitals
    ])


@app.route("/api/admin/hospitals", methods=["GET"])
def get_admin_hospitals():
    user, error = authorize_user("admin")

    if error is not None:
        return error

    if user is None:
        return jsonify({"error": "Unauthorized"}), 401

    hospitals = (
        Hospital.query
        .filter_by(admin_id=user.id)
        .order_by(Hospital.id.desc())
        .all()
    )

    return jsonify([
        {
            "hospital_id": hospital.id,
            "name": hospital.name,
            "address": hospital.address,
            "latitude": hospital.latitude,
            "longitude": hospital.longitude,
            "place_id": hospital.place_id,
            "is_verified": hospital.is_verified,
            "status": (
                "Approved"
                if hospital.is_verified
                else "Pending Approval"
            )
        }
        for hospital in hospitals
    ])
@app.route("/api/hospitals/register", methods=["POST"])
def register_hospital():
    user, error = authorize_user("admin")

    if error is not None:
        return error

    if user is None:
        return jsonify({"error": "Unauthorized"}), 401

    data = request.get_json(silent=True)

    if not isinstance(data, dict):
        return jsonify({"error": "Invalid request data"}), 400

    place_id = data.get("place_id")

    if (
        not isinstance(place_id, str)
        or not place_id.strip()
        or len(place_id.strip()) > 255
    ):
        return jsonify({"error": "Invalid Place ID"}), 400

    place_id = place_id.strip()

    existing = Hospital.query.filter_by(
        place_id=place_id
    ).first()

    if existing:
        return jsonify({
            "error": "Hospital already registered"
        }), 409

    if not GEOAPIFY_API_KEY:
        return jsonify({
            "error": "API key not configured"
        }), 500

    try:
        response = requests.get(
            "https://api.geoapify.com/v2/place-details",
            params={
                "id": place_id,
                "apiKey": GEOAPIFY_API_KEY
            },
            timeout=30
        )

        if response.status_code in (400, 404):
            return jsonify({
                "error": "Invalid hospital Place ID"
            }), 400

        response.raise_for_status()
        result = response.json()

    except (requests.RequestException, ValueError):
        return jsonify({
            "error": "Hospital verification service unavailable"
        }), 503

    for feature in result.get("features", []):
        props = feature.get("properties", {})
        print({
            "name": props.get("name"),
            "place_id": props.get("place_id"),
            "categories": props.get("categories"),
            "feature_type": props.get("feature_type")
        })
    hospital_data = None

    for feature in result.get("features", []):
        props = feature.get("properties", {})
        categories = props.get("categories", [])

        if (
            props.get("feature_type") == "details"
            and any(
                c == "healthcare.hospital"
                or c.startswith("healthcare.hospital.")
                for c in categories
            )
        ):
            hospital_data = props
            break

    if hospital_data is None:
        return jsonify({
            "error": "Selected place is not a recognized hospital"
        }), 400

    name = hospital_data.get("name")
    latitude = hospital_data.get("lat")
    longitude = hospital_data.get("lon")

    if (
        not isinstance(name, str)
        or not name.strip()
        or type(latitude) not in (int, float)
        or type(longitude) not in (int, float)
        or not -90 <= latitude <= 90
        or not -180 <= longitude <= 180
    ):
        return jsonify({
            "error": "Incomplete hospital information"
        }), 400

    hospital = Hospital()
    hospital.name = name.strip()
    hospital.address = hospital_data.get("formatted", "")
    hospital.latitude = latitude
    hospital.longitude = longitude
    hospital.place_id = place_id
    hospital.admin_id = user.id
    hospital.is_verified = False

    try:
        db.session.add(hospital)
        db.session.commit()

    except Exception:
        db.session.rollback()
        return jsonify({
            "error": "Hospital registration failed"
        }), 500

    return jsonify({
        "message": "Hospital registered. Approval pending.",
        "hospital_id": hospital.id,
        "name": hospital.name,
        "is_verified": hospital.is_verified
    }), 201
@app.route("/api/patients", methods=["POST"])
def register_patient():
    user, error = authorize_user("patient")

    if error is not None:
        return error

    if user is None:
        return jsonify({"error": "Unauthorized"}), 401

    existing_patient = Patient.query.filter_by(
        user_id=user.id
    ).first()

    if existing_patient:
        return jsonify({
            "error": "Patient profile already exists"
        }), 409

    data = request.get_json(silent=True)

    if not isinstance(data, dict):
        return jsonify({"error": "Invalid request data"}), 400

    age = data.get("age")
    phone = data.get("phone")

    if type(age) is not int or not 0 <= age <= 120:
        return jsonify({"error": "Invalid age"}), 400

    if (
        not isinstance(phone, str)
        or len(phone.strip()) != 10
        or not phone.strip().isascii()
        or not phone.strip().isdigit()
        or phone.strip()[0] not in "6789"
    ):
        return jsonify({
            "error": "Invalid phone number"
        }), 400

    patient = Patient()
    patient.user_id = user.id
    patient.name = user.name
    patient.age = age
    patient.phone = phone.strip()

    try:
        db.session.add(patient)
        db.session.commit()

    except Exception:
        db.session.rollback()
        return jsonify({
            "error": "Unable to create patient profile"
        }), 500

    return jsonify({
        "message": "Patient profile created successfully",
        "patient_id": patient.id,
        "user_id": user.id
    }), 201

@app.route("/api/patients/me", methods=["GET"])
def get_my_patient_profile():
    user, error = authorize_user("patient")

    if error is not None:
        return error

    if user is None:
        return jsonify({"error": "Unauthorized"}), 401

    patient = Patient.query.filter_by(
        user_id=user.id
    ).first()

    if patient is None:
        return jsonify({
            "error": "Patient profile not found"
        }), 404

    return jsonify({
        "patient_id": patient.id,
        "user_id": patient.user_id,
        "name": patient.name,
        "age": patient.age,
        "phone": patient.phone
    }), 200
@app.route("/api/queue", methods=["POST"])
def create_queue_token():

    user, error = authorize_user("patient")

    if error is not None:
        return error

    if user is None:
        return jsonify({"error": "Unauthorized"}), 401

    user_id = user.id

    data = request.get_json(silent=True)

    if not isinstance(data, dict):
        return jsonify({
            "error": "Invalid request data"
        }), 400

    hospital_id = data.get("hospital_id")
    department_id = data.get("department_id")
    doctor_id = data.get("doctor_id")

    if type(hospital_id) is not int or hospital_id <= 0:
        return jsonify({
            "error": "Invalid hospital ID"
        }), 400

    if type(department_id) is not int or department_id <= 0:
        return jsonify({
            "error": "Please select a valid department"
        }), 400

    if type(doctor_id) is not int or doctor_id <= 0:
        return jsonify({
            "error": "Please select a valid doctor"
        }), 400

    try:
        db.session.rollback()
        begin_write_transaction()

        patient = Patient.query.filter_by(
            user_id=user_id
        ).first()

        if patient is None:
            return jsonify({
                "error": "Patient profile not found"
            }), 404

        hospital = db.session.get(
            Hospital, hospital_id
        )

        if hospital is None:
            return jsonify({
                "error": "Hospital not found"
            }), 404

        if not hospital.is_verified or hospital.admin_id is None:
            return jsonify({
                "error": "Hospital is not verified for online booking"
            }), 403

        department = db.session.get(
            Department, department_id
        )

        if department is None:
            return jsonify({
                "error": "Department not found"
            }), 404

        if department.hospital_id != hospital_id:
            return jsonify({
                "error": "Department does not belong to this hospital"
            }), 400

        if not department.is_active:
            return jsonify({
                "error": "Selected department is inactive"
            }), 409

        doctor = db.session.get(
            Doctor, doctor_id
        )

        if doctor is None:
            return jsonify({
                "error": "Doctor not found"
            }), 404

        if doctor.department_id != department_id:
            return jsonify({
                "error": "Doctor does not belong to this department"
            }), 400

        if not doctor.is_available:
            return jsonify({
                "error": "Selected doctor is unavailable"
            }), 409

        existing_token = QueueToken.query.filter(
            QueueToken.patient_id == patient.id,
            QueueToken.hospital_id == hospital_id,
            QueueToken.status.in_([
                "Waiting",
                "In Progress"
            ])
        ).first()

        if existing_token:
            return jsonify({
                "error": "You already have an active token",
                "token_number": existing_token.token_number,
                "status": existing_token.status
            }), 409

        last_token = (
            QueueToken.query
            .filter_by(hospital_id=hospital_id)
            .order_by(QueueToken.token_number.desc())
            .first()
        )

        next_number = (
            1 if last_token is None
            else last_token.token_number + 1
        )

        token = QueueToken()
        token.patient_id = patient.id
        token.hospital_id = hospital_id
        token.department_id = department_id
        token.doctor_id = doctor_id
        token.token_number = next_number
        token.status = "Waiting"
        token.priority = "Normal"

        db.session.add(token)
        db.session.flush()

        result = {
            "message": "Queue token created",
            "token_id": token.id,
            "token_number": token.token_number,
            "hospital_id": hospital_id,
            "hospital_name": hospital.name,
            "department_id": department_id,
            "department_name": department.name,
            "doctor_id": doctor_id,
            "doctor_name": doctor.name,
            "status": token.status,
            "priority": token.priority
        }

        db.session.commit()

        return jsonify(result), 201

    except IntegrityError:
        db.session.rollback()

        return jsonify({
            "error": "Duplicate booking or booking conflict"
        }), 409

    except OperationalError:
        db.session.rollback()

        return jsonify({
            "error": "Database temporarily unavailable. Please retry."
        }), 503

    except Exception:
        db.session.rollback()
        app.logger.exception("Queue booking failed")

        return jsonify({
            "error": "Unable to create queue token"
        }), 500

    finally:
        db.session.rollback()


@app.route("/api/queue/<int:hospital_id>", methods=["GET"])
def get_hospital_queue(hospital_id):

    user, error = authorize_user("admin")

    if error is not None:
        return error

    if user is None:
        return jsonify({
            "error": "Unauthorized"
        }), 401

    hospital = db.session.get(Hospital, hospital_id)

    if hospital is None:
        return jsonify({
            "error": "Hospital not found"
        }), 404

    if hospital.admin_id != user.id:
        return jsonify({
            "error": "Access denied to this hospital"
        }), 403

    if not hospital.is_verified:
        return jsonify({
            "error": "Hospital is not verified"
        }), 403

    tokens = (
        QueueToken.query
        .filter_by(hospital_id=hospital_id)
        .all()
    )

    tokens.sort(
        key=lambda token: (
            0 if token.status == "In Progress"
            else 1 if token.status == "Waiting"
            and token.priority == "Emergency"
            else 2 if token.status == "Waiting"
            else 3,
            token.token_number
        )
    )

    result = []

    for token in tokens:

        department = (
            db.session.get(Department, token.department_id)
            if token.department_id is not None
            else None
        )

        doctor = (
            db.session.get(Doctor, token.doctor_id)
            if token.doctor_id is not None
            else None
        )

        result.append({
            "token_id": token.id,
            "token_number": token.token_number,
            "patient_id": token.patient_id,
            "status": token.status,
            "priority": token.priority,
            "department_id": token.department_id,
            "department_name": (
                department.name if department else None
            ),
            "doctor_id": token.doctor_id,
            "doctor_name": (
                doctor.name if doctor else None
            )
        })

    return jsonify(result)
@app.route("/api/admin/analytics", methods=["GET"])
def get_admin_analytics():

    user, error = authorize_user("admin")

    if error is not None:
        return error

    if user is None:
        return jsonify({
            "error": "Unauthorized"
        }), 401

    hospitals = Hospital.query.filter_by(
        admin_id=user.id,
        is_verified=True
    ).all()

    hospital_ids = [
        hospital.id for hospital in hospitals
    ]

    token_model = QueueToken
    demo_mode = False
    selected_hospital = request.args.get("hospital_id")

    if selected_hospital is not None:
        try:
            selected_hospital = int(selected_hospital)
        except ValueError:
            return jsonify({
                "error": "Invalid hospital ID"
            }), 400

        if selected_hospital < 0:
            demo_hospital = admin_demo_access(
                user.id, -selected_hospital
            )

            if demo_hospital is None:
                return jsonify({
                    "error": "Hospital access denied"
                }), 403

            token_model = DemoQueueToken
            demo_mode = True
            hospital_ids = [demo_hospital.id]

        else:
            if selected_hospital not in hospital_ids:
                return jsonify({
                    "error": "Access denied to this hospital"
                }), 403

            hospital_ids = [selected_hospital]

    start_date = request.args.get("start_date")
    end_date = request.args.get("end_date")

    india_offset = timedelta(hours=5, minutes=30)

    try:
        start = (
            datetime.strptime(start_date, "%Y-%m-%d")
            if start_date else None
        )

        end = (
            datetime.strptime(end_date, "%Y-%m-%d")
            if end_date else None
        )

        if start and end and start > end:
            return jsonify({
                "error": "Invalid date range"
            }), 400

    except ValueError:
        return jsonify({
            "error": "Use YYYY-MM-DD date format"
        }), 400

    tokens = []

    if hospital_ids:
        query = token_model.query.filter(
            token_model.hospital_id.in_(hospital_ids)
        )

        if start:
            query = query.filter(
                token_model.created_at >=
                start - india_offset
            )

        if end:
            query = query.filter(
                token_model.created_at <
                end + timedelta(days=1) - india_offset
            )

        tokens = query.all()

    total = len(tokens)

    status_counts = {
        "Waiting": 0,
        "In Progress": 0,
        "Completed": 0,
        "Cancelled": 0
    }

    daily_counts = {}
    consultation_durations = []
    waiting_durations = []

    emergency_tokens = 0

    for token in tokens:

        if token.status in status_counts:
            status_counts[token.status] += 1

        if token.priority == "Emergency":
            emergency_tokens += 1

        if token.created_at:
            date_key = (
                token.created_at + india_offset
            ).strftime("%Y-%m-%d")

            if date_key not in daily_counts:
                daily_counts[date_key] = 0

            daily_counts[date_key] += 1

        if token.created_at and getattr(token, "started_at", None):
            waiting_minutes = (
                getattr(token, "started_at", None) - token.created_at
            ).total_seconds() / 60

            if waiting_minutes >= 0:
                waiting_durations.append(
                    waiting_minutes
                )

        if (
            token.status == "Completed"
            and getattr(token, "started_at", None)
            and token.completed_at
        ):
            duration = (
                token.completed_at - getattr(token, "started_at", None)
            ).total_seconds() / 60

            if duration >= 0:
                consultation_durations.append(
                    duration
                )

    completed = status_counts["Completed"]
    cancelled = status_counts["Cancelled"]

    completion_rate = (
        round(completed / total * 100, 2)
        if total else None
    )

    cancellation_rate = (
        round(cancelled / total * 100, 2)
        if total else None
    )

    avg_consultation = (
        round(
            sum(consultation_durations)
            / len(consultation_durations), 2
        )
        if consultation_durations else None
    )

    avg_waiting = (
        round(
            sum(waiting_durations)
            / len(waiting_durations), 2
        )
        if waiting_durations else None
    )

    daily_report = [
        {
            "date": date,
            "total_tokens": count
        }
        for date, count in sorted(
            daily_counts.items()
        )
    ]

    return jsonify({
        "total_tokens": total,
        "unique_patients": len({
            token.patient_id for token in tokens
        }),
        "waiting_tokens": status_counts["Waiting"],
        "active_consultations": status_counts["In Progress"],
        "completed_tokens": completed,
        "cancelled_tokens": cancelled,
        "emergency_tokens": emergency_tokens,
        "normal_tokens": total - emergency_tokens,
        "completion_rate": completion_rate,
        "cancellation_rate": cancellation_rate,
        "avg_consultation_minutes": avg_consultation,
        "avg_recorded_waiting_minutes": avg_waiting,
        "consultation_sample_count": len(
            consultation_durations
        ),
        "waiting_sample_count": len(
            waiting_durations
        ),
        "status_distribution": status_counts,
        "daily_report": daily_report,
        "start_date": start_date,
        "end_date": end_date,
        "selected_hospital_id": selected_hospital,
        "timezone": "Asia/Kolkata",
        "demo": demo_mode,
        "data_source": (
            "Synthetic demonstration records"
            if demo_mode else "Approved hospital records"
        )
    }), 200
@app.route("/api/admin/analytics/export", methods=["GET"])
def export_admin_analytics():

    import csv
    import io

    from flask import Response

    result = get_admin_analytics()

    response, status_code = result

    if status_code != 200:
        return result

    data = response.get_json()

    output = io.StringIO()

    writer = csv.writer(output)

    writer.writerow(["CareFlow AI"])
    writer.writerow(["Hospital Analytics Report"])
    writer.writerow(["College Project Demonstration"])
    writer.writerow([
        "Data Mode",
        "DEMO" if data.get("demo") else "Approved hospitals"
    ])
    writer.writerow([])

    writer.writerow(["Report Information", "Value"])

    writer.writerow([
        "Hospital ID",
        data["selected_hospital_id"]
        if data["selected_hospital_id"] is not None
        else "All approved hospitals"
    ])

    writer.writerow([
        "Start Date",
        data["start_date"] or "All dates"
    ])

    writer.writerow([
        "End Date",
        data["end_date"] or "All dates"
    ])

    writer.writerow([
        "Timezone",
        data["timezone"]
    ])

    writer.writerow([])

    writer.writerow(["Metric", "Value"])

    metrics = [
        ("Total Tokens", "total_tokens"),
        ("Unique Patients", "unique_patients"),
        ("Waiting Tokens", "waiting_tokens"),
        ("Active Consultations", "active_consultations"),
        ("Completed Tokens", "completed_tokens"),
        ("Cancelled Tokens", "cancelled_tokens"),
        ("Emergency Priority Tokens", "emergency_tokens"),
        ("Normal Priority Tokens", "normal_tokens"),
        ("Completion Rate (%)", "completion_rate"),
        ("Cancellation Rate (%)", "cancellation_rate"),
        (
            "Average Consultation (minutes)",
            "avg_consultation_minutes"
        ),
        (
            "Average Recorded Waiting (minutes)",
            "avg_recorded_waiting_minutes"
        ),
        (
            "Consultation Sample Count",
            "consultation_sample_count"
        ),
        (
            "Waiting Sample Count",
            "waiting_sample_count"
        )
    ]

    for label, key in metrics:

        value = data.get(key)

        writer.writerow([
            label,
            value if value is not None
            else "Unavailable"
        ])

    writer.writerow([])

    writer.writerow(["Queue Status", "Count"])

    for status, count in data[
        "status_distribution"
    ].items():

        writer.writerow([status, count])

    writer.writerow([])

    writer.writerow(["Booking Date", "Total Tokens"])

    for item in data["daily_report"]:

        writer.writerow([
            item["date"],
            item["total_tokens"]
        ])

    writer.writerow([])

    writer.writerow([
        "Disclaimer",
        "Demo records only. Not real hospital performance."
    ])

    filename = "CareFlow_AI_Analytics_Report.csv"

    return Response(
        "\ufeff" + output.getvalue(),
        mimetype="text/csv",
        headers={
            "Content-Disposition":
                f'attachment; filename="{filename}"',
            "Cache-Control": "no-store"
        }
    )

@app.route("/api/recommend-department", methods=["POST"])
def get_department_recommendation():

    user, error = authorize_user("patient")

    if error is not None:
        return error

    if user is None:
        return jsonify({
            "error": "Unauthorized"
        }), 401

    data = request.get_json(silent=True)

    if not isinstance(data, dict):
        return jsonify({
            "error": "Invalid request data"
        }), 400

    symptoms = data.get("symptoms")

    try:
        result = recommend_department(symptoms)

        response = jsonify(result)
        response.headers["Cache-Control"] = "no-store"

        return response, 200

    except ValueError as error:
        return jsonify({
            "error": str(error)
        }), 400

    except Exception:
        return jsonify({
            "error": "Department guidance unavailable"
        }), 500



@app.route("/api/admin/dashboard", methods=["GET"])
def get_admin_dashboard():

    user, error = authorize_user("admin")

    if error is not None:
        return error

    if user is None:
        return jsonify({
            "error": "Unauthorized"
        }), 401

    hospitals = Hospital.query.filter_by(
        admin_id=user.id
    ).all()

    approved_hospitals = [
        hospital for hospital in hospitals
        if hospital.is_verified
    ]

    hospital_ids = [
        hospital.id
        for hospital in approved_hospitals
    ]

    tokens = []

    if hospital_ids:
        tokens = QueueToken.query.filter(
            QueueToken.hospital_id.in_(hospital_ids)
        ).all()

    demo_mode = False

    if not approved_hospitals:
        place_ids = [
            hospital.place_id
            for hospital in hospitals
            if hospital.place_id
        ]

        demo_hospitals = DemoHospital.query.filter(
            DemoHospital.place_id.in_(place_ids)
        ).all()

        demo_ids = [hospital.id for hospital in demo_hospitals]

        if demo_ids:
            demo_mode = True
            tokens = DemoQueueToken.query.filter(
                DemoQueueToken.hospital_id.in_(demo_ids)
            ).all()

    total_patients = len({
        token.patient_id
        for token in tokens
    })

    waiting_patients = sum(
        1 for token in tokens
        if token.status == "Waiting"
    )

    active_consultations = sum(
        1 for token in tokens
        if token.status == "In Progress"
    )

    active_tokens = sum(
        1 for token in tokens
        if token.status in [
            "Waiting",
            "In Progress"
        ]
    )

    emergency_patients = sum(
        1 for token in tokens
        if token.status == "Waiting"
        and token.priority == "Emergency"
    )

    completed_consultations = sum(
        1 for token in tokens
        if token.status == "Completed"
    )

    cancelled_tokens = sum(
        1 for token in tokens
        if token.status == "Cancelled"
    )

    return jsonify({
        "demo": demo_mode,
        "admin_name": user.name,
        "registered_hospitals": len(hospitals),
        "approved_hospitals": len(approved_hospitals),
        "pending_hospitals": (
            len(hospitals) - len(approved_hospitals)
        ),
        "total_patients": total_patients,
        "total_tokens": len(tokens),
        "waiting_patients": waiting_patients,
        "active_consultations": active_consultations,
        "active_tokens": active_tokens,
        "emergency_patients": emergency_patients,
        "completed_consultations": completed_consultations,
        "cancelled_tokens": cancelled_tokens
    }), 200

def get_consultation_duration(token, demo=False):
    if token.doctor_id is not None:
        doctor = db.session.get(DemoDoctor if demo else Doctor, token.doctor_id)

        if doctor is not None:
            duration = doctor.avg_consultation_minutes

            if type(duration) is int and 1 <= duration <= 120:
                return float(duration)

    return 10.0


def get_average_consultation_duration(tokens):
    if not tokens:
        return 10.0

    durations = [
        get_consultation_duration(token)
        for token in tokens
    ]

    return sum(durations) / len(durations)


def calculate_queue_prediction(ahead_tokens, hour_of_day, demo=False):
    patients_ahead = len(ahead_tokens)

    if patients_ahead == 0:
        return 0, "queue_rule"

    durations = [
        get_consultation_duration(token, demo=demo)
        for token in ahead_tokens
    ]

    average_duration = sum(durations) / patients_ahead

    emergency_ahead = sum(
        1 for token in ahead_tokens
        if token.priority == "Emergency"
        and token.status == "Waiting"
    )

    ongoing = sum(
        1 for token in ahead_tokens
        if token.status == "In Progress"
    )

    within_range = (
        patients_ahead <= 40
        and ongoing in (0, 1)
        and emergency_ahead <= min(patients_ahead - ongoing, 8)
        and all(5 <= duration <= 20 for duration in durations)
    )

    if within_range:
        try:
            prediction = predict_waiting_time(
                patients_ahead=patients_ahead,
                emergency_ahead=emergency_ahead,
                avg_consultation_minutes=average_duration,
                ongoing_consultation=ongoing,
                hour_of_day=hour_of_day
            )

            return prediction, "random_forest_synthetic"

        except Exception:
            app.logger.exception("ML prediction unavailable")

    estimated_wait = 0.0

    for token, duration in zip(ahead_tokens, durations):
        if token.status == "In Progress":
            estimated_wait += duration * 0.5
        elif token.priority == "Emergency":
            estimated_wait += duration * 1.25
        else:
            estimated_wait += duration

    return max(0, round(estimated_wait)), "rule_based_fallback"


@app.route(
    "/api/admin/predictions/<int:hospital_id>",
    methods=["GET"]
)
def get_admin_predictions(hospital_id):

    import json
    from pathlib import Path

    user, error = authorize_user("admin")

    if error is not None:
        return error

    if user is None:
        return jsonify({
            "error": "Unauthorized"
        }), 401

    hospital = db.session.get(Hospital, hospital_id)

    if hospital is None:
        return jsonify({
            "error": "Hospital not found"
        }), 404

    if hospital.admin_id != user.id:
        return jsonify({
            "error": "Access denied to this hospital"
        }), 403

    if not hospital.is_verified:
        return jsonify({
            "error": "Hospital is not verified"
        }), 403

    active_tokens = QueueToken.query.filter(
        QueueToken.hospital_id == hospital_id,
        QueueToken.status.in_([
            "Waiting",
            "In Progress"
        ])
    ).all()

    active_tokens.sort(
        key=lambda token: (
            0 if token.status == "In Progress"
            else 1 if token.priority == "Emergency"
            else 2,
            token.token_number
        )
    )

    avg_consultation_minutes = round(
        get_average_consultation_duration(active_tokens), 2
    ) if active_tokens else None

    hour_of_day = (
        utcnow_naive()
        + timedelta(hours=5, minutes=30)
    ).hour

    predictions = []

    for index, token in enumerate(active_tokens):

        patients_ahead = index

        ahead_tokens = active_tokens[:index]

        if token.status == "In Progress":
            patients_ahead = 0
            estimated_wait = 0
            prediction_method = "queue_rule"
        else:
            estimated_wait, prediction_method = (
                calculate_queue_prediction(
                    ahead_tokens, hour_of_day
                )
            )

        predictions.append({
            "token_id": token.id,
            "token_number": token.token_number,
            "status": token.status,
            "priority": token.priority,
            "patients_ahead": patients_ahead,
            "estimated_wait_minutes": estimated_wait,
            "prediction_method": prediction_method,
            "consultation_duration_minutes": round(
                get_average_consultation_duration(ahead_tokens), 2
            ) if ahead_tokens and token.status == "Waiting" else None
        })

    waiting_count = sum(
        1 for token in active_tokens
        if token.status == "Waiting"
    )

    emergency_count = sum(
        1 for token in active_tokens
        if token.status == "Waiting"
        and token.priority == "Emergency"
    )

    in_progress_count = sum(
        1 for token in active_tokens
        if token.status == "In Progress"
    )

    metrics_file = (
        Path(__file__).resolve().parent
        / "ml"
        / "model_metrics.json"
    )

    model_metrics = None

    try:
        with metrics_file.open(
            "r", encoding="utf-8"
        ) as file:
            model_metrics = json.load(file)

    except (OSError, ValueError):
        app.logger.warning(
            "ML model metrics unavailable"
        )

    return jsonify({
        "hospital_id": hospital.id,
        "hospital_name": hospital.name,
        "algorithm": "Random Forest Regression",
        "prediction_source": "synthetic_demo",
        "waiting_count": waiting_count,
        "emergency_count": emergency_count,
        "in_progress_count": in_progress_count,
        "avg_consultation_minutes": avg_consultation_minutes,
        "consultation_duration_source": "configured_doctors_with_demo_default",
        "predictions": predictions,
        "model_metrics": model_metrics,
        "disclaimer": (
            "Model trained on synthetic data. "
            "Actual waiting time may vary."
        )
    }), 200


@app.route(
    "/api/admin/demo/predictions/<int:hospital_id>",
    methods=["GET"]
)
def get_admin_demo_predictions(hospital_id):

    import json
    from pathlib import Path

    user, error = authorize_user("admin")

    if error is not None:
        return error

    if user is None:
        return jsonify({
            "error": "Unauthorized"
        }), 401

    hospital = admin_demo_access(user.id, hospital_id)

    if hospital is None:
        return jsonify({"error": "Hospital access denied"}), 403

    active_tokens = DemoQueueToken.query.filter(
        DemoQueueToken.hospital_id == hospital_id,
        DemoQueueToken.status.in_([
            "Waiting",
            "In Progress"
        ])
    ).all()

    active_tokens.sort(
        key=lambda token: (
            0 if token.status == "In Progress"
            else 1 if token.priority == "Emergency"
            else 2,
            token.token_number
        )
    )

    avg_consultation_minutes = round(
        sum(get_consultation_duration(t, demo=True) for t in active_tokens) / len(active_tokens), 2
    ) if active_tokens else None

    hour_of_day = (
        utcnow_naive()
        + timedelta(hours=5, minutes=30)
    ).hour

    predictions = []

    for index, token in enumerate(active_tokens):

        patients_ahead = index

        ahead_tokens = active_tokens[:index]

        if token.status == "In Progress":
            patients_ahead = 0
            estimated_wait = 0
            prediction_method = "queue_rule"
        else:
            estimated_wait, prediction_method = (
                calculate_queue_prediction(
                    ahead_tokens, hour_of_day, demo=True
                )
            )

        predictions.append({
            "token_id": token.id,
            "token_number": token.token_number,
            "status": token.status,
            "priority": token.priority,
            "patients_ahead": patients_ahead,
            "estimated_wait_minutes": estimated_wait,
            "prediction_method": prediction_method,
            "consultation_duration_minutes": round(
                sum(get_consultation_duration(t, demo=True) for t in ahead_tokens) / len(ahead_tokens), 2
            ) if ahead_tokens and token.status == "Waiting" else None
        })

    waiting_count = sum(
        1 for token in active_tokens
        if token.status == "Waiting"
    )

    emergency_count = sum(
        1 for token in active_tokens
        if token.status == "Waiting"
        and token.priority == "Emergency"
    )

    in_progress_count = sum(
        1 for token in active_tokens
        if token.status == "In Progress"
    )

    metrics_file = (
        Path(__file__).resolve().parent
        / "ml"
        / "model_metrics.json"
    )

    model_metrics = None

    try:
        with metrics_file.open(
            "r", encoding="utf-8"
        ) as file:
            model_metrics = json.load(file)

    except (OSError, ValueError):
        app.logger.warning(
            "ML model metrics unavailable"
        )

    return jsonify({
        "hospital_id": hospital.id,
        "hospital_name": hospital.name + " (DEMO)",
        "demo": True,
        "algorithm": "Random Forest Regression",
        "prediction_source": "synthetic_demo",
        "waiting_count": waiting_count,
        "emergency_count": emergency_count,
        "in_progress_count": in_progress_count,
        "avg_consultation_minutes": avg_consultation_minutes,
        "consultation_duration_source": "configured_doctors_with_demo_default",
        "predictions": predictions,
        "model_metrics": model_metrics,
        "disclaimer": (
            "Model trained on synthetic data. "
            "Actual waiting time may vary."
        )
    }), 200


@app.route("/api/queue/<int:token_id>/priority", methods=["PATCH"])
def update_token_priority(token_id):
    user, error = authorize_user("admin")

    if error is not None:
        return error

    if user is None:
        return jsonify({"error": "Unauthorized"}), 401

    try:
        begin_write_transaction()

    except OperationalError:
        db.session.rollback()
        return jsonify({
            "error": "Queue is busy. Please retry."
        }), 503

    token = db.session.get(QueueToken, token_id)

    if token is None:
        db.session.rollback()
        return jsonify({"error": "Token not found"}), 404

    hospital = db.session.get(Hospital, token.hospital_id)

    if hospital is None:
        db.session.rollback()
        return jsonify({"error": "Hospital not found"}), 404

    if hospital.admin_id != user.id:
        db.session.rollback()
        return jsonify({"error": "Access denied to this hospital"}), 403

    if not hospital.is_verified:
        db.session.rollback()
        return jsonify({"error": "Hospital is not verified"}), 403

    if token.status != "Waiting":
        db.session.rollback()
        return jsonify({
            "error": "Only waiting tokens can change priority"
        }), 400

    data = request.get_json(silent=True)

    if not isinstance(data, dict):
        db.session.rollback()
        return jsonify({"error": "Invalid request data"}), 400

    new_priority = data.get("priority")

    if new_priority not in ["Normal", "Emergency"]:
        db.session.rollback()
        return jsonify({"error": "Invalid priority"}), 400

    old_priority = token.priority

    try:
        updated = QueueToken.query.filter_by(
            id=token_id,
            status="Waiting",
            priority=old_priority
        ).update({
            "priority": new_priority
        })

        if updated != 1:
            db.session.rollback()
            return jsonify({
                "error": "Token changed. Refresh and retry."
            }), 409

        db.session.commit()

    except Exception:
        db.session.rollback()
        return jsonify({
            "error": "Priority update failed"
        }), 500

    return jsonify({
        "message": "Token priority updated successfully",
        "token_id": token_id,
        "token_number": token.token_number,
        "previous_priority": old_priority,
        "priority": token.priority
    }), 200
@app.route("/api/queue/<int:token_id>/status", methods=["PATCH"])
def update_token_status(token_id):
    user, error = authorize_user("admin")

    if error is not None:
        return error

    if user is None:
        return jsonify({
            "error": "Unauthorized"
        }), 401

    try:
        begin_write_transaction()

    except OperationalError:
        db.session.rollback()
        return jsonify({
            "error": "Queue is busy. Please retry."
        }), 503

    token = db.session.get(QueueToken, token_id)

    if token is None:
        db.session.rollback()
        return jsonify({
            "error": "Token not found"
        }), 404

    hospital = db.session.get(
        Hospital, token.hospital_id
    )

    if hospital is None:
        db.session.rollback()
        return jsonify({
            "error": "Hospital not found"
        }), 404

    if hospital.admin_id != user.id:
        db.session.rollback()
        return jsonify({
            "error": "Access denied to this hospital"
        }), 403

    if not hospital.is_verified:
        db.session.rollback()
        return jsonify({
            "error": "Hospital is not verified"
        }), 403

    data = request.get_json(silent=True)

    if not isinstance(data, dict):
        db.session.rollback()
        return jsonify({
            "error": "Invalid request data"
        }), 400

    new_status = data.get("status")

    allowed_transitions = {
        "Waiting": ["In Progress", "Cancelled"],
        "In Progress": ["Completed", "Cancelled"],
        "Completed": [],
        "Cancelled": []
    }

    old_status = token.status

    if new_status not in allowed_transitions.get(
        old_status, []
    ):
        db.session.rollback()
        return jsonify({
            "error": "Invalid status transition",
            "current_status": old_status
        }), 400

    if new_status == "In Progress":

        ongoing_token = QueueToken.query.filter_by(
            hospital_id=token.hospital_id,
            status="In Progress"
        ).first()

        if ongoing_token is not None:
            db.session.rollback()
            return jsonify({
                "error": "Another consultation is already in progress"
            }), 409

        waiting_tokens = QueueToken.query.filter_by(
            hospital_id=token.hospital_id,
            status="Waiting"
        ).all()

        waiting_tokens.sort(
            key=lambda item: (
                0 if item.priority == "Emergency" else 1,
                item.token_number
            )
        )

        if not waiting_tokens or waiting_tokens[0].id != token.id:
            db.session.rollback()
            return jsonify({
                "error": "Please follow the priority queue order"
            }), 409
    update_data = {
        QueueToken.status: new_status
    }

    if new_status == "In Progress":
        update_data[QueueToken.started_at] = utcnow_naive()

    elif new_status == "Completed":
        update_data[QueueToken.completed_at] = utcnow_naive()

    try:
        updated = QueueToken.query.filter_by(
            id=token_id,
            status=old_status
        ).update(update_data)

        if updated != 1:
            db.session.rollback()
            return jsonify({
                "error": "Token status changed. Refresh and retry."
            }), 409

        db.session.commit()

    except IntegrityError:
        db.session.rollback()
        return jsonify({
            "error": "Consultation conflict. Refresh the queue and retry."
        }), 409

    except OperationalError:
        db.session.rollback()
        return jsonify({
            "error": "Database is busy. Please retry."
        }), 503

    except Exception:
        db.session.rollback()
        return jsonify({
            "error": "Status update failed"
        }), 500

    return jsonify({
        "message": "Token status updated successfully",
        "token_id": token.id,
        "token_number": token.token_number,
        "previous_status": old_status,
        "status": token.status
    }), 200
@app.route("/api/queue/my-tokens", methods=["GET"])
def get_my_tokens():

    user, error = authorize_user("patient")

    if error is not None:
        return error

    if user is None:
        return jsonify({
            "error": "Unauthorized"
        }), 401

    patient = Patient.query.filter_by(
        user_id=user.id
    ).first()

    if patient is None:
        return jsonify({
            "error": "Patient profile not found"
        }), 404

    tokens = (
        QueueToken.query
        .filter_by(patient_id=patient.id)
        .order_by(QueueToken.id.desc())
        .all()
    )

    result = []

    for token in tokens:

        hospital = db.session.get(
            Hospital, token.hospital_id
        )

        department = (
            db.session.get(Department, token.department_id)
            if token.department_id is not None
            else None
        )

        doctor = (
            db.session.get(Doctor, token.doctor_id)
            if token.doctor_id is not None
            else None
        )

        patients_ahead = None
        estimated_wait_minutes = None
        prediction_method = None
        consultation_duration_minutes = None

        if token.status == "Waiting":
            active_tokens = QueueToken.query.filter(
                QueueToken.hospital_id == token.hospital_id,
                QueueToken.status.in_(["Waiting", "In Progress"])
            ).all()

            active_tokens.sort(
                key=lambda item: (
                    0 if item.status == "In Progress"
                    else 1 if item.priority == "Emergency"
                    else 2,
                    item.token_number
                )
            )

            patients_ahead = next(
                (
                    index
                    for index, item in enumerate(active_tokens)
                    if item.id == token.id
                ),
                None
            )

            if patients_ahead is not None:

                ahead_tokens = active_tokens[:patients_ahead]

                hour_of_day = (
                    utcnow_naive()
                    + timedelta(hours=5, minutes=30)
                ).hour

                if ahead_tokens:
                    consultation_duration_minutes = round(
                        get_average_consultation_duration(ahead_tokens), 2
                    )

                estimated_wait_minutes, prediction_method = (
                    calculate_queue_prediction(
                        ahead_tokens, hour_of_day
                    )
                )

        elif token.status == "In Progress":
            patients_ahead = 0
            estimated_wait_minutes = 0
            prediction_method = "queue_rule"

        result.append({
            "token_id": token.id,
            "token_number": token.token_number,
            "hospital_id": token.hospital_id,
            "hospital_name": hospital.name if hospital else None,
            "department_id": token.department_id,
            "department_name": department.name if department else None,
            "doctor_id": token.doctor_id,
            "doctor_name": doctor.name if doctor else None,
            "status": token.status,
            "priority": token.priority,
            "patients_ahead": patients_ahead,
            "estimated_wait_minutes": estimated_wait_minutes,
            "prediction_source": "synthetic_demo",
            "prediction_method": prediction_method,
            "consultation_duration_minutes": consultation_duration_minutes
        })

    return jsonify(result)
@app.route("/api/demo/hospital/enable", methods=["POST"])
def enable_demo_hospital():
    user, error = authorize_user("patient")
    if error is not None:
        return error
    if user is None:
        return jsonify({"error": "Unauthorized"}), 401

    data = request.get_json(silent=True)
    if not isinstance(data, dict):
        return jsonify({"error": "Invalid request data"}), 400
    if data.get("confirmed") is not True:
        return jsonify({
            "error": "Explicit demo booking confirmation is required"
        }), 400

    place_id = data.get("place_id")
    name = data.get("name")
    if not isinstance(place_id, str) or not place_id.strip():
        return jsonify({"error": "Invalid hospital provider identifier"}), 400
    if not isinstance(name, str) or not name.strip():
        return jsonify({"error": "Invalid hospital name"}), 400

    latitude = data.get("latitude")
    longitude = data.get("longitude")
    if (
        not isinstance(latitude, (int, float))
        or isinstance(latitude, bool)
        or not isinstance(longitude, (int, float))
        or isinstance(longitude, bool)
    ):
        return jsonify({"error": "Invalid hospital coordinates"}), 400
    if not -90 <= latitude <= 90 or not -180 <= longitude <= 180:
        return jsonify({"error": "Invalid hospital coordinates"}), 400

    try:
        begin_write_transaction()
        demo_hospital = DemoHospital.query.filter_by(place_id=place_id.strip()).first()
        if demo_hospital is None:
            demo_hospital = DemoHospital()
            demo_hospital.place_id = place_id.strip()
            demo_hospital.name = " ".join(name.split())[:150]
            demo_hospital.address = str(
                data.get("address") or "Address unavailable"
            )[:250]
            demo_hospital.latitude = float(latitude)
            demo_hospital.longitude = float(longitude)
            db.session.add(demo_hospital)
            db.session.flush()

            demo_departments = [
                ("General Medicine", "Synthetic demonstration department"),
                ("Emergency", "Synthetic emergency-priority simulation"),
                ("Cardiology", "Synthetic demonstration department"),
                ("Pediatrics", "Synthetic demonstration department")
            ]
            for department_name, description in demo_departments:
                department = DemoDepartment()
                department.hospital_id = demo_hospital.id
                department.name = department_name
                department.description = description
                db.session.add(department)
                db.session.flush()

                if department_name == "Emergency":
                    doctor_name = "Demo Emergency Physician"
                elif department_name == "Cardiology":
                    doctor_name = "Demo Cardiologist"
                elif department_name == "Pediatrics":
                    doctor_name = "Demo Pediatrician"
                else:
                    doctor_name = "Demo General Physician"

                doctor = DemoDoctor()
                doctor.department_id = department.id
                doctor.name = doctor_name
                doctor.specialization = f"Demo {department_name}"
                doctor.qualification = "Synthetic demonstration profile"
                doctor.avg_consultation_minutes = 10
                doctor.is_available = True
                db.session.add(doctor)

        db.session.commit()
        return jsonify({
            "demo_hospital_id": demo_hospital.id,
            "notice": "College Demonstration — This is a simulated booking. No actual hospital appointment has been scheduled."
        }), 200
    except Exception:
        db.session.rollback()
        app.logger.exception("Demo hospital enable failed")
        return jsonify({"error": "Unable to enable demo booking"}), 500


@app.route("/api/demo/departments/<int:hospital_id>", methods=["GET"])
def get_demo_departments(hospital_id):
    _, error = authorize_user("patient")
    if error is not None:
        return error

    demo_hospital = db.session.get(DemoHospital, hospital_id)
    if demo_hospital is None:
        return jsonify({"error": "Demo hospital not found"}), 404

    departments = DemoDepartment.query.filter_by(hospital_id=hospital_id, is_active=True).order_by(DemoDepartment.name).all()
    return jsonify([
        {
            "department_id": department.id,
            "name": department.name,
            "description": department.description,
            "is_active": True,
            "demo": True
        }
        for department in departments
    ]), 200


@app.route("/api/demo/doctors/<int:department_id>", methods=["GET"])
def get_demo_doctors(department_id):
    _, error = authorize_user("patient")
    if error is not None:
        return error

    department = db.session.get(DemoDepartment, department_id)

    if department is None or not department.is_active:
        return jsonify({"error": "Demo department unavailable"}), 404

    doctors = DemoDoctor.query.filter_by(
        department_id=department_id,
        is_available=True
    ).order_by(DemoDoctor.name).all()
    return jsonify([
        {
            "doctor_id": doctor.id,
            "name": doctor.name,
            "specialization": doctor.specialization,
            "qualification": doctor.qualification,
            "experience_years": 0,
            "avg_consultation_minutes": doctor.avg_consultation_minutes,
            "is_available": True,
            "demo": True
        }
        for doctor in doctors
    ]), 200


@app.route("/api/demo/queue", methods=["POST"])
def create_demo_queue_token():
    user, error = authorize_user("patient")
    if error is not None:
        return error
    if user is None:
        return jsonify({"error": "Unauthorized"}), 401

    data = request.get_json(silent=True)
    if not isinstance(data, dict) or data.get("confirmed") is not True:
        return jsonify({"error": "Explicit demo booking confirmation is required"}), 400

    hospital_id = data.get("demo_hospital_id")
    department_id = data.get("department_id")
    doctor_id = data.get("doctor_id")
    if type(hospital_id) is not int or type(department_id) is not int or type(doctor_id) is not int:
        return jsonify({"error": "Invalid demo booking selection"}), 400

    try:
        begin_write_transaction()
        patient = Patient.query.filter_by(user_id=user.id).first()
        if patient is None:
            return jsonify({"error": "Patient profile not found"}), 404

        department = db.session.get(DemoDepartment, department_id)
        doctor = db.session.get(DemoDoctor, doctor_id)
        if department is None or department.hospital_id != hospital_id:
            return jsonify({"error": "Demo department does not belong to this hospital"}), 400
        if not department.is_active:
            return jsonify({"error": "Selected demo department is inactive"}), 409

        if doctor is None or doctor.department_id != department_id or not doctor.is_available:
            return jsonify({"error": "Demo doctor is unavailable"}), 409

        existing = DemoQueueToken.query.filter(
            DemoQueueToken.patient_id == patient.id,
            DemoQueueToken.hospital_id == hospital_id,
            DemoQueueToken.status.in_(["Waiting", "In Progress"])
        ).first()
        if existing:
            return jsonify({
                "error": "You already have an active demo token",
                "token_number": existing.token_number,
                "status": existing.status
            }), 409

        last_token = DemoQueueToken.query.filter_by(hospital_id=hospital_id).order_by(DemoQueueToken.token_number.desc()).first()
        token_number = 1 if last_token is None else last_token.token_number + 1
        token = DemoQueueToken()
        token.patient_id = patient.id
        token.hospital_id = hospital_id
        token.department_id = department_id
        token.doctor_id = doctor_id
        token.token_number = token_number
        token.status = "Waiting"
        token.priority = (
            "Emergency" if data.get("emergency") is True else "Normal"
        )
        db.session.add(token)
        db.session.flush()

        patients_ahead = DemoQueueToken.query.filter(
            DemoQueueToken.hospital_id == hospital_id,
            DemoQueueToken.status == "Waiting",
            DemoQueueToken.token_number < token_number
        ).count()
        estimated_wait = patients_ahead * doctor.avg_consultation_minutes
        db.session.commit()
        return jsonify({
            "message": "Demo queue token created",
            "token_id": token.id,
            "token_number": token.token_number,
            "status": token.status,
            "priority": token.priority,
            "estimated_waiting_minutes": estimated_wait,
            "prediction_method": "Synthetic Rule-Based Demo Estimate",
            "demo": True,
            "notice": "College Demonstration — This is a simulated booking. No actual hospital appointment has been scheduled."
        }), 201
    except IntegrityError:
        db.session.rollback()
        return jsonify({"error": "Duplicate demo booking or booking conflict"}), 409
    except Exception:
        db.session.rollback()
        app.logger.exception("Demo queue booking failed")
        return jsonify({"error": "Unable to create demo queue token"}), 500


@app.route("/api/demo/queue/my-tokens", methods=["GET"])
def get_my_demo_tokens():
    from datetime import datetime, timezone, timedelta

    user, error = authorize_user("patient")
    if error is not None:
        return error
    if user is None:
        return jsonify({"error": "Unauthorized"}), 401

    patient = Patient.query.filter_by(user_id=user.id).first()
    if patient is None:
        return jsonify([]), 200

    tokens = DemoQueueToken.query.filter_by(
        patient_id=patient.id
    ).order_by(DemoQueueToken.created_at.desc()).all()

    hour = datetime.now(
        timezone(timedelta(hours=5, minutes=30))
    ).hour

    result = []

    def queue_order(token):
        rank = (
            0 if token.status == "In Progress"
            else 1 if token.priority == "Emergency"
            else 2
        )
        return rank, token.token_number

    for token in tokens:
        hospital = db.session.get(DemoHospital, token.hospital_id)
        department = db.session.get(DemoDepartment, token.department_id)
        doctor = db.session.get(DemoDoctor, token.doctor_id)

        patients_ahead = None
        estimated_wait = None
        prediction_method = None
        duration = None

        if token.status in ("Waiting", "In Progress"):
            queue = DemoQueueToken.query.filter(
                DemoQueueToken.hospital_id == token.hospital_id,
                DemoQueueToken.status.in_(["Waiting", "In Progress"])
            ).all()

            ahead = [
                item for item in queue
                if item.id != token.id
                and queue_order(item) < queue_order(token)
            ]

            if token.status == "In Progress":
                ahead = []

            patients_ahead = len(ahead)

            estimated_wait, prediction_method = calculate_queue_prediction(
                ahead, hour, demo=True
            )

            if ahead:
                duration = round(
                    sum(
                        get_consultation_duration(item, demo=True)
                        for item in ahead
                    ) / len(ahead), 2
                )

        result.append({
            "token_id": token.id,
            "token_number": token.token_number,
            "status": token.status,
            "priority": token.priority,
            "hospital_name": hospital.name if hospital else "Demo Hospital",
            "department_name": department.name if department else "Demo Department",
            "doctor_name": doctor.name if doctor else "Demo Doctor",
            "patients_ahead": patients_ahead,
            "estimated_wait_minutes": estimated_wait,
            "prediction_method": prediction_method,
            "consultation_duration_minutes": duration,
            "demo": True
        })

    return jsonify(result), 200


@app.route("/api/admin/demo/queues", methods=["GET"])
def get_admin_demo_queues():
    user, error = authorize_user("admin")
    if error is not None:
        return error

    if user is None:
        return jsonify({"error": "Unauthorized"}), 401

    registered = Hospital.query.filter_by(
        admin_id=user.id
    ).all()

    place_ids = [
        h.place_id for h in registered if h.place_id
    ]

    hospitals = DemoHospital.query.filter(
        DemoHospital.place_id.in_(place_ids)
    ).all()

    hospital_ids = [h.id for h in hospitals]

    tokens = DemoQueueToken.query.filter(
        DemoQueueToken.hospital_id.in_(hospital_ids)
    ).order_by(
        DemoQueueToken.created_at.desc()
    ).limit(200).all()
    result = []
    for token in tokens:
        hospital = db.session.get(DemoHospital, token.hospital_id)
        department = db.session.get(DemoDepartment, token.department_id)
        doctor = db.session.get(DemoDoctor, token.doctor_id)
        result.append({
            "token_id": token.id,
            "token_number": token.token_number,
            "status": token.status,
            "priority": token.priority,
            "hospital_name": hospital.name if hospital else "Demo Hospital",
            "department_name": department.name if department else "Demo Department",
            "doctor_name": doctor.name if doctor else "Demo Doctor",
            "demo": True
        })
    return jsonify(result), 200


@app.route("/api/nearby-hospitals", methods=["GET"])
def nearby_hospitals():
    try:
        lat_value = request.args.get("lat")
        lon_value = request.args.get("lon")
        if lat_value is None or lon_value is None:
            return jsonify({"error": "Invalid location parameters"}), 400
        lat = float(lat_value)
        lon = float(lon_value)
        radius = int(request.args.get("radius", 5))

        if not (-90 <= lat <= 90 and -180 <= lon <= 180):
            return jsonify({"error": "Invalid coordinates"}), 400

        if radius not in [5, 10, 15, 25]:
            return jsonify({"error": "Invalid search radius"}), 400

    except (TypeError, ValueError):
        return jsonify({"error": "Invalid location parameters"}), 400

    if not GEOAPIFY_API_KEY:
        return jsonify({"error": "API key not configured"}), 500

    try:
        response = requests.get(
            "https://api.geoapify.com/v2/places",
            params={
                "categories": "healthcare.hospital",
                "filter": f"circle:{lon},{lat},{radius * 1000}",
                "bias": f"proximity:{lon},{lat}",
                "limit": 100,
                "apiKey": GEOAPIFY_API_KEY
            },
            timeout=30
        )

        response.raise_for_status()
        data = response.json()

        hospitals = []
        seen = set()
        connected_place_ids = {
            place_id
            for (place_id,) in db.session.query(Hospital.place_id).filter(
                Hospital.is_verified.is_(True),
                Hospital.place_id.isnot(None)
            ).all()
        }

        for feature in data.get("features", []):
            props = feature.get("properties", {})

            name = props.get("name")
            hospital_lat = props.get("lat")
            hospital_lon = props.get("lon")
            place_id = props.get("place_id")

            if (
                not isinstance(name, str)
                or not name.strip()
                or not isinstance(hospital_lat, (int, float))
                or isinstance(hospital_lat, bool)
                or not isinstance(hospital_lon, (int, float))
                or isinstance(hospital_lon, bool)
                or not math.isfinite(hospital_lat)
                or not math.isfinite(hospital_lon)
                or not -90 <= hospital_lat <= 90
                or not -180 <= hospital_lon <= 180
            ):
                continue

            if not place_id or place_id in seen:
                continue

                        # Filter incorrectly classified places
            name_lower = name.lower()

            excluded_words = [
                "commissioner of police",
                "police station",
                "police office",
                "demo hospital",
                "test hospital"
            ]

            if any(word in name_lower for word in excluded_words):
                continue

            seen.add(place_id)

            dlat = math.radians(hospital_lat - lat)
            dlon = math.radians(hospital_lon - lon)

            a = (
                math.sin(dlat / 2) ** 2
                + math.cos(math.radians(lat))
                * math.cos(math.radians(hospital_lat))
                * math.sin(dlon / 2) ** 2
            )

            a = min(1, max(0, a))
            distance = 6371 * 2 * math.asin(math.sqrt(a))

            if distance > radius:
                continue

            raw = props.get("datasource", {}).get("raw", {})

            hospitals.append({
                "place_id": place_id,
                "name": name,
                "latitude": hospital_lat,
                "longitude": hospital_lon,
                "address": props.get(
                    "formatted", "Address unavailable"
                ),
                "phone": raw.get(
                    "contact:phone",
                    raw.get("phone", "Unavailable")
                ),
                "distance_km": round(distance, 2),
                "booking_status": (
                    "connected"
                    if place_id in connected_place_ids
                    else "demo_available"
                )
            })

        hospitals.sort(key=lambda h: h["distance_km"])

        return jsonify({
            "source": "Geoapify / OpenStreetMap",
            "radius_km": radius,
            "count": len(hospitals),
            "hospitals": hospitals
        })

    except requests.RequestException as error:
        print("GEOAPIFY API ERROR:", type(error).__name__, flush=True)

        return jsonify({
            "error": "Hospital discovery service unavailable. Please try again."
        }), 503

    except (ValueError, TypeError):
        return jsonify({
            "error": "Invalid hospital data received"
        }), 502
@app.route("/api/search-location", methods=["GET"])
def search_location():
    query = request.args.get("query", "").strip()

    if len(query) < 3:
        return jsonify({"error": "Enter at least 3 characters"}), 400

    if not GEOAPIFY_API_KEY:
        return jsonify({"error": "API key not configured"}), 500

    try:
        response = requests.get(
            "https://api.geoapify.com/v1/geocode/autocomplete",
            params={
                "text": query,
                "limit": 5,
                "apiKey": GEOAPIFY_API_KEY
            },
            timeout=15
        )

        response.raise_for_status()
        data = response.json()

        locations = []

        for feature in data.get("features", []):
            props = feature.get("properties", {})

            locations.append({
                "address": props.get("formatted"),
                "latitude": props.get("lat"),
                "longitude": props.get("lon")
            })

        return jsonify({"locations": locations})

    except requests.RequestException:
        return jsonify({
            "error": "Location search unavailable"
        }), 503
@app.route("/api/register", methods=["POST"])
def register_user():
    data = request.get_json(silent=True)

    if not isinstance(data, dict):
        return jsonify({"error": "Invalid request"}), 400

    name = data.get("name", "")
    email = data.get("email", "")
    password = data.get("password", "")

    if not all(isinstance(value, str)
               for value in [name, email, password]):
        return jsonify({"error": "Invalid input"}), 400

    name = name.strip()
    email = email.strip().lower()

    if not name or not email or not password:
        return jsonify({
            "error": "All fields are required"
        }), 400

    if len(name) > 100 or len(email) > 150 or "@" not in email:
        return jsonify({
            "error": "Invalid name or email"
        }), 400

    if not 8 <= len(password) <= 128:
        return jsonify({
            "error": "Password must contain 8 to 128 characters"
        }), 400

    existing_user = User.query.filter_by(email=email).first()

    if existing_user:
        return jsonify({
            "error": "Email already registered"
        }), 409

    new_user = User()
    new_user.name = name
    new_user.email = email
    new_user.password_hash = generate_password_hash(password)
    new_user.role = "patient"

    try:
        db.session.add(new_user)
        db.session.commit()
    except IntegrityError:
        db.session.rollback()
        return jsonify({
            "error": "Email already registered"
        }), 409
    except Exception:
        db.session.rollback()
        return jsonify({
            "error": "Unable to register account"
        }), 500

    return jsonify({
        "message": "Registration successful",
        "user_id": new_user.id,
        "role": new_user.role
    }), 201
@app.route("/api/login", methods=["POST"])
def login_user():
    data = request.get_json(silent=True)

    if not isinstance(data, dict):
        return jsonify({"error": "Invalid request"}), 400

    email = data.get("email", "")
    password = data.get("password", "")

    if not isinstance(email, str) or not isinstance(password, str):
        return jsonify({"error": "Invalid input"}), 400

    email = email.strip().lower()

    if not email or not password:
        return jsonify({
            "error": "Email and password are required"
        }), 400

    user = User.query.filter_by(email=email).first()

    if not user or not check_password_hash(user.password_hash, password):
        return jsonify({
            "error": "Invalid email or password"
        }), 401

    token = secrets.token_urlsafe(32)
    token_hash = hashlib.sha256(token.encode()).hexdigest()

    new_session = AuthSession()
    new_session.user_id = user.id
    new_session.token_hash = token_hash
    new_session.expires_at = utcnow_naive() + timedelta(hours=24)
    new_session.revoked = False

    try:
        db.session.add(new_session)
        db.session.commit()
    except Exception:
        db.session.rollback()
        return jsonify({
            "error": "Unable to create session"
        }), 500

    return jsonify({
        "message": "Login successful",
        "user_id": user.id,
        "name": user.name,
        "email": user.email,
        "role": user.role,
        "token": token,
        "expires_in": 86400
    }), 200
def get_authenticated_session():
    auth_header = request.headers.get("Authorization", "")
    parts = auth_header.split()

    if len(parts) != 2 or parts[0].lower() != "bearer":
        return None

    token = parts[1]
    token_hash = hashlib.sha256(token.encode()).hexdigest()

    session = AuthSession.query.filter_by(
        token_hash=token_hash,
        revoked=False
    ).first()

    if not session:
        return None

    if session.expires_at <= utcnow_naive():
        return None

    return session

def authorize_user(required_role=None):
    session = get_authenticated_session()

    if not session:
        return None, (jsonify({
            "error": "Invalid or expired session"
        }), 401)

    user = db.session.get(User, session.user_id)

    if not user:
        return None, (jsonify({
            "error": "User not found"
        }), 401)

    if required_role and user.role != required_role:
        return None, (jsonify({
            "error": "Access denied"
        }), 403)

    return user, None
@app.route("/api/me", methods=["GET"])
def get_current_user():
    session = get_authenticated_session()

    if not session:
        return jsonify({
            "error": "Invalid or expired session"
        }), 401

    user = db.session.get(User, session.user_id)

    if not user:
        return jsonify({
            "error": "User not found"
        }), 401

    return jsonify({
        "user_id": user.id,
        "name": user.name,
        "email": user.email,
        "role": user.role
    }), 200
@app.route("/api/logout", methods=["POST"])
def logout_user():
    session = get_authenticated_session()

    if not session:
        return jsonify({
            "error": "Invalid or expired session"
        }), 401

    try:
        session.revoked = True
        db.session.commit()
    except Exception:
        db.session.rollback()
        return jsonify({
            "error": "Unable to logout"
        }), 500

    return jsonify({
        "message": "Logout successful"
    }), 200
@app.route("/api/admin/check", methods=["GET"])
def admin_access_check():
    user, error = authorize_user("admin")

    if error is not None:
        return error

    if user is None:
        return jsonify({"error": "Unauthorized"}), 401

    return jsonify({
        "message": "Admin access granted",
        "user_id": user.id,
        "role": user.role
    }), 200

# ==================================================
# DEPARTMENT MANAGEMENT APIs
# ==================================================

def department_to_dict(department):
    return {
        "department_id": department.id,
        "hospital_id": department.hospital_id,
        "name": department.name,
        "description": department.description,
        "is_active": department.is_active
    }


def authorize_department_hospital(hospital_id):

    user, error = authorize_user("admin")

    if error is not None:
        return None, error

    if user is None:
        return None, (jsonify({"error": "Unauthorized"}), 401)

    hospital = db.session.get(Hospital, hospital_id)

    if hospital is None:
        return None, (
            jsonify({"error": "Hospital not found"}), 404
        )

    if hospital.admin_id != user.id:
        return None, (
            jsonify({"error": "Access denied"}), 403
        )

    if not hospital.is_verified:
        return None, (
            jsonify({
                "error": "Hospital approval required"
            }), 403
        )

    return hospital, None


# CREATE DEPARTMENT

@app.route("/api/admin/departments", methods=["POST"])
def create_department():

    _, error = authorize_user("admin")

    if error is not None:
        return error

    data = request.get_json(silent=True)

    if not isinstance(data, dict):
        return jsonify({"error": "Invalid request"}), 400

    hospital_id = data.get("hospital_id")
    name = data.get("name")
    description = data.get("description", "")

    if type(hospital_id) is not int or hospital_id <= 0:
        return jsonify({
            "error": "Invalid hospital ID"
        }), 400

    _, error = authorize_department_hospital(
        hospital_id
    )

    if error is not None:
        return error

    if not isinstance(name, str):
        return jsonify({
            "error": "Department name is required"
        }), 400

    name = " ".join(name.split())

    if not name or len(name) > 100:
        return jsonify({
            "error": "Department name must contain 1-100 characters"
        }), 400

    if not isinstance(description, str):
        return jsonify({
            "error": "Invalid description"
        }), 400

    description = description.strip()

    if len(description) > 500:
        return jsonify({
            "error": "Description is too long"
        }), 400

    try:

        begin_write_transaction()

        existing = Department.query.filter(
            Department.hospital_id == hospital_id,
            db.func.lower(Department.name) == name.lower()
        ).first()

        if existing:
            db.session.rollback()
            return jsonify({
                "error": "Department already exists"
            }), 409

        department = Department()
        department.hospital_id = hospital_id
        department.name = name
        department.description = description
        department.is_active = True

        db.session.add(department)
        db.session.commit()

        return jsonify({
            "message": "Department created successfully",
            "department": department_to_dict(department)
        }), 201

    except IntegrityError:
        db.session.rollback()
        return jsonify({
            "error": "Department already exists"
        }), 409

    except OperationalError:
        db.session.rollback()
        return jsonify({
            "error": "Database busy. Please try again."
        }), 503

    except Exception:
        db.session.rollback()
        app.logger.exception("Department creation failed")
        return jsonify({
            "error": "Unable to create department"
        }), 500


# ADMIN DEPARTMENT LIST

@app.route(
    "/api/admin/departments/<int:hospital_id>",
    methods=["GET"]
)
def get_admin_departments(hospital_id):

    _, error = authorize_department_hospital(
        hospital_id
    )

    if error is not None:
        return error

    departments = Department.query.filter_by(
        hospital_id=hospital_id
    ).order_by(Department.name.asc()).all()

    return jsonify([
        department_to_dict(department)
        for department in departments
    ])


# UPDATE DEPARTMENT

@app.route(
    "/api/admin/departments/<int:department_id>",
    methods=["PATCH"]
)
def update_department(department_id):

    _, error = authorize_user("admin")

    if error is not None:
        return error

    department = db.session.get(
        Department, department_id
    )

    if department is None:
        return jsonify({
            "error": "Department not found"
        }), 404

    _, error = authorize_department_hospital(
        department.hospital_id
    )

    if error is not None:
        return error

    data = request.get_json(silent=True)

    if not isinstance(data, dict) or not data:
        return jsonify({"error": "Invalid request"}), 400

    allowed_fields = {
        "name", "description", "is_active"
    }

    if set(data) - allowed_fields:
        return jsonify({
            "error": "Unsupported update fields"
        }), 400

    name = data.get("name", department.name)
    description = data.get(
        "description", department.description or ""
    )
    is_active = data.get(
        "is_active", department.is_active
    )

    if not isinstance(name, str):
        return jsonify({"error": "Invalid name"}), 400

    name = " ".join(name.split())

    if not name or len(name) > 100:
        return jsonify({"error": "Invalid name"}), 400

    if not isinstance(description, str):
        return jsonify({
            "error": "Invalid description"
        }), 400

    description = description.strip()

    if len(description) > 500:
        return jsonify({
            "error": "Description is too long"
        }), 400

    if type(is_active) is not bool:
        return jsonify({
            "error": "is_active must be true or false"
        }), 400

    try:

        begin_write_transaction()

        duplicate = Department.query.filter(
            Department.hospital_id == department.hospital_id,
            db.func.lower(Department.name) == name.lower(),
            Department.id != department_id
        ).first()

        if duplicate:
            db.session.rollback()
            return jsonify({
                "error": "Department name already exists"
            }), 409

        department.name = name
        department.description = description
        department.is_active = is_active

        db.session.commit()

        return jsonify({
            "message": "Department updated successfully",
            "department": department_to_dict(department)
        })

    except IntegrityError:
        db.session.rollback()
        return jsonify({
            "error": "Department name already exists"
        }), 409

    except OperationalError:
        db.session.rollback()
        return jsonify({
            "error": "Database busy. Please try again."
        }), 503

    except Exception:
        db.session.rollback()
        app.logger.exception("Department update failed")
        return jsonify({
            "error": "Unable to update department"
        }), 500


# PATIENT DEPARTMENT LIST

@app.route(
    "/api/hospitals/<int:hospital_id>/departments",
    methods=["GET"]
)
def get_patient_departments(hospital_id):

    _, error = authorize_user("patient")

    if error is not None:
        return error

    hospital = db.session.get(Hospital, hospital_id)

    if hospital is None:
        return jsonify({
            "error": "Hospital not found"
        }), 404

    if not hospital.is_verified or hospital.admin_id is None:
        return jsonify({
            "error": "Hospital is not connected"
        }), 403

    departments = Department.query.filter_by(
        hospital_id=hospital_id,
        is_active=True
    ).order_by(Department.name.asc()).all()

    return jsonify([
        department_to_dict(department)
        for department in departments
    ])




def doctor_to_dict(doctor):
    return {
        "doctor_id": doctor.id,
        "department_id": doctor.department_id,
        "name": doctor.name,
        "specialization": doctor.specialization,
        "qualification": doctor.qualification,
        "experience_years": doctor.experience_years,
        "avg_consultation_minutes": doctor.avg_consultation_minutes,
        "is_available": doctor.is_available
    }


def authorize_doctor_department(department_id):

    user, error = authorize_user("admin")

    if error is not None:
        return None, error

    if user is None:
        return None, (jsonify({"error": "Unauthorized"}), 401)

    department = db.session.get(
        Department, department_id
    )

    if department is None:
        return None, (
            jsonify({"error": "Department not found"}), 404
        )

    _, error = authorize_department_hospital(
        department.hospital_id
    )

    if error is not None:
        return None, error

    return department, None


def validate_doctor_data(data, doctor=None):

    defaults = {
        "name": "",
        "specialization": "",
        "qualification": "",
        "experience_years": 0,
        "avg_consultation_minutes": 10,
        "is_available": True
    }

    if doctor is not None:
        for field in defaults:
            defaults[field] = getattr(doctor, field)

    values = {}

    for field in defaults:
        values[field] = data.get(field, defaults[field])

    for field in [
        "name", "specialization", "qualification"
    ]:

        value = values[field]

        if field == "qualification" and value is None:
            value = ""

        if not isinstance(value, str):
            raise ValueError(f"Invalid {field}")

        value = " ".join(value.split())

        if len(value) > 150:
            raise ValueError(f"{field} is too long")

        if field != "qualification" and not value:
            raise ValueError(f"{field} is required")

        values[field] = value

    experience = values["experience_years"]

    if type(experience) is not int or not 0 <= experience <= 70:
        raise ValueError(
            "Experience must be between 0 and 70 years"
        )

    duration = values["avg_consultation_minutes"]

    if type(duration) is not int or not 1 <= duration <= 120:
        raise ValueError(
            "Consultation duration must be between 1 and 120 minutes"
        )

    if type(values["is_available"]) is not bool:
        raise ValueError(
            "is_available must be true or false"
        )

    return values


# CREATE DOCTOR

@app.route("/api/admin/doctors", methods=["POST"])
def create_doctor():

    _, error = authorize_user("admin")

    if error is not None:
        return error

    data = request.get_json(silent=True)

    if not isinstance(data, dict):
        return jsonify({"error": "Invalid request"}), 400

    department_id = data.get("department_id")

    if type(department_id) is not int or department_id <= 0:
        return jsonify({
            "error": "Invalid department ID"
        }), 400

    try:

        begin_write_transaction()

        department, error = authorize_doctor_department(
            department_id
        )

        if error is not None:
            db.session.rollback()
            return error

        if department is None:
            db.session.rollback()
            return jsonify({"error": "Department not found"}), 404

        if not department.is_active:
            db.session.rollback()
            return jsonify({
                "error": "Department is inactive"
            }), 409

        values = validate_doctor_data(data)

        existing = Doctor.query.filter(
            Doctor.department_id == department_id,
            db.func.lower(Doctor.name) ==
            values["name"].lower(),
            db.func.lower(Doctor.specialization) ==
            values["specialization"].lower()
        ).first()

        if existing:
            db.session.rollback()
            return jsonify({
                "error": "Matching doctor record already exists"
            }), 409

        doctor = Doctor()
        doctor.department_id = department_id
        for field, value in values.items():
            setattr(doctor, field, value)

        db.session.add(doctor)
        db.session.commit()

        return jsonify({
            "message": "Doctor added successfully",
            "doctor": doctor_to_dict(doctor)
        }), 201

    except ValueError as error:
        db.session.rollback()
        return jsonify({"error": str(error)}), 400

    except OperationalError:
        db.session.rollback()
        return jsonify({
            "error": "Database busy. Please try again."
        }), 503

    except Exception:
        db.session.rollback()
        app.logger.exception("Doctor creation failed")
        return jsonify({
            "error": "Unable to add doctor"
        }), 500


# ADMIN DOCTOR LIST

@app.route(
    "/api/admin/doctors/<int:department_id>",
    methods=["GET"]
)
def get_admin_doctors(department_id):

    _, error = authorize_doctor_department(
        department_id
    )

    if error is not None:
        return error

    doctors = Doctor.query.filter_by(
        department_id=department_id
    ).order_by(Doctor.name.asc()).all()

    return jsonify([
        doctor_to_dict(doctor)
        for doctor in doctors
    ])


# UPDATE DOCTOR

@app.route(
    "/api/admin/doctors/<int:doctor_id>",
    methods=["PATCH"]
)
def update_doctor(doctor_id):

    _, error = authorize_user("admin")

    if error is not None:
        return error

    data = request.get_json(silent=True)

    if not isinstance(data, dict) or not data:
        return jsonify({"error": "Invalid request"}), 400

    allowed_fields = {
        "name",
        "specialization",
        "qualification",
        "experience_years",
        "avg_consultation_minutes",
        "is_available"
    }

    if set(data) - allowed_fields:
        return jsonify({
            "error": "Unsupported update fields"
        }), 400

    try:

        begin_write_transaction()

        doctor = db.session.get(Doctor, doctor_id)

        if doctor is None:
            db.session.rollback()
            return jsonify({
                "error": "Doctor not found"
            }), 404

        department, error = authorize_doctor_department(
            doctor.department_id
        )

        if error is not None:
            db.session.rollback()
            return error

        if department is None:
            db.session.rollback()
            return jsonify({"error": "Department not found"}), 404

        values = validate_doctor_data(data, doctor)

        if values["is_available"] and not department.is_active:
            db.session.rollback()
            return jsonify({
                "error": "Department is inactive"
            }), 409

        duplicate = Doctor.query.filter(
            Doctor.department_id == doctor.department_id,
            Doctor.id != doctor_id,
            db.func.lower(Doctor.name) ==
            values["name"].lower(),
            db.func.lower(Doctor.specialization) ==
            values["specialization"].lower()
        ).first()

        if duplicate:
            db.session.rollback()
            return jsonify({
                "error": "Matching doctor record already exists"
            }), 409

        for field, value in values.items():
            setattr(doctor, field, value)

        db.session.commit()

        return jsonify({
            "message": "Doctor updated successfully",
            "doctor": doctor_to_dict(doctor)
        })

    except ValueError as error:
        db.session.rollback()
        return jsonify({"error": str(error)}), 400

    except OperationalError:
        db.session.rollback()
        return jsonify({
            "error": "Database busy. Please try again."
        }), 503

    except Exception:
        db.session.rollback()
        app.logger.exception("Doctor update failed")
        return jsonify({
            "error": "Unable to update doctor"
        }), 500


# PATIENT DOCTOR LIST

@app.route(
    "/api/departments/<int:department_id>/doctors",
    methods=["GET"]
)
def get_patient_doctors(department_id):

    _, error = authorize_user("patient")

    if error is not None:
        return error

    department = db.session.get(
        Department, department_id
    )

    if department is None:
        return jsonify({
            "error": "Department not found"
        }), 404

    hospital = db.session.get(
        Hospital, department.hospital_id
    )

    if (
        hospital is None
        or not hospital.is_verified
        or hospital.admin_id is None
        or not department.is_active
    ):
        return jsonify({
            "error": "Department is not available"
        }), 403

    doctors = Doctor.query.filter_by(
        department_id=department_id,
        is_available=True
    ).order_by(Doctor.name.asc()).all()

    return jsonify([
        doctor_to_dict(doctor)
        for doctor in doctors
    ])







@app.route("/api/admin/demo/hospitals", methods=["GET"])
def get_admin_demo_hospitals():
    user, error = authorize_user("admin")

    if error is not None:
        return error

    if user is None:
        return jsonify({"error": "Unauthorized"}), 401

    registered = Hospital.query.filter_by(
        admin_id=user.id
    ).all()

    place_ids = [
        hospital.place_id
        for hospital in registered
        if hospital.place_id
    ]

    if not place_ids:
        return jsonify([]), 200

    hospitals = DemoHospital.query.filter(
        DemoHospital.place_id.in_(place_ids)
    ).order_by(DemoHospital.name).all()

    result = []

    for hospital in hospitals:
        result.append({
            "demo_hospital_id": hospital.id,
            "name": hospital.name,
            "address": hospital.address,
            "demo": True,
            "department_count":
                DemoDepartment.query.filter_by(
                    hospital_id=hospital.id
                ).count(),
            "token_count":
                DemoQueueToken.query.filter_by(
                    hospital_id=hospital.id
                ).count()
        })

    return jsonify(result), 200



@app.route("/api/admin/demo/activate", methods=["POST"])
def activate_admin_demo_hospital():
    user, error = authorize_user("admin")

    if error is not None:
        return error

    if user is None:
        return jsonify({"error": "Unauthorized"}), 401

    user_id = user.id
    data = request.get_json(silent=True)

    if not isinstance(data, dict):
        return jsonify({"error": "Invalid request"}), 400

    if data.get("confirmed") is not True:
        return jsonify({"error": "Demo confirmation required"}), 400

    hospital_id = data.get("hospital_id")

    if type(hospital_id) is not int or hospital_id <= 0:
        return jsonify({"error": "Invalid hospital ID"}), 400

    try:
        db.session.rollback()
        begin_write_transaction()

        hospital = db.session.get(Hospital, hospital_id)

        if hospital is None or hospital.admin_id != user_id:
            return jsonify({"error": "Hospital access denied"}), 403

        if not hospital.place_id:
            return jsonify({"error": "Hospital provider ID missing"}), 400

        demo = DemoHospital.query.filter_by(
            place_id=hospital.place_id
        ).first()

        if demo is None:
            demo = DemoHospital()
            demo.place_id = hospital.place_id
            demo.name = hospital.name
            demo.address = hospital.address
            demo.latitude = hospital.latitude
            demo.longitude = hospital.longitude

            db.session.add(demo)
            db.session.flush()

        departments = [
            ("General Medicine", "Demo General Physician"),
            ("Cardiology", "Demo Cardiologist"),
            ("Pediatrics", "Demo Pediatrician"),
            ("Emergency", "Demo Emergency Physician")
        ]

        for department_name, doctor_name in departments:

            department = DemoDepartment.query.filter_by(
                hospital_id=demo.id,
                name=department_name
            ).first()

            if department is None:
                department = DemoDepartment()
                department.hospital_id = demo.id
                department.name = department_name
                department.description = "Synthetic demonstration department"

                db.session.add(department)
                db.session.flush()

            doctor = DemoDoctor.query.filter_by(
                department_id=department.id,
                name=doctor_name
            ).first()

            if doctor is None:
                doctor = DemoDoctor()
                doctor.department_id = department.id
                doctor.name = doctor_name
                doctor.specialization = department_name
                doctor.qualification = "Synthetic demonstration profile"
                doctor.avg_consultation_minutes = 10
                doctor.is_available = True

                db.session.add(doctor)

        demo_id = demo.id
        db.session.commit()

        return jsonify({
            "message": "Demo hospital activated successfully",
            "demo_hospital_id": demo_id,
            "demo": True,
            "notice": "College simulation only. No real hospital approval or appointment."
        }), 200

    except Exception:
        db.session.rollback()
        app.logger.exception("Admin demo activation failed")
        return jsonify({"error": "Demo activation failed"}), 500

    finally:
        db.session.rollback()



def admin_demo_access(user_id, hospital_id):
    demo = db.session.get(DemoHospital, hospital_id)

    if demo is None:
        return None

    registered = Hospital.query.filter_by(
        admin_id=user_id,
        place_id=demo.place_id
    ).first()

    return demo if registered is not None else None


@app.route(
    "/api/admin/demo/catalog/<int:hospital_id>",
    methods=["GET", "POST"]
)
def admin_demo_catalog(hospital_id):
    user, error = authorize_user("admin")

    if error is not None:
        return error

    if user is None:
        return jsonify({"error": "Unauthorized"}), 401

    user_id = user.id

    try:
        if request.method == "POST":
            db.session.rollback()
            begin_write_transaction()

        hospital = admin_demo_access(user_id, hospital_id)

        if hospital is None:
            return jsonify({"error": "Hospital access denied"}), 403

        if request.method == "GET":
            departments = DemoDepartment.query.filter_by(
                hospital_id=hospital_id
            ).order_by(DemoDepartment.name).all()

            result = []

            for department in departments:
                doctors = DemoDoctor.query.filter_by(
                    department_id=department.id
                ).order_by(DemoDoctor.name).all()

                result.append({
                    "department_id": department.id,
                    "name": department.name,
                    "description": department.description,
                    "is_active": department.is_active,
                    "demo": True,
                    "doctors": [
                        {
                            "doctor_id": doctor.id,
                            "name": doctor.name,
                            "specialization": doctor.specialization,
                            "qualification": doctor.qualification,
                            "avg_consultation_minutes":
                                doctor.avg_consultation_minutes,
                            "is_available": doctor.is_available
                        }
                        for doctor in doctors
                    ]
                })

            return jsonify(result), 200

        data = request.get_json(silent=True)

        if not isinstance(data, dict):
            return jsonify({"error": "Invalid request"}), 400

        action = data.get("action")

        if action == "add_department":
            name = data.get("name")

            if not isinstance(name, str):
                return jsonify({"error": "Invalid department name"}), 400

            name = " ".join(name.split())

            if not 1 <= len(name) <= 100:
                return jsonify({"error": "Invalid department name"}), 400

            existing = DemoDepartment.query.filter(
                DemoDepartment.hospital_id == hospital_id,
                db.func.lower(DemoDepartment.name) == name.lower()
            ).first()

            if existing:
                return jsonify({"error": "Department already exists"}), 409

            department = DemoDepartment()
            department.hospital_id = hospital_id
            department.name = name
            description = data.get(
                "description", "Synthetic demonstration department"
            )

            if not isinstance(description, str) or len(description) > 500:
                return jsonify({"error": "Invalid description"}), 400

            department.description = description.strip()
            department.is_active = True

            db.session.add(department)

        elif action == "update_department":
            department_id = data.get("department_id")

            if type(department_id) is not int or department_id <= 0:
                return jsonify({"error": "Invalid department ID"}), 400

            department = db.session.get(DemoDepartment, department_id)

            if department is None or department.hospital_id != hospital_id:
                return jsonify({"error": "Department access denied"}), 403

            name = data.get("name", department.name)
            description = data.get("description", department.description or "")
            active = data.get("is_active", department.is_active)

            if not isinstance(name, str):
                return jsonify({"error": "Invalid department name"}), 400

            name = " ".join(name.split())

            if not 1 <= len(name) <= 100:
                return jsonify({"error": "Invalid department name"}), 400

            if not isinstance(description, str) or len(description) > 500:
                return jsonify({"error": "Invalid description"}), 400

            if type(active) is not bool:
                return jsonify({"error": "Invalid active status"}), 400

            duplicate = DemoDepartment.query.filter(
                DemoDepartment.hospital_id == hospital_id,
                DemoDepartment.id != department_id,
                db.func.lower(DemoDepartment.name) == name.lower()
            ).first()

            if duplicate:
                return jsonify({"error": "Department already exists"}), 409

            department.name = name
            department.description = description.strip()
            department.is_active = active

        elif action == "add_doctor":
            department_id = data.get("department_id")

            if type(department_id) is not int:
                return jsonify({"error": "Invalid department ID"}), 400

            department = db.session.get(
                DemoDepartment, department_id
            )

            if department is None or department.hospital_id != hospital_id:
                return jsonify({"error": "Department access denied"}), 403

            name = data.get("name")
            specialization = data.get("specialization")
            duration = data.get("avg_consultation_minutes", 10)

            if not isinstance(name, str) or not isinstance(specialization, str):
                return jsonify({"error": "Invalid doctor details"}), 400

            name = " ".join(name.split())
            specialization = " ".join(specialization.split())

            if not name.lower().startswith("demo "):
                name = "Demo " + name

            if not 6 <= len(name) <= 150:
                return jsonify({"error": "Invalid doctor name"}), 400

            if not 1 <= len(specialization) <= 150:
                return jsonify({"error": "Invalid specialization"}), 400

            if type(duration) is not int or not 1 <= duration <= 120:
                return jsonify({"error": "Duration must be 1 to 120 minutes"}), 400

            existing = DemoDoctor.query.filter(
                DemoDoctor.department_id == department_id,
                db.func.lower(DemoDoctor.name) == name.lower()
            ).first()

            if existing:
                return jsonify({"error": "Doctor already exists"}), 409

            doctor = DemoDoctor()
            doctor.department_id = department_id
            doctor.name = name
            doctor.specialization = specialization
            doctor.qualification = "Synthetic demonstration profile"
            doctor.avg_consultation_minutes = duration
            doctor.is_available = True

            db.session.add(doctor)

        elif action == "update_doctor":
            doctor_id = data.get("doctor_id")

            if type(doctor_id) is not int:
                return jsonify({"error": "Invalid doctor ID"}), 400

            doctor = db.session.get(DemoDoctor, doctor_id)

            if doctor is None:
                return jsonify({"error": "Doctor not found"}), 404

            department = db.session.get(
                DemoDepartment, doctor.department_id
            )

            if department is None or department.hospital_id != hospital_id:
                return jsonify({"error": "Doctor access denied"}), 403

            available = data.get(
                "is_available", doctor.is_available
            )

            duration = data.get(
                "avg_consultation_minutes",
                doctor.avg_consultation_minutes
            )

            if type(available) is not bool:
                return jsonify({"error": "Invalid availability"}), 400

            if type(duration) is not int or not 1 <= duration <= 120:
                return jsonify({"error": "Invalid duration"}), 400

            name = data.get("name", doctor.name)
            specialization = data.get(
                "specialization", doctor.specialization
            )
            qualification = data.get(
                "qualification", doctor.qualification or ""
            )

            if not isinstance(name, str):
                return jsonify({"error": "Invalid doctor name"}), 400

            name = " ".join(name.split())

            if not name.lower().startswith("demo "):
                name = "Demo " + name

            if not 6 <= len(name) <= 150:
                return jsonify({"error": "Invalid doctor name"}), 400

            if not isinstance(specialization, str):
                return jsonify({"error": "Invalid specialization"}), 400

            specialization = specialization.strip()

            if not 1 <= len(specialization) <= 150:
                return jsonify({"error": "Invalid specialization"}), 400

            if not isinstance(qualification, str):
                return jsonify({"error": "Invalid qualification"}), 400

            qualification = qualification.strip()

            if not qualification.lower().startswith("demo "):
                qualification = "Demo " + qualification

            if len(qualification) > 150:
                return jsonify({"error": "Invalid qualification"}), 400

            duplicate = DemoDoctor.query.filter(
                DemoDoctor.department_id == doctor.department_id,
                DemoDoctor.id != doctor.id,
                db.func.lower(DemoDoctor.name) == name.lower()
            ).first()

            if duplicate:
                return jsonify({"error": "Doctor already exists"}), 409

            doctor.name = name
            doctor.specialization = specialization
            doctor.qualification = qualification
            doctor.is_available = available
            doctor.avg_consultation_minutes = duration

        else:
            return jsonify({"error": "Invalid action"}), 400

        db.session.commit()

        return jsonify({
            "message": "Demo catalog updated successfully",
            "demo": True
        }), 200

    except IntegrityError:
        db.session.rollback()
        return jsonify({"error": "Duplicate record or conflict"}), 409

    except Exception:
        db.session.rollback()
        app.logger.exception("Demo catalog operation failed")
        return jsonify({"error": "Demo catalog operation failed"}), 500

    finally:
        db.session.rollback()



def demo_queue_order(token):
    rank = (
        0 if token.status == "In Progress"
        else 1 if token.status == "Waiting"
        and token.priority == "Emergency"
        else 2 if token.status == "Waiting"
        else 3
    )
    return rank, token.token_number


@app.route(
    "/api/admin/demo/manage-queue/<int:hospital_id>",
    methods=["GET", "POST"]
)
def admin_demo_queue_management(hospital_id):
    from datetime import datetime, timezone, timedelta

    user, error = authorize_user("admin")

    if error is not None:
        return error

    if user is None:
        return jsonify({"error": "Unauthorized"}), 401

    user_id = user.id

    try:
        if request.method == "POST":
            db.session.rollback()
            begin_write_transaction()

        hospital = admin_demo_access(user_id, hospital_id)

        if hospital is None:
            return jsonify({"error": "Hospital access denied"}), 403

        tokens = DemoQueueToken.query.filter_by(
            hospital_id=hospital_id
        ).all()

        tokens.sort(key=demo_queue_order)

        active = [
            token for token in tokens
            if token.status in ("Waiting", "In Progress")
        ]

        if request.method == "GET":

            hour = datetime.now(
                timezone(timedelta(hours=5, minutes=30))
            ).hour

            rows = []

            for token in tokens:

                department = db.session.get(
                    DemoDepartment, token.department_id
                )

                doctor = db.session.get(
                    DemoDoctor, token.doctor_id
                )

                ahead_count = None
                estimated_wait = None
                method = None

                if token.status in ("Waiting", "In Progress"):

                    ahead = [
                        item for item in active
                        if item.id != token.id
                        and demo_queue_order(item)
                        < demo_queue_order(token)
                    ]

                    if token.status == "In Progress":
                        ahead = []

                    ahead_count = len(ahead)

                    estimated_wait, method = (
                        calculate_queue_prediction(
                            ahead, hour, demo=True
                        )
                    )

                rows.append({
                    "token_id": token.id,
                    "token_number": token.token_number,
                    "department_name":
                        department.name if department else None,
                    "doctor_name":
                        doctor.name if doctor else None,
                    "status": token.status,
                    "priority": token.priority,
                    "patients_ahead": ahead_count,
                    "estimated_wait_minutes": estimated_wait,
                    "prediction_method": method,
                    "demo": True
                })

            statistics = {
                "total_tokens": len(tokens),
                "waiting": sum(
                    t.status == "Waiting" for t in tokens
                ),
                "in_progress": sum(
                    t.status == "In Progress" for t in tokens
                ),
                "completed": sum(
                    t.status == "Completed" for t in tokens
                ),
                "cancelled": sum(
                    t.status == "Cancelled" for t in tokens
                ),
                "emergency_waiting": sum(
                    t.status == "Waiting"
                    and t.priority == "Emergency"
                    for t in tokens
                )
            }

            return jsonify({
                "hospital_name": hospital.name,
                "statistics": statistics,
                "tokens": rows,
                "demo": True,
                "notice": "Synthetic demonstration only. Not clinical advice."
            }), 200

        data = request.get_json(silent=True)

        if not isinstance(data, dict):
            return jsonify({"error": "Invalid request"}), 400

        token_id = data.get("token_id")

        if type(token_id) is not int or token_id <= 0:
            return jsonify({"error": "Invalid token ID"}), 400

        token = db.session.get(DemoQueueToken, token_id)

        if token is None or token.hospital_id != hospital_id:
            return jsonify({"error": "Token access denied"}), 403

        action = data.get("action")

        if action == "priority":

            priority = data.get("priority")

            if priority not in ("Normal", "Emergency"):
                return jsonify({"error": "Invalid priority"}), 400

            if token.status != "Waiting":
                return jsonify({
                    "error": "Only waiting tokens can change priority"
                }), 409

            token.priority = priority

        elif action == "start":

            if token.status != "Waiting":
                return jsonify({"error": "Token is not waiting"}), 409

            if any(t.status == "In Progress" for t in tokens):
                return jsonify({
                    "error": "Complete the active consultation first"
                }), 409

            waiting = [
                t for t in tokens if t.status == "Waiting"
            ]

            if not waiting or waiting[0].id != token.id:
                return jsonify({
                    "error": "Start the first eligible waiting token"
                }), 409

            token.status = "In Progress"
            token.started_at = datetime.now(
                timezone.utc
            ).replace(tzinfo=None)

        elif action == "complete":

            if token.status != "In Progress":
                return jsonify({
                    "error": "Start consultation before completing"
                }), 409

            token.status = "Completed"
            token.completed_at = datetime.now(
                timezone.utc
            ).replace(tzinfo=None)

        elif action == "cancel":

            if token.status not in ("Waiting", "In Progress"):
                return jsonify({
                    "error": "Token is already closed"
                }), 409

            token.status = "Cancelled"

        else:
            return jsonify({"error": "Invalid action"}), 400

        db.session.commit()

        return jsonify({
            "message": "Demo queue updated successfully",
            "demo": True
        }), 200

    except IntegrityError:
        db.session.rollback()
        return jsonify({"error": "Queue conflict"}), 409

    except Exception:
        db.session.rollback()
        app.logger.exception("Demo queue management failed")
        return jsonify({"error": "Demo queue operation failed"}), 500

    finally:
        db.session.rollback()



@app.route(
    "/api/admin/demo/export/<int:hospital_id>",
    methods=["GET"]
)
def export_admin_demo_csv(hospital_id):
    import csv
    import io
    from flask import Response

    user, error = authorize_user("admin")

    if error is not None:
        return error

    if user is None:
        return jsonify({"error": "Unauthorized"}), 401

    hospital = admin_demo_access(user.id, hospital_id)

    if hospital is None:
        return jsonify({"error": "Hospital access denied"}), 403

    tokens = DemoQueueToken.query.filter_by(
        hospital_id=hospital_id
    ).order_by(DemoQueueToken.token_number).all()

    output = io.StringIO()
    writer = csv.writer(output)

    def safe_cell(value):
        value = str(value or "")
        if value.lstrip().startswith(("=", "+", "-", "@")):
            return "'" + value
        return value

    writer.writerow([
        "Mode", "Hospital", "Token Number",
        "Department", "Doctor", "Status",
        "Priority", "Created At", "Completed At"
    ])

    for token in tokens:
        department = db.session.get(
            DemoDepartment, token.department_id
        )

        doctor = db.session.get(
            DemoDoctor, token.doctor_id
        )

        writer.writerow([
            "COLLEGE DEMONSTRATION",
            safe_cell(hospital.name),
            token.token_number,
            safe_cell(department.name if department else ""),
            safe_cell(doctor.name if doctor else ""),
            safe_cell(token.status),
            safe_cell(token.priority),
            str(token.created_at or ""),
            str(token.completed_at or "")
        ])

    return Response(
        "\ufeff" + output.getvalue(),
        mimetype="text/csv",
        headers={
            "Content-Disposition":
                "attachment; filename=CareFlow_Demo_Report.csv",
            "Cache-Control": "no-store"
        }
    )



def begin_write_transaction():
    dialect = db.engine.dialect.name

    if dialect == "sqlite":
        db.session.execute(db.text("BEGIN IMMEDIATE"))

    elif dialect == "postgresql":
        db.session.execute(db.text(
            "SELECT pg_advisory_xact_lock(726041)"
        ))

    else:
        raise RuntimeError("Unsupported database engine")

if __name__ == "__main__":
    port_env = os.getenv("PORT")
    port = int(port_env) if port_env else 5000
    host = "0.0.0.0" if port_env else "127.0.0.1"
    app.run(host=host, port=port, debug=False)