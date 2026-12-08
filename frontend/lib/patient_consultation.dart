import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import 'auth_session.dart';
import 'api_config.dart';

class PatientConsultation extends StatefulWidget {
  final int hospitalId;

  final bool enabled;

  final void Function(
    Map<String, dynamic>? department,
    Map<String, dynamic>? doctor,
  )
  onSelectionChanged;

  const PatientConsultation({
    super.key,
    required this.hospitalId,
    required this.onSelectionChanged,
    this.enabled = true,
  });

  @override
  State<PatientConsultation> createState() => _PatientConsultationState();
}

class _PatientConsultationState extends State<PatientConsultation> {
  final String baseUrl = ApiConfig.baseUrl;

  List<Map<String, dynamic>> departments = [];
  List<Map<String, dynamic>> doctors = [];

  int? selectedDepartmentId;
  int? selectedDoctorId;

  bool loadingDepartments = true;
  bool loadingDoctors = false;

  String? departmentError;
  String? doctorError;

  int departmentRequest = 0;
  int doctorRequest = 0;

  Map<String, String> get headers => {
    'Authorization': 'Bearer ${AuthSession.token}',
    'Content-Type': 'application/json',
  };

  Map<String, dynamic>? get selectedDepartment {
    for (final department in departments) {
      if (department['department_id'] == selectedDepartmentId) {
        return department;
      }
    }
    return null;
  }

  Map<String, dynamic>? get selectedDoctor {
    for (final doctor in doctors) {
      if (doctor['doctor_id'] == selectedDoctorId) {
        return doctor;
      }
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    loadDepartments(notify: false);
  }

  @override
  void didUpdateWidget(covariant PatientConsultation oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.hospitalId != widget.hospitalId) {
      loadDepartments(notify: false);
    }
  }

  Future<List<Map<String, dynamic>>> getList(String path) async {
    final response = await http
        .get(Uri.parse('$baseUrl$path'), headers: headers)
        .timeout(const Duration(seconds: 20));

    if (response.statusCode != 200) {
      String message = 'Request failed (${response.statusCode})';

      try {
        final data = jsonDecode(response.body);
        message = data['error']?.toString() ?? message;
      } catch (_) {}

      throw Exception(message);
    }

    final data = jsonDecode(response.body) as List;

    return data.map((item) => Map<String, dynamic>.from(item)).toList();
  }

  void notifySelection() {
    widget.onSelectionChanged(selectedDepartment, selectedDoctor);
  }

  Future<void> loadDepartments({bool notify = true}) async {
    final request = ++departmentRequest;
    doctorRequest++;

    setState(() {
      loadingDepartments = true;
      loadingDoctors = false;
      departmentError = null;
      doctorError = null;

      departments = [];
      doctors = [];

      selectedDepartmentId = null;
      selectedDoctorId = null;
    });

    if (notify) {
      notifySelection();
    }

    try {
      final data = await getList(
        '/api/hospitals/${widget.hospitalId}/departments',
      );

      if (!mounted || request != departmentRequest) {
        return;
      }

      setState(() {
        departments = data
            .where((department) => department['is_active'] == true)
            .toList();

        loadingDepartments = false;
      });
    } catch (e) {
      if (!mounted || request != departmentRequest) {
        return;
      }

      setState(() {
        departmentError = e.toString();
        loadingDepartments = false;
      });
    }
  }

  Future<void> loadDoctors(int departmentId) async {
    final request = ++doctorRequest;

    setState(() {
      selectedDepartmentId = departmentId;
      selectedDoctorId = null;

      doctors = [];
      doctorError = null;
      loadingDoctors = true;
    });

    notifySelection();

    try {
      final data = await getList('/api/departments/$departmentId/doctors');

      if (!mounted ||
          request != doctorRequest ||
          selectedDepartmentId != departmentId) {
        return;
      }

      setState(() {
        doctors = data
            .where((doctor) => doctor['is_available'] == true)
            .toList();

        loadingDoctors = false;
      });
    } catch (e) {
      if (!mounted || request != doctorRequest) {
        return;
      }

      setState(() {
        doctorError = e.toString();
        loadingDoctors = false;
      });
    }
  }

