import sqlite3
from pathlib import Path

db_path = Path(__file__).resolve().parent / "instance" / "careflow.db"

if not db_path.is_file():
    raise FileNotFoundError("Database file not found")

conn = sqlite3.connect(db_path)

try:
    conn.execute("PRAGMA foreign_keys = ON")
    conn.execute("BEGIN IMMEDIATE")

    duplicate_numbers = conn.execute("""
        SELECT hospital_id, token_number, COUNT(*)
        FROM queue_token
        GROUP BY hospital_id, token_number
        HAVING COUNT(*) > 1
    """).fetchall()

    if duplicate_numbers:
        raise RuntimeError("Duplicate token numbers found")

    duplicate_active_tokens = conn.execute("""
        SELECT patient_id, hospital_id, COUNT(*)
        FROM queue_token
        WHERE status IN ('Waiting', 'In Progress')
        GROUP BY patient_id, hospital_id
        HAVING COUNT(*) > 1
    """).fetchall()

    if duplicate_active_tokens:
        raise RuntimeError("Duplicate active tokens found")

    conn.execute("""
        CREATE UNIQUE INDEX IF NOT EXISTS
        uq_hospital_token_number
        ON queue_token (hospital_id, token_number)
    """)

    conn.execute("""
        CREATE UNIQUE INDEX IF NOT EXISTS
        uq_active_patient_hospital
        ON queue_token (patient_id, hospital_id)
        WHERE status IN ('Waiting', 'In Progress')
    """)

    conn.commit()

    print("Hospital token number protection enabled")
    print("Duplicate active token protection enabled")
    print("Queue database migration completed successfully")

except Exception as error:
    conn.rollback()
    print("Migration failed:", error)
    raise

finally:
    conn.close()