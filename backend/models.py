from flask_sqlalchemy import SQLAlchemy
from datetime import datetime, timezone

db = SQLAlchemy()


def utcnow_naive() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


class Hospital(db.Model):
    id = db.Column(db.Integer, primary_key=True)
    name = db.Column(db.String(150), nullable=False)
    address = db.Column(db.String(250))
    latitude = db.Column(db.Float)
    longitude = db.Column(db.Float)
    place_id = db.Column(db.String(255), unique=True)
    admin_id = db.Column(
        db.Integer,
        db.ForeignKey("users.id"),
        nullable=True
    )
    is_verified = db.Column(
        db.Boolean,
        default=False,
        nullable=False
    )


class Patient(db.Model):
    id = db.Column(db.Integer, primary_key=True)
    user_id = db.Column(
        db.Integer,
        db.ForeignKey("users.id"),
        unique=True,
        nullable=True
    )
    name = db.Column(db.String(100), nullable=False)
    age = db.Column(db.Integer)
    phone = db.Column(db.String(20))


class QueueToken(db.Model):
    __table_args__ = (
        db.Index(
            "uq_hospital_token_number",
            "hospital_id",
            "token_number",
            unique=True
        ),
        db.Index(
            "uq_active_patient_hospital",
            "patient_id",
            "hospital_id",
            unique=True,
            sqlite_where=db.text(
                "status IN ('Waiting', 'In Progress')"
            ),
            postgresql_where=db.text("status IN ('Waiting', 'In Progress')")
        ),
        db.Index(
            "uq_hospital_in_progress",
            "hospital_id",
            unique=True,
            sqlite_where=db.text(
                "status = 'In Progress'"
            ),
            postgresql_where=db.text("status = 'In Progress'")
        ),
    )

    id = db.Column(db.Integer, primary_key=True)
    patient_id = db.Column(db.Integer, db.ForeignKey("patient.id"), nullable=False)
    hospital_id = db.Column(db.Integer, db.ForeignKey("hospital.id"), nullable=False)
    token_number = db.Column(db.Integer, nullable=False)
    status = db.Column(db.String(30), default="Waiting")
    created_at = db.Column(db.DateTime, default=utcnow_naive)
    priority = db.Column(db.String(20), default="Normal", nullable=False)
    started_at = db.Column(db.DateTime, nullable=True)
    completed_at = db.Column(db.DateTime, nullable=True)
    department_id = db.Column(
        db.Integer,
        db.ForeignKey("departments.id"),
        nullable=True
    )

    doctor_id = db.Column(
        db.Integer,
        db.ForeignKey("doctors.id"),
        nullable=True
    )

class User(db.Model):
    __tablename__ = "users"

    id = db.Column(db.Integer, primary_key=True)
    name = db.Column(db.String(100), nullable=False)
    email = db.Column(db.String(150), unique=True, nullable=False)
    password_hash = db.Column(db.String(255), nullable=False)
    role = db.Column(db.String(20), nullable=False, default="patient")
    created_at = db.Column(db.DateTime, default=utcnow_naive)

class AuthSession(db.Model):
    __tablename__ = "auth_sessions"

    id = db.Column(db.Integer, primary_key=True)
    user_id = db.Column(db.Integer, db.ForeignKey("users.id"), nullable=False)
    token_hash = db.Column(db.String(64), unique=True, nullable=False)
    created_at = db.Column(db.DateTime, default=utcnow_naive)
    expires_at = db.Column(db.DateTime, nullable=False)
    revoked = db.Column(db.Boolean, default=False, nullable=False)


class Department(db.Model):
    __tablename__ = "departments"

    __table_args__ = (
        db.UniqueConstraint(
            "hospital_id",
            "name",
            name="uq_hospital_department"
        ),
    )

    id = db.Column(db.Integer, primary_key=True)

    hospital_id = db.Column(
        db.Integer,
        db.ForeignKey("hospital.id"),
        nullable=False,
        index=True
    )

    name = db.Column(db.String(100), nullable=False)
    description = db.Column(db.String(500), nullable=True)

    is_active = db.Column(
        db.Boolean,
        default=True,
        nullable=False
    )

    created_at = db.Column(
        db.DateTime,
        default=utcnow_naive
    )


