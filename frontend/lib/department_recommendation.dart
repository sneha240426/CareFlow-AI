
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import 'auth_session.dart';
import 'api_config.dart';

class DepartmentRecommendationPage extends StatefulWidget {
  const DepartmentRecommendationPage({super.key});

  @override
  State<DepartmentRecommendationPage> createState() =>
      _DepartmentRecommendationPageState();
}

class _DepartmentRecommendationPageState
    extends State<DepartmentRecommendationPage> {
  final String baseUrl = ApiConfig.baseUrl;

  final Set<String> selectedSymptoms = {};

  bool isLoading = false;

  String? errorMessage;

  Map<String, dynamic>? recommendation;

  final Map<String, Map<String, String>> symptomGroups = {
    'Emergency Warning Signs': {
      'severe_chest_pain': 'Severe chest pain',
      'breathing_difficulty': 'Breathing difficulty',
      'unconsciousness': 'Unconsciousness',
      'severe_bleeding': 'Severe bleeding',
      'stroke_signs': 'Stroke signs',
      'seizure': 'Seizure',
      'severe_allergic_reaction': 'Severe allergic reaction',
      'sudden_vision_loss': 'Sudden vision loss',
      'severe_abdominal_pain': 'Severe abdominal pain',
      'serious_injury': 'Serious injury',
    },

    'General Symptoms': {
      'fever': 'Fever',
      'cold': 'Cold',
      'cough': 'Cough',
      'fatigue': 'Fatigue',
      'body_pain': 'Body pain',
      'headache': 'Headache',
    },

    'Bone and Joint Symptoms': {
      'joint_pain': 'Joint pain',
      'knee_pain': 'Knee pain',
      'back_pain': 'Back pain',
      'muscle_pain': 'Muscle pain',
    },

    'Skin and Hair Symptoms': {
      'skin_rash': 'Skin rash',
      'itching': 'Itching',
      'acne': 'Acne',
      'hair_loss': 'Hair loss',
    },

    'Ear, Nose and Throat': {
      'ear_pain': 'Ear pain',
      'hearing_problem': 'Hearing problem',
      'sore_throat': 'Sore throat',
      'blocked_nose': 'Blocked nose',
    },

    'Dental Symptoms': {
      'toothache': 'Toothache',
      'gum_pain': 'Gum pain',
      'dental_problem': 'Dental problem',
    },

    'Eye Symptoms': {
      'gradual_blurred_vision': 'Gradual blurred vision',
      'eye_itching': 'Eye itching',
      'eye_redness': 'Eye redness',
    },

    'Digestive Symptoms': {
      'indigestion': 'Indigestion',
      'constipation': 'Constipation',
      'diarrhea': 'Diarrhea',
      'mild_abdominal_discomfort':
          'Mild abdominal discomfort',
    },
  };

  bool get hasEmergencySymptoms {
    final emergencyKeys =
        symptomGroups['Emergency Warning Signs']!.keys;

    return selectedSymptoms.any(
      (symptom) => emergencyKeys.contains(symptom),
    );
  }

  Future<void> getRecommendation() async {
    if (isLoading) return;

    if (selectedSymptoms.isEmpty) {
      setState(() {
        errorMessage = 'Please select at least one symptom.';
      });
      return;
    }

    if (!AuthSession.isLoggedIn) {
      setState(() {
        errorMessage = 'Your session has expired.';
      });
      return;
    }

    setState(() {
      isLoading = true;
      errorMessage = null;
      recommendation = null;
    });

    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/api/recommend-department'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${AuthSession.token}',
            },
            body: jsonEncode({
              'symptoms': selectedSymptoms.toList(),
            }),
          )
          .timeout(const Duration(seconds: 20));

      if (!mounted) return;

      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        setState(() {
          recommendation = Map<String, dynamic>.from(data);
        });
      } else {
        setState(() {
          errorMessage =
              data['error']?.toString() ??
              'Unable to get department guidance.';
        });
      }
    } catch (_) {
      if (!mounted) return;

      setState(() {
        errorMessage =
            'Unable to connect to the server. Please try again.';
      });
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  void resetSymptoms() {
    setState(() {
      selectedSymptoms.clear();
      recommendation = null;
      errorMessage = null;
    });
  }

  Widget emergencyWarning() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: Colors.red,
                size: 30,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  hasEmergencySymptoms
                      ? 'Seek Emergency Help Now'
                      : 'Important Emergency Information',
                  style: TextStyle(
                    color: Colors.red.shade900,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            hasEmergencySymptoms
                ? 'An emergency warning sign is selected. '
                    'Call 112 in India or seek emergency '
                    'medical help immediately. Do not wait '
                    'for an online recommendation or queue token.'
                : 'If you have severe or life-threatening '
                    'symptoms, seek emergency medical help '
                    'immediately. Call 112 in India.',
            style: TextStyle(
              color: Colors.red.shade900,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget symptomGroup(
    String title,
    Map<String, String> symptoms,
  ) {
    final bool emergency =
        title == 'Emergency Warning Signs';

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: emergency
                    ? Colors.red.shade800
                    : Colors.teal.shade800,
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 10,
              children: symptoms.entries.map((entry) {
                final selected =
                    selectedSymptoms.contains(entry.key);

                return FilterChip(
                  label: Text(entry.value),
                  selected: selected,
                  selectedColor: emergency
                      ? Colors.red.shade100
                      : Colors.teal.shade100,
                  checkmarkColor: emergency
                      ? Colors.red
                      : Colors.teal,
                  onSelected: isLoading
                      ? null
                      : (value) {
                          setState(() {
                            if (value) {
                              selectedSymptoms.add(entry.key);
                            } else {
                              selectedSymptoms.remove(entry.key);
                            }

                            recommendation = null;
                            errorMessage = null;
                          });
                        },
                );
              }).toList(),
            ),
            if (emergency && hasEmergencySymptoms) ...[
              const SizedBox(height: 16),
              emergencyWarning(),
            ],
          ],
        ),
      ),
    );
  }

  Widget recommendationCard() {
    final result = recommendation!;

    final emergency = result['emergency'] == true;

    final color = emergency ? Colors.red : Colors.teal;

    final alternatives =
        result['alternative_departments'] as List? ?? [];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: color.shade50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            emergency
                ? Icons.emergency
                : Icons.medical_services_outlined,
            color: color,
            size: 42,
          ),
          const SizedBox(height: 12),
          Text(
            emergency
                ? 'Emergency Guidance'
                : 'Suggested Starting Department',
            style: TextStyle(
              color: color.shade900,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            result['recommended_department']?.toString() ??
                'Unavailable',
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.bold,
              color: color.shade900,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            result['message']?.toString() ?? '',
            style: const TextStyle(
              fontSize: 15,
              height: 1.5,
            ),
          ),
          if (!emergency && alternatives.isNotEmpty) ...[
            const SizedBox(height: 18),
            const Text(
              'Other possible departments',
              style: TextStyle(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: alternatives.map((department) {
                return Chip(
                  label: Text(department.toString()),
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 16),
          const Divider(),
          Text(
            result['disclaimer']?.toString() ?? '',
            style: const TextStyle(
              fontSize: 13,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Method: Rule-Based Recommendation',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (!emergency) ...[
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                },
                icon: const Icon(Icons.local_hospital),
                label: const Text('Return to Find Hospitals'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.teal,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.all(16),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F8F8),

      appBar: AppBar(
        title: const Text('Department Guidance'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Reset Symptoms',
            onPressed: isLoading ? null : resetSymptoms,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),

      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: 950,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'How are you feeling?',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Select your symptoms to receive guidance '
                  'about which medical department to visit.',
                  style: TextStyle(
                    fontSize: 16,
                    color: Colors.black54,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 20),

                emergencyWarning(),

                const SizedBox(height: 20),

                ...symptomGroups.entries.map(
                  (group) => symptomGroup(
                    group.key,
                    group.value,
                  ),
                ),

                Text(
                  '${selectedSymptoms.length} symptoms selected',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Colors.teal,
                  ),
                ),

                const SizedBox(height: 16),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: isLoading ||
                            selectedSymptoms.isEmpty ||
                            hasEmergencySymptoms
                        ? null
                        : getRecommendation,
                    icon: isLoading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.medical_services),
                    label: Text(
                      isLoading
                          ? 'Getting guidance...'
                          : 'Get Department Recommendation',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.teal,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        vertical: 20,
                        horizontal: 12,
                      ),
                    ),
                  ),
                ),

                if (hasEmergencySymptoms) ...[
                  const SizedBox(height: 16),
                  emergencyWarning(),
                ],

                if (errorMessage != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    errorMessage!,
                    style: const TextStyle(
                      color: Colors.red,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],

                if (recommendation != null) ...[
                  const SizedBox(height: 24),
                  recommendationCard(),
                ],

                const SizedBox(height: 24),

                const Text(
                  'College project demonstration. This feature '
                  'provides rule-based navigation guidance, '
                  'not medical diagnosis or treatment. '
                  'Absence of listed emergency symptoms '
                  'does not mean a condition is safe. '
                  'Department availability must be confirmed '
                  'with the hospital.',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.black54,
                    height: 1.5,
                  ),
                ),

                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
