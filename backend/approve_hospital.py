from app import app
from models import db, Hospital


def approve_hospital():
    with app.app_context():

        print("\n=== CareFlow AI Hospital Approval ===")
        print("LOCAL DEMONSTRATION ONLY\n")

        hospitals = Hospital.query.filter_by(
            is_verified=False
        ).all()

        if not hospitals:
            print("No hospitals pending approval.")
            return

        print("Hospitals pending approval:\n")

        for hospital in hospitals:
            print(f"ID: {hospital.id}")
            print(f"Name: {hospital.name}")
            print(f"Address: {hospital.address}")
            print(f"Admin ID: {hospital.admin_id}")
            print("-" * 40)

        try:
            hospital_id = int(
                input("\nEnter Hospital ID to approve: ")
            )
        except ValueError:
            print("Invalid Hospital ID.")
            return

        hospital = db.session.get(Hospital, hospital_id)

        if hospital is None:
            print("Hospital not found.")
            return

        if hospital.is_verified:
            print("Hospital is already approved.")
            return

        if hospital.admin_id is None:
            print("Hospital has no assigned admin.")
            return

        print(f"\nSelected Hospital: {hospital.name}")
        print("This approval is for local testing only.")

        confirmation = input(
            "Type DEMO APPROVE to confirm: "
        )

        if confirmation.strip() != "DEMO APPROVE":
            print("Approval cancelled.")
            return

        try:
            hospital.is_verified = True
            db.session.commit()

            print("\nHospital approved successfully!")
            print(f"Hospital ID: {hospital.id}")
            print(f"Hospital Name: {hospital.name}")
            print(f"Verified: {hospital.is_verified}")

        except Exception:
            db.session.rollback()
            print("Hospital approval failed.")


if __name__ == "__main__":
    approve_hospital()