  Widget detailRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(icon, color: Colors.teal, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }

  Widget doctorDetails(Map<String, dynamic> doctor) {
    final qualification = doctor['qualification']?.toString() ?? '';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.teal.shade50,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const CircleAvatar(
                backgroundColor: Colors.white,
                child: Icon(Icons.person, color: Colors.teal),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      doctor['name'].toString(),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(doctor['specialization'].toString()),
                  ],
                ),
              ),
            ],
          ),

          const Divider(height: 24),

          detailRow(
            Icons.school,
            qualification.isEmpty
                ? 'Qualification not specified'
                : qualification,
          ),

          detailRow(
            Icons.work_outline,
            '${doctor['experience_years']} years experience',
          ),

          detailRow(
            Icons.schedule,
            '${doctor['avg_consultation_minutes']} min '
            'average consultation',
          ),

          const SizedBox(height: 8),

          const Chip(
            avatar: Icon(Icons.check_circle, color: Colors.green, size: 18),
            label: Text('Available - Demo'),
          ),
        ],
      ),
    );
  }

  Widget errorCard(String message, VoidCallback retry) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Text(message, style: const TextStyle(color: Colors.red)),
          TextButton(
            onPressed: widget.enabled ? retry : null,
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final doctor = selectedDoctor;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.medical_services, color: Colors.teal),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Select Consultation',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh Departments',
                  onPressed: !widget.enabled || loadingDepartments
                      ? null
                      : () => loadDepartments(),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),

            const SizedBox(height: 8),

            const Text(
              'Explore active departments and available '
              'demo doctors.',
            ),

            const SizedBox(height: 16),

            if (loadingDepartments)
              const Center(child: CircularProgressIndicator())
            else if (departmentError != null)
              errorCard(departmentError!, () => loadDepartments())
            else if (departments.isEmpty)
              const Text(
                'No active departments are available.',
                textAlign: TextAlign.center,
              )
            else ...[
              DropdownButtonFormField<int>(
                key: ValueKey('department-$selectedDepartmentId'),
                initialValue: selectedDepartmentId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Select Department',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.medical_services),
                ),
                items: departments.map((department) {
                  return DropdownMenuItem<int>(
                    value: department['department_id'] as int,
                    child: Text(
                      department['name'].toString(),
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: !widget.enabled
                    ? null
                    : (value) {
                        if (value != null) {
                          loadDoctors(value);
                        }
                      },
              ),

              const SizedBox(height: 16),

              if (selectedDepartmentId != null) ...[
                if (loadingDoctors)
                  const Center(child: CircularProgressIndicator())
                else if (doctorError != null)
                  errorCard(
                    doctorError!,
                    () => loadDoctors(selectedDepartmentId!),
                  )
                else if (doctors.isEmpty)
                  const Text(
                    'No available doctors in this department.',
                    style: TextStyle(color: Colors.orange),
                  )
                else
                  DropdownButtonFormField<int>(
                    key: ValueKey(
                      'doctor-$selectedDepartmentId-'
                      '$selectedDoctorId',
                    ),
                    initialValue: selectedDoctorId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Select Doctor',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.person),
                    ),
                    items: doctors.map((doctor) {
                      return DropdownMenuItem<int>(
                        value: doctor['doctor_id'] as int,
                        child: Text(
                          doctor['name'].toString(),
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: !widget.enabled
                        ? null
                        : (value) {
                            setState(() {
                              selectedDoctorId = value;
                            });

                            notifySelection();
                          },
                  ),
              ],

              if (doctor != null) ...[
                const SizedBox(height: 16),
                doctorDetails(doctor),
              ],
            ],

            const SizedBox(height: 16),

            const Text(
              'Select a department and doctor before booking. '
              'Tokens are managed in a shared hospital-level queue. '
              'Doctor credentials and availability are not '
              'independently verified. Demo bookings only.',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
