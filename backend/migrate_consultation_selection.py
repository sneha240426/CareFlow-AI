import sqlite3
from pathlib import Path

db_path = (
    Path(__file__).resolve().parent
    / "instance"
    / "careflow.db"
)

if not db_path.is_file():
    raise FileNotFoundError("CareFlow database not found")

conn = sqlite3.connect(db_path)

try:
    conn.execute("PRAGMA foreign_keys = ON")
    conn.execute("BEGIN IMMEDIATE")

    before = conn.execute(
        "SELECT * FROM queue_token ORDER BY id"
    ).fetchall()

    print("Existing queue records:", len(before))

    columns = [
        row[1]
        for row in conn.execute(
            "PRAGMA table_info(queue_token)"
        ).fetchall()
    ]

    if "department_id" not in columns:
        conn.execute("""
            ALTER TABLE queue_token
            ADD COLUMN department_id INTEGER
            REFERENCES departments(id)
        """)

        print("department_id column added")
    else:
        print("department_id already exists")

    if "doctor_id" not in columns:
        conn.execute("""
            ALTER TABLE queue_token
            ADD COLUMN doctor_id INTEGER
            REFERENCES doctors(id)
        """)

        print("doctor_id column added")
    else:
        print("doctor_id already exists")

    after = conn.execute(
        "SELECT * FROM queue_token ORDER BY id"
    ).fetchall()

    if len(before) != len(after):
        raise RuntimeError("Queue record count changed")

    for old, new in zip(before, after):
        if old != new[:len(old)]:
            raise RuntimeError("Existing queue data changed")

    integrity = conn.execute(
        "PRAGMA integrity_check"
    ).fetchone()[0]

    if integrity != "ok":
        raise RuntimeError("Database integrity check failed")

    conn.commit()

    print("Queue records after migration:", len(after))
    print("Existing records preserved successfully")
    print("Database integrity:", integrity)
    print("Consultation migration successful!")

except Exception as e:
    conn.rollback()
    print("Migration failed:", e)
    raise

finally:
    conn.close()