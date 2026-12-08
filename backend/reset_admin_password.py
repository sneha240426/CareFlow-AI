from app import app
from models import db, User
from werkzeug.security import generate_password_hash
from getpass import getpass

with app.app_context():

    admin = User.query.filter_by(
        email="secondadmin@careflow.example",
        role="admin"
    ).first()

    if admin is None:
        print("Admin account not found")
    else:
        password = getpass("Enter new password: ")
        confirm = getpass("Confirm new password: ")

        if password != confirm:
            print("Passwords do not match")

        elif not 8 <= len(password) <= 128:
            print("Password must contain 8 to 128 characters")

        else:
            admin.password_hash = generate_password_hash(password)
            db.session.commit()

            print("Admin password reset successfully!")
            print("Email:", admin.email)
            print("Admin ID:", admin.id)