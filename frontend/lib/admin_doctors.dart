
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'auth_session.dart';
import 'api_config.dart';

class AdminDoctorsPage extends StatefulWidget {
  const AdminDoctorsPage({super.key});

  @override
  State<AdminDoctorsPage> createState() =>
      _AdminDoctorsPageState();
}

class _AdminDoctorsPageState extends State<AdminDoctorsPage> {
  final String baseUrl = ApiConfig.baseUrl;

  List<dynamic> hospitals = [];
  List<dynamic> departments = [];
  List<dynamic> doctors = [];

  int? selectedHospitalId;

  bool get demoMode => (selectedHospitalId ?? 0) < 0;
  int? selectedDepartmentId;

  bool isLoading = true;
  bool isSaving = false;
  String? errorMessage;

  Map<String, String> get headers => {
        'Authorization': 'Bearer ${AuthSession.token}',
        'Content-Type': 'application/json',
      };

  bool get departmentActive => departments.any(
        (d) =>
            d['department_id'] == selectedDepartmentId &&
            d['is_active'] == true,
      );

  @override
  void initState() {
    super.initState();
    loadHospitals();
  }

  String apiError(http.Response response) {
    try {
      final data = jsonDecode(response.body);
      return data['error']?.toString() ??
          'Request failed (${response.statusCode})';
    } catch (_) {
      return 'Request failed (${response.statusCode})';
    }
  }

