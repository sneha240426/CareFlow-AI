import sqlite3
from pathlib import Path

db_path = Path(__file__).resolve().parent / "instance" / "careflow.db"

if not db_path.is_file():
    raise FileNotFoundError("Database file not found")

connection = sqlite3.connect(db_path)

try:
    connection.execute("PRAGMA foreign_keys = ON")
    connection.execute("BEGIN IMMEDIATE")

    columns = connection.execute(
        "PRAGMA table_info(patient)"
    ).fetchall()

    if not columns:
        raise RuntimeError("Patient table not found")

    column_names = [column[1] for column in columns]

    if "user_id" not in column_names:
        connection.execute("""
            ALTER TABLE patient
            ADD COLUMN user_id INTEGER
            REFERENCES users(id)
        """)

        print("user_id column added successfully")
    else:
        print("user_id column already exists")

    connection.execute("""
        CREATE UNIQUE INDEX IF NOT EXISTS
        idx_patient_user_id ON patient(user_id)
    """)

    connection.commit()

    print("Unique index created successfully")
    print("Patient database migration completed")

except Exception as error:
    connection.rollback()
    print("Migration failed:", error)
    raise

finally:
    connection.close()