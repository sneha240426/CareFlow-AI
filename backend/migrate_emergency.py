import sqlite3
from pathlib import Path

db_path = Path(__file__).resolve().parent / "instance" / "careflow.db"

if not db_path.is_file():
    raise FileNotFoundError("CareFlow database not found")

conn = sqlite3.connect(db_path)

try:
    conn.execute("PRAGMA foreign_keys = ON")
    conn.execute("BEGIN IMMEDIATE")

    columns = {
        row[1]
        for row in conn.execute(
            "PRAGMA table_info(queue_token)"
        )
    }

    if not columns:
        raise RuntimeError("Queue token table not found")

    if "priority" not in columns:
        conn.execute("""
            ALTER TABLE queue_token
            ADD COLUMN priority VARCHAR(20)
            NOT NULL DEFAULT 'Normal'
        """)
        print("Priority column added")

    if "started_at" not in columns:
        conn.execute("""
            ALTER TABLE queue_token
            ADD COLUMN started_at DATETIME
        """)
        print("Started time column added")

    if "completed_at" not in columns:
        conn.execute("""
            ALTER TABLE queue_token
            ADD COLUMN completed_at DATETIME
        """)
        print("Completed time column added")

    conn.commit()

    print("Emergency priority migration successful!")

    print("\nExisting queue tokens:")

    rows = conn.execute("""
        SELECT token_number, status, priority,
               started_at, completed_at
        FROM queue_token
        ORDER BY id
    """).fetchall()

    for row in rows:
        print(row)

except Exception as error:
    conn.rollback()
    print("Migration failed:", error)
    raise

finally:
    conn.close()