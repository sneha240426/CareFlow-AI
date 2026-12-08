
from app import app
from models import (
    db,
    Hospital,
    Patient,
    QueueToken,
    User,
    Department,
    Doctor
)
from sqlalchemy import inspect, text


with app.app_context():

    try:
        print("Starting database migration...")

        before = {
            "hospitals": Hospital.query.count(),
            "patients": Patient.query.count(),
            "tokens": QueueToken.query.count(),
            "users": User.query.count()
        }

        print("Existing records:", before)

        db.create_all()

        inspector = inspect(db.engine)
        tables = inspector.get_table_names()

        if "departments" not in tables:
            raise RuntimeError("Department table missing")

        if "doctors" not in tables:
            raise RuntimeError("Doctor table missing")

        after = {
            "hospitals": Hospital.query.count(),
            "patients": Patient.query.count(),
            "tokens": QueueToken.query.count(),
            "users": User.query.count()
        }

        if before != after:
            raise RuntimeError("Existing record counts changed")

        integrity = db.session.execute(
            text("PRAGMA integrity_check")
        ).scalar()

        if integrity != "ok":
            raise RuntimeError("Database integrity check failed")

        print("Department table: Available")
        print("Doctor table: Available")
        print("Existing records:", after)
        print("Department count:", Department.query.count())
        print("Doctor count:", Doctor.query.count())
        print("Database integrity:", integrity)

        print("Migration completed successfully!")

    except Exception as error:
        db.session.rollback()
        print("Migration failed:", error)
        raise