class Doctor(db.Model):
    __tablename__ = "doctors"

    id = db.Column(db.Integer, primary_key=True)

    department_id = db.Column(
        db.Integer,
        db.ForeignKey("departments.id"),
        nullable=False,
        index=True
    )

    name = db.Column(db.String(150), nullable=False)
    specialization = db.Column(db.String(150), nullable=False)
    qualification = db.Column(db.String(150), nullable=True)

    experience_years = db.Column(
        db.Integer,
        default=0,
        nullable=False
    )

    avg_consultation_minutes = db.Column(
        db.Integer,
        default=10,
        nullable=False
    )

    is_available = db.Column(
        db.Boolean,
        default=True,
        nullable=False
    )

    created_at = db.Column(
        db.DateTime,
        default=utcnow_naive
    )


class DemoHospital(db.Model):
    __tablename__ = "demo_hospitals"

    id = db.Column(db.Integer, primary_key=True)
    place_id = db.Column(db.String(255), unique=True, nullable=False)
    name = db.Column(db.String(150), nullable=False)
    address = db.Column(db.String(250))
    latitude = db.Column(db.Float)
    longitude = db.Column(db.Float)
    created_at = db.Column(db.DateTime, default=utcnow_naive)


class DemoDepartment(db.Model):
    __tablename__ = "demo_departments"

    __table_args__ = (
        db.UniqueConstraint(
            "hospital_id",
            "name",
            name="uq_demo_hospital_department"
        ),
    )

    id = db.Column(db.Integer, primary_key=True)
    hospital_id = db.Column(
        db.Integer,
        db.ForeignKey("demo_hospitals.id"),
        nullable=False,
        index=True
    )
    name = db.Column(db.String(100), nullable=False)
    description = db.Column(db.String(500))

    is_active = db.Column(
        db.Boolean,
        default=True,
        nullable=False,
        server_default=db.text("TRUE")
    )


class DemoDoctor(db.Model):
    __tablename__ = "demo_doctors"

    id = db.Column(db.Integer, primary_key=True)
    department_id = db.Column(
        db.Integer,
        db.ForeignKey("demo_departments.id"),
        nullable=False,
        index=True
    )
    name = db.Column(db.String(150), nullable=False)
    specialization = db.Column(db.String(150), nullable=False)
    qualification = db.Column(db.String(150), default="Demonstration profile")
    avg_consultation_minutes = db.Column(db.Integer, default=10)
    is_available = db.Column(db.Boolean, default=True, nullable=False)


class DemoQueueToken(db.Model):
    __tablename__ = "demo_queue_tokens"

    __table_args__ = (
        db.Index(
            "uq_demo_hospital_token_number",
            "hospital_id",
            "token_number",
            unique=True
        ),
        db.Index(
            "uq_demo_active_patient_hospital",
            "patient_id",
            "hospital_id",
            unique=True,
            sqlite_where=db.text(
                "status IN ('Waiting', 'In Progress')"
            ),
            postgresql_where=db.text("status IN ('Waiting', 'In Progress')")
        ),
    )

    id = db.Column(db.Integer, primary_key=True)
    patient_id = db.Column(db.Integer, db.ForeignKey("patient.id"), nullable=False)
    hospital_id = db.Column(
        db.Integer,
        db.ForeignKey("demo_hospitals.id"),
        nullable=False
    )
    department_id = db.Column(
        db.Integer,
        db.ForeignKey("demo_departments.id"),
        nullable=False
    )
    doctor_id = db.Column(
        db.Integer,
        db.ForeignKey("demo_doctors.id"),
        nullable=False
    )
    token_number = db.Column(db.Integer, nullable=False)
    status = db.Column(db.String(30), default="Waiting", nullable=False)
    priority = db.Column(db.String(20), default="Normal", nullable=False)
    created_at = db.Column(db.DateTime, default=utcnow_naive)
    started_at = db.Column(db.DateTime, nullable=True)
    completed_at = db.Column(db.DateTime, nullable=True)
