import sqlite3
from pathlib import Path

db_path = Path(__file__).resolve().parent / "instance" / "careflow.db"

if not db_path.is_file():
    raise FileNotFoundError("CareFlow database not found")

conn = sqlite3.connect(db_path)

try:
    conn.execute("BEGIN IMMEDIATE")

    duplicates = conn.execute("""
        SELECT hospital_id, COUNT(*)
        FROM queue_token
        WHERE status = 'In Progress'
        GROUP BY hospital_id
        HAVING COUNT(*) > 1
    """).fetchall()

    if duplicates:
        raise RuntimeError(
            f"Multiple ongoing consultations found: {duplicates}"
        )

    conn.execute("""
        CREATE UNIQUE INDEX IF NOT EXISTS
        uq_hospital_in_progress
        ON queue_token(hospital_id)
        WHERE status = 'In Progress'
    """)

    conn.commit()

    print("Consultation index migration successful!")

    print("\nQueue token indexes:")

    indexes = conn.execute(
        "PRAGMA index_list(queue_token)"
    ).fetchall()

    for index in indexes:
        print(index[1])

except Exception as error:
    conn.rollback()
    print("Migration failed:", error)
    raise

finally:
    conn.close()