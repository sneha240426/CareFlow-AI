
EMERGENCY_SYMPTOMS = {
    "severe_chest_pain",
    "breathing_difficulty",
    "unconsciousness",
    "severe_bleeding",
    "stroke_signs",
    "seizure",
    "severe_allergic_reaction",
    "sudden_vision_loss",
    "severe_abdominal_pain",
    "serious_injury"
}


DEPARTMENT_RULES = {
    "General Medicine": {
        "fever",
        "cold",
        "cough",
        "fatigue",
        "body_pain",
        "headache"
    },

    "Orthopedics": {
        "joint_pain",
        "knee_pain",
        "back_pain",
        "muscle_pain"
    },

    "Dermatology": {
        "skin_rash",
        "itching",
        "acne",
        "hair_loss"
    },

    "ENT": {
        "ear_pain",
        "hearing_problem",
        "sore_throat",
        "blocked_nose"
    },

    "Dentistry": {
        "toothache",
        "gum_pain",
        "dental_problem"
    },

    "Ophthalmology": {
        "gradual_blurred_vision",
        "eye_itching",
        "eye_redness"
    },

    "Gastroenterology": {
        "indigestion",
        "constipation",
        "diarrhea",
        "mild_abdominal_discomfort"
    }
}


SUPPORTED_SYMPTOMS = set(EMERGENCY_SYMPTOMS)

for symptoms in DEPARTMENT_RULES.values():
    SUPPORTED_SYMPTOMS.update(symptoms)


def recommend_department(symptoms):

    if not isinstance(symptoms, list):
        raise ValueError(
            "Symptoms must be provided as a list"
        )

    if not symptoms:
        raise ValueError(
            "Please select at least one symptom"
        )

    if len(symptoms) > 40:
        raise ValueError(
            "Too many symptoms selected"
        )

    if any(
        not isinstance(symptom, str)
        for symptom in symptoms
    ):
        raise ValueError("Invalid symptom format")

    selected = {
        symptom.strip().lower()
        for symptom in symptoms
    }

    unsupported = selected - SUPPORTED_SYMPTOMS

    if unsupported:
        raise ValueError(
            "Unsupported symptom selected"
        )

    disclaimer = (
        "This is rule-based navigation guidance, "
        "not a medical diagnosis. "
        "A qualified healthcare professional must "
        "assess your condition. Absence of listed "
        "emergency signs does not establish safety."
    )

    emergency_matches = (
        selected & EMERGENCY_SYMPTOMS
    )

    if emergency_matches:

        return {
            "recommended_department":
                "Emergency Care",

            "emergency": True,

            "matched_symptoms":
                sorted(emergency_matches),

            "alternative_departments": [],

            "message": (
                "Seek emergency medical help now. "
                "Call 112 in India. Do not wait "
                "for an online queue token."
            ),

            "algorithm":
                "Rule-Based Recommendation",

            "disclaimer": disclaimer
        }

    scores = {}

    for department, department_symptoms in (
        DEPARTMENT_RULES.items()
    ):

        matches = selected & department_symptoms

        if matches:
            scores[department] = len(matches)

    ranked = sorted(
        scores.items(),
        key=lambda item: (-item[1], item[0])
    )

    ambiguous = (
        len(ranked) > 1
        and ranked[0][1] == ranked[1][1]
    )

    if not ranked or ambiguous:

        recommended = "General Medicine"

    else:

        recommended = ranked[0][0]

    alternatives = [
        department
        for department, _ in ranked
        if department != recommended
    ]

    return {
        "recommended_department": recommended,

        "emergency": False,

        "matched_symptoms": sorted(
            selected & DEPARTMENT_RULES.get(
                recommended, set()
            )
        ),

        "alternative_departments": alternatives,

        "message": (
            "Suggested starting department only. "
            "Confirm availability with the hospital. "
            "Seek urgent medical help if symptoms "
            "are severe, sudden or worsening."
        ),

        "algorithm":
            "Rule-Based Recommendation",

        "disclaimer": disclaimer
    }


if __name__ == "__main__":

    test_cases = [
        ["fever", "cold"],
        ["joint_pain", "knee_pain"],
        ["skin_rash", "itching"],
        ["ear_pain"],
        ["toothache"],
        ["gradual_blurred_vision"],
        ["indigestion"],
        ["severe_chest_pain", "cough"],
        ["breathing_difficulty", "fever"],
        ["toothache", "joint_pain"]
    ]

    for symptoms in test_cases:

        result = recommend_department(symptoms)

        print("Symptoms:", symptoms)

        print(
            "Department:",
            result["recommended_department"]
        )

        print(
            "Emergency:",
            result["emergency"]
        )

        print("-" * 45)