  void showMessage(String message, {bool error = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? Colors.red : Colors.teal,
      ),
    );
  }

  Future<List<dynamic>> getList(String path) async {
    final response = await http.get(
      Uri.parse('$baseUrl$path'),
      headers: headers,
    ).timeout(ApiConfig.requestTimeout);

    if (response.statusCode != 200) {
      throw Exception(apiError(response));
    }

    return jsonDecode(response.body) as List<dynamic>;
  }

  void handleError(Object error) {
    if (!mounted) return;

    setState(() {
      errorMessage = error.toString();
      isLoading = false;
    });
  }

  Future<void> loadHospitals() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
      departments = [];
      doctors = [];
    });

    try {
      final data = await getList('/api/admin/hospitals');
      final demoHospitals = await getList('/api/admin/demo/hospitals');

      for (final hospital in demoHospitals) {
        data.add({
          'hospital_id': -(hospital['demo_hospital_id'] as int),
          'name': "${hospital['name']} (DEMO)",
          'is_verified': false,
          'demo': true,
        });
      }

      if (!mounted) return;

      setState(() {
        hospitals = data.where(
          (h) => h['is_verified'] == true || h['demo'] == true,
        ).toList();

        if (!hospitals.any(
          (h) => h['hospital_id'] == selectedHospitalId,
        )) {
          selectedHospitalId = hospitals.isEmpty
              ? null
              : hospitals.first['hospital_id'] as int;
          selectedDepartmentId = null;
        }
      });

      if (selectedHospitalId != null) {
        await loadDepartments();
      } else {
        setState(() => isLoading = false);
      }
    } catch (e) {
      handleError(e);
    }
  }

  Future<void> loadDepartments() async {
    final hospitalId = selectedHospitalId;

    if (hospitalId == null) return;

    setState(() {
      isLoading = true;
      errorMessage = null;
      departments = [];
      doctors = [];
    });

    try {
      final data = await getList(
        hospitalId < 0
            ? '/api/admin/demo/catalog/${-hospitalId}'
            : '/api/admin/departments/$hospitalId',
      );

      if (!mounted) return;

      setState(() {
        departments = data;

        if (!departments.any(
          (d) => d['department_id'] == selectedDepartmentId,
        )) {
          selectedDepartmentId = departments.isEmpty
              ? null
              : departments.first['department_id'] as int;
        }
      });

      if (selectedDepartmentId != null) {
        await loadDoctors();
      } else {
        setState(() => isLoading = false);
      }
    } catch (e) {
      handleError(e);
    }
  }

  Future<void> loadDoctors() async {
    final departmentId = selectedDepartmentId;

    if (departmentId == null) return;

    setState(() {
      isLoading = true;
      errorMessage = null;
      doctors = [];
    });

    try {
      final hospitalId = selectedHospitalId;
      if (hospitalId == null) return;

      final List<dynamic> data;

      if (hospitalId < 0) {
        final catalog = await getList(
          '/api/admin/demo/catalog/${-hospitalId}',
        );

        data = [
          for (final department in catalog)
            if (department['department_id'] == departmentId)
              ...department['doctors'] as List,
        ];
      } else {
        data = await getList(
          '/api/admin/doctors/$departmentId',
        );
      }

      if (selectedHospitalId != hospitalId ||
          selectedDepartmentId != departmentId) {
        return;
      }

      if (!mounted) return;

      setState(() {
        doctors = data;
        isLoading = false;
      });
    } catch (e) {
      handleError(e);
    }
  }

  Future<void> openDoctorDialog({
    Map<String, dynamic>? doctor,
  }) async {
    if (isLoading ||
        isSaving ||
        selectedDepartmentId == null) {
      return;
    }

    final departmentId = selectedDepartmentId!;
    final editing = doctor != null;
    final formKey = GlobalKey<FormState>();

    final nameController = TextEditingController(
      text: doctor?['name']?.toString() ?? '',
    );

    final specializationController = TextEditingController(
      text: doctor?['specialization']?.toString() ?? '',
    );

    final qualificationController = TextEditingController(
      text: doctor?['qualification']?.toString() ?? '',
    );

    final experienceController = TextEditingController(
      text: doctor?['experience_years']?.toString() ?? '0',
    );

    final durationController = TextEditingController(
      text: doctor?['avg_consultation_minutes']
              ?.toString() ??
          '10',
    );

    bool available = departmentActive &&
        (doctor?['is_available'] ?? true) == true;

    Widget textField(
      TextEditingController controller,
      String label, {
      bool requiredField = true,
    }) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextFormField(
          controller: controller,
          maxLength: 150,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
          validator: (value) {
            if (requiredField &&
                (value == null || value.trim().isEmpty)) {
              return 'Enter $label';
            }
            return null;
          },
        ),
      );
    }

    Widget numberField(
      TextEditingController controller,
      String label,
      int minimum,
      int maximum,
    ) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextFormField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
          validator: (value) {
            final number = int.tryParse(value?.trim() ?? '');

            if (number == null ||
                number < minimum ||
                number > maximum) {
              return 'Enter a number from $minimum to $maximum';
            }
            return null;
          },
        ),
      );
    }

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(
                editing ? 'Edit Doctor' : 'Add Doctor',
              ),
              content: SizedBox(
                width: 450,
                child: Form(
                  key: formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        textField(
                          nameController,
                          'Doctor Name',
                        ),
                        textField(
                          specializationController,
                          'Specialization',
                        ),
                        textField(
                          qualificationController,
                          'Qualification (Optional)',
                          requiredField: false,
                        ),
                        if (!demoMode)
                          numberField(
                          experienceController,
                          'Experience (Years)',
                          0,
                          70,
                        ),
                        numberField(
                          durationController,
                          'Average Consultation (Minutes)',
                          1,
                          120,
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Available'),
                          subtitle: Text(
                            departmentActive
                                ? 'Available for demo consultations'
                                : 'Department is inactive',
                          ),
                          value: available,
                          onChanged: departmentActive
                              ? (value) {
                                  setDialogState(() {
                                    available = value;
                                  });
                                }
                              : null,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () =>
                      Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    if (!formKey.currentState!.validate()) {
                      return;
                    }

                    Navigator.pop(dialogContext, {
                      'name': nameController.text.trim(),
                      'specialization':
                          specializationController.text.trim(),
                      'qualification':
                          qualificationController.text.trim(),
                      'experience_years': int.parse(
                        experienceController.text.trim(),
                      ),
                      'avg_consultation_minutes': int.parse(
                        durationController.text.trim(),
                      ),
                      'is_available': available,
                    });
                  },
                  child: Text(editing ? 'Save' : 'Add'),
                ),
              ],
            );
          },
        );
      },
    );

    await Future<void>.delayed(
      const Duration(milliseconds: 350),
    );

    nameController.dispose();
    specializationController.dispose();
    qualificationController.dispose();
    experienceController.dispose();
    durationController.dispose();

    if (!mounted || result == null) return;

    if (editing) {
      await saveDoctor(
        doctorId: doctor['doctor_id'] as int,
        data: result,
      );
    } else {
      await saveDoctor(
        data: {
          ...result,
          'department_id': departmentId,
        },
      );
    }
  }

  Future<void> saveDoctor({
    int? doctorId,
    required Map<String, dynamic> data,
  }) async {
    if (isSaving) return;

    setState(() => isSaving = true);

    try {
      if (!AuthSession.isLoggedIn) {
        throw Exception('Session expired. Please log in.');
      }

      final hospitalId = selectedHospitalId;
      if (hospitalId == null) return;

      final demo = hospitalId < 0;

      final uri = Uri.parse(
        demo
            ? '$baseUrl/api/admin/demo/catalog/${-hospitalId}'
            : doctorId == null
                ? '$baseUrl/api/admin/doctors'
                : '$baseUrl/api/admin/doctors/$doctorId',
      );

      final payload = <String, dynamic>{...data};

      if (demo) {
        payload.remove('experience_years');
        payload['action'] = doctorId == null
            ? 'add_doctor'
            : 'update_doctor';

        if (doctorId != null) {
          payload['doctor_id'] = doctorId;

          final current = doctors.firstWhere(
            (d) => d['doctor_id'] == doctorId,
          );

          payload['avg_consultation_minutes'] ??=
              current['avg_consultation_minutes'];

          payload['is_available'] ??=
              current['is_available'];
        }
      }

      final response = await (
        demo || doctorId == null
            ? http.post(
                uri,
                headers: headers,
                body: jsonEncode(payload),
              )
            : http.patch(
                uri,
                headers: headers,
                body: jsonEncode(payload),
              )
      ).timeout(ApiConfig.requestTimeout);

      if (!mounted) return;

      if (response.statusCode == 200 ||
          response.statusCode == 201) {
        final result = jsonDecode(response.body);

        showMessage(
          result['message']?.toString() ??
              'Doctor saved successfully',
        );

        await loadDoctors();
      } else {
        showMessage(
          apiError(response),
          error: true,
        );
      }
    } catch (e) {
      showMessage(
        'Save not confirmed. Refresh before retrying. $e',
        error: true,
      );
    } finally {
      if (mounted) {
        setState(() => isSaving = false);
      }
    }
  }

  Future<void> toggleAvailability(
    Map<String, dynamic> doctor,
  ) async {
    final available = doctor['is_available'] == true;

    if (!available && !departmentActive) {
      showMessage(
        'Activate the department first.',
        error: true,
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(
            available
                ? 'Set Doctor Unavailable'
                : 'Set Doctor Available',
          ),
          content: Text(
            'Change availability for ${doctor['name']}?',
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, true),
              child: const Text('Confirm'),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmed != true) return;

    await saveDoctor(
      doctorId: doctor['doctor_id'] as int,
      data: {'is_available': !available},
    );
  }

  Widget summaryCard(
    String label,
    int count,
    Color color,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Text(
              '$count',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget detailRow(IconData icon, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(icon, size: 20, color: Colors.teal),
          const SizedBox(width: 10),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  Widget doctorCard(Map<String, dynamic> doctor) {
    final available = doctor['is_available'] == true;

    final qualification =
        doctor['qualification']?.toString() ?? '';

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CircleAvatar(
                  radius: 24,
                  backgroundColor: Color(0xFFE0F2F1),
                  child: Icon(
                    Icons.person,
                    color: Colors.teal,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: [
                      Text(
                        doctor['name'].toString(),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        doctor['specialization'].toString(),
                      ),
                      Text(
                        'Doctor ID: ${doctor['doctor_id']}',
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 10),

            Chip(
              label: Text(
                available ? 'Available' : 'Unavailable',
              ),
              backgroundColor: available
                  ? Colors.green.shade50
                  : Colors.orange.shade50,
              labelStyle: TextStyle(
                color: available
                    ? Colors.green.shade800
                    : Colors.orange.shade900,
              ),
            ),

            if (!departmentActive)
              const Text(
                'Department inactive: hidden from patients.',
                style: TextStyle(color: Colors.orange),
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

            const Divider(height: 24),

            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: isSaving
                      ? null
                      : () => openDoctorDialog(
                            doctor: doctor,
                          ),
                  icon: const Icon(Icons.edit),
                  label: const Text('Edit Doctor'),
                ),

                OutlinedButton.icon(
                  onPressed: isSaving ||
                          (!available && !departmentActive)
                      ? null
                      : () => toggleAvailability(doctor),
                  icon: Icon(
                    available
                        ? Icons.power_settings_new
                        : Icons.check_circle_outline,
                  ),
                  label: Text(
                    available
                        ? 'Set Unavailable'
                        : 'Set Available',
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: available
                        ? Colors.red
                        : Colors.green,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final availableCount = doctors.where(
      (doctor) => doctor['is_available'] == true,
    ).length;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F8F8),

      appBar: AppBar(
        title: const Text('Doctor Management'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: isLoading || isSaving
                ? null
                : loadHospitals,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),

      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: ConstrainedBox(
                  constraints:
                      const BoxConstraints(maxWidth: 950),
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Manage Hospital Doctors',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 8),

                      const Text(
                        'Add, edit and manage doctor availability.',
                      ),

                      const SizedBox(height: 20),

                      if (errorMessage != null)
                        Card(
                          color: Colors.red.shade50,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              children: [
                                Text(errorMessage!),
                                TextButton(
                                  onPressed: isSaving
                                      ? null
                                      : loadHospitals,
                                  child: const Text('Retry'),
                                ),
                              ],
                            ),
                          ),
                        )

                      else if (hospitals.isEmpty)
                        const Card(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'No approved or activated demo hospitals available.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )

                      else ...[
                        DropdownButtonFormField<int>(
                          key: ValueKey(
                            'hospital-$selectedHospitalId',
                          ),
                          initialValue: selectedHospitalId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Select Hospital',
                            border: OutlineInputBorder(),
                            prefixIcon:
                                Icon(Icons.local_hospital),
                          ),
                          items: hospitals.map((hospital) {
                            return DropdownMenuItem<int>(
                              value:
                                  hospital['hospital_id'] as int,
                              child: Text(
                                hospital['name'].toString(),
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                          onChanged: isSaving
                              ? null
                              : (value) {
                                  setState(() {
                                    selectedHospitalId = value;
                                    selectedDepartmentId = null;
                                  });
                                  loadDepartments();
                                },
                        ),

                        const SizedBox(height: 16),

                        if (demoMode)
                          Card(
                            color: Colors.orange.shade50,
                            child: const Padding(
                              padding: EdgeInsets.all(16),
                              child: Text(
                                'DEMO MODE: Synthetic doctor profiles. '
                                'Not real medical appointments.',
                              ),
                            ),
                          ),

                        if (departments.isEmpty)
                          const Card(
                            child: Padding(
                              padding: EdgeInsets.all(24),
                              child: Text(
                                'No departments available. '
                                'Add a department first.',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          )

                        else ...[
                          DropdownButtonFormField<int>(
                            key: ValueKey(
                              'department-$selectedDepartmentId',
                            ),
                            initialValue: selectedDepartmentId,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Select Department',
                              border: OutlineInputBorder(),
                              prefixIcon:
                                  Icon(Icons.medical_services),
                            ),
                            items: departments.map((department) {
                              final active =
                                  department['is_active'] == true;

                              return DropdownMenuItem<int>(
                                value: department['department_id']
                                    as int,
                                child: Text(
                                  '${department['name']}'
                                  '${active ? '' : ' (Inactive)'}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            }).toList(),
                            onChanged: isSaving
                                ? null
                                : (value) {
                                    setState(() {
                                      selectedDepartmentId = value;
                                    });
                                    loadDoctors();
                                  },
                          ),

                          const SizedBox(height: 20),

                          if (!departmentActive)
                            Card(
                              color: Colors.orange.shade50,
                              child: const Padding(
                                padding: EdgeInsets.all(16),
                                child: Text(
                                  'This department is inactive. '
                                  'Patients cannot see its doctors. '
                                  'Activate the department to add '
                                  'new doctors.',
                                ),
                              ),
                            ),

                          Row(
                            children: [
                              Expanded(
                                child: summaryCard(
                                  'Total Doctors',
                                  doctors.length,
                                  Colors.teal,
                                ),
                              ),
                              Expanded(
                                child: summaryCard(
                                  'Available Flag',
                                  availableCount,
                                  Colors.green,
                                ),
                              ),
                              Expanded(
                                child: summaryCard(
                                  'Unavailable',
                                  doctors.length - availableCount,
                                  Colors.orange,
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 20),

                          FilledButton.icon(
                            onPressed: isSaving ||
                                    !departmentActive
                                ? null
                                : () => openDoctorDialog(),
                            icon: const Icon(Icons.add),
                            label: const Text('Add Doctor'),
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.teal,
                              padding: const EdgeInsets.all(18),
                            ),
                          ),

                          if (isSaving)
                            const Padding(
                              padding: EdgeInsets.only(top: 12),
                              child: LinearProgressIndicator(),
                            ),

                          const SizedBox(height: 24),

                          const Text(
                            'Department Doctors',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),

                          const SizedBox(height: 12),

                          if (doctors.isEmpty)
                            const Card(
                              child: Padding(
                                padding: EdgeInsets.all(24),
                                child: Text(
                                  'No doctors added to this '
                                  'department yet.',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),

                          ...doctors.map(
                            (doctor) => doctorCard(
                              Map<String, dynamic>.from(doctor),
                            ),
                          ),
                        ],
                      ],

                      const SizedBox(height: 20),

                      Card(
                        color: Colors.amber.shade50,
                        child: const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text(
                            'College project demonstration. '
                            'Doctor details, qualifications and '
                            'availability are demo records and '
                            'are not independently verified. '
                            'Consultation duration is an estimate.',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
