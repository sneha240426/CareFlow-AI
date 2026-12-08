from app import app, db
from models import User
from werkzeug.security import generate_password_hash
from getpass import getpass


def create_admin():
    name = input("Enter admin name: ").strip()
    email = input("Enter admin email: ").strip().lower()
    password = getpass("Enter admin password: ")
    confirm_password = getpass("Confirm password: ")

    if not name or not email or not password:
        print("All fields are required.")
        return

    if len(name) > 100 or len(email) > 150 or "@" not in email:
        print("Invalid name or email.")
        return

    if not 8 <= len(password) <= 128:
        print("Password must contain 8 to 128 characters.")
        return

    if password != confirm_password:
        print("Passwords do not match.")
        return

    with app.app_context():
        existing_user = User.query.filter_by(email=email).first()

        if existing_user:
            print("Email already registered.")
            return

        admin = User()
        admin.name = name
        admin.email = email
        admin.password_hash = generate_password_hash(password)
        admin.role = "admin"

        try:
            db.session.add(admin)
            db.session.commit()

            print("Admin account created successfully!")
            print("Admin ID:", admin.id)
            print("Email:", admin.email)
            print("Role:", admin.role)

        except Exception:
            db.session.rollback()
            print("Unable to create admin account.")


if __name__ == "__main__":
    create_admin()