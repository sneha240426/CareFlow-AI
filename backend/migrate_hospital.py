import sqlite3
from pathlib import Path

db_path = Path(__file__).parent / "instance" / "careflow.db"

if not db_path.is_file():
    raise FileNotFoundError("Database not found")

conn = sqlite3.connect(db_path)

try:
    conn.execute("PRAGMA foreign_keys = ON")
    conn.execute("BEGIN")

    columns = [
        row[1]
        for row in conn.execute("PRAGMA table_info(hospital)")
    ]

    if not columns:
        raise RuntimeError("Hospital table not found")

    if "place_id" not in columns:
        conn.execute(
            "ALTER TABLE hospital ADD COLUMN place_id VARCHAR(255)"
        )
        print("place_id column added successfully")

    if "admin_id" not in columns:
        conn.execute(
            "ALTER TABLE hospital ADD COLUMN admin_id INTEGER REFERENCES users(id)"
        )
        print("admin_id column added successfully")

    if "is_verified" not in columns:
        conn.execute(
            "ALTER TABLE hospital ADD COLUMN is_verified BOOLEAN NOT NULL DEFAULT 0"
        )
        print("is_verified column added successfully")

    conn.execute(
        "CREATE UNIQUE INDEX IF NOT EXISTS "
        "idx_hospital_place_id ON hospital(place_id)"
    )

    conn.commit()

    print("Unique index created successfully")
    print("Hospital database migration completed")

except Exception:
    conn.rollback()
    raise

finally:
    conn.close()