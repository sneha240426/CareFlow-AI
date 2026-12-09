
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'auth_session.dart';
import 'api_config.dart';

class AdminDepartmentsPage extends StatefulWidget {
  const AdminDepartmentsPage({super.key});

  @override
  State<AdminDepartmentsPage> createState() =>
      _AdminDepartmentsPageState();
}

class _AdminDepartmentsPageState
    extends State<AdminDepartmentsPage> {
  final String baseUrl = ApiConfig.baseUrl;

  List<dynamic> hospitals = [];
  List<dynamic> departments = [];

  int? selectedHospitalId;

  bool isLoading = true;
  bool isSaving = false;

  String? errorMessage;

  Map<String, String> get headers => {
        'Authorization': 'Bearer ${AuthSession.token}',
        'Content-Type': 'application/json',
      };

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
        backgroundColor:
            error ? Colors.red : Colors.teal,
      ),
    );
  }

  Future<void> loadHospitals() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
      departments = [];
    });

    try {
      final response = await http.get(
        Uri.parse('$baseUrl/api/admin/hospitals'),
        headers: headers,
      ).timeout(ApiConfig.requestTimeout);

      if (response.statusCode != 200) {
        throw Exception(apiError(response));
      }

      final data = jsonDecode(response.body) as List;

      final approved = data.where(
        (hospital) => hospital['is_verified'] == true,
      ).toList();

      final demoResponse = await http.get(
        Uri.parse('$baseUrl/api/admin/demo/hospitals'),
        headers: headers,
      ).timeout(ApiConfig.requestTimeout);

      if (demoResponse.statusCode != 200) {
        throw Exception(apiError(demoResponse));
      }

      final demoHospitals = jsonDecode(demoResponse.body) as List;

      for (final hospital in demoHospitals) {
        approved.add({
          'hospital_id': -(hospital['demo_hospital_id'] as int),
          'name': "${hospital['name']} (DEMO)",
          'demo': true,
        });
      }

      if (!mounted) return;

      setState(() {
        hospitals = approved;

        if (!hospitals.any(
          (h) => h['hospital_id'] == selectedHospitalId,
        )) {
          selectedHospitalId = hospitals.isEmpty
              ? null
              : hospitals.first['hospital_id'] as int;
        }
      });

      if (selectedHospitalId != null) {
        await loadDepartments();
      } else {
        setState(() => isLoading = false);
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        hospitals = [];
        selectedHospitalId = null;
        departments = [];
        errorMessage = e.toString();
        isLoading = false;
      });
    }
  }

  Future<void> loadDepartments() async {
    final hospitalId = selectedHospitalId;

    if (hospitalId == null) return;

    setState(() {
      isLoading = true;
      errorMessage = null;
      departments = [];
    });

    try {
      final response = await http.get(
        Uri.parse(
          hospitalId < 0
              ? '$baseUrl/api/admin/demo/catalog/${-hospitalId}'
              : '$baseUrl/api/admin/departments/$hospitalId',
        ),
        headers: headers,
      ).timeout(ApiConfig.requestTimeout);

      if (response.statusCode != 200) {
        throw Exception(apiError(response));
      }

      final data = jsonDecode(response.body) as List;

      if (!mounted ||
          selectedHospitalId != hospitalId) {
        return;
      }

      setState(() {
        departments = data;
        isLoading = false;
      });
    } catch (e) {
      if (!mounted ||
          selectedHospitalId != hospitalId) {
        return;
      }

      setState(() {
        errorMessage = e.toString();
        isLoading = false;
      });
    }
  }

  Future<void> openDepartmentDialog({
    Map<String, dynamic>? department,
  }) async {
    if (isSaving || isLoading ||
        selectedHospitalId == null) {
      return;
    }

    final hospitalId = selectedHospitalId!;
    final formKey = GlobalKey<FormState>();

    final nameController = TextEditingController(
      text: department?['name']?.toString() ?? '',
    );

    final descriptionController = TextEditingController(
      text: department?['description']?.toString() ?? '',
    );

    final editing = department != null;

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(
            editing ? 'Edit Department' : 'Add Department',
          ),
          content: SizedBox(
            width: 420,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: nameController,
                      maxLength: 100,
                      decoration: const InputDecoration(
                        labelText: 'Department Name',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.medical_services),
                      ),
                      validator: (value) {
                        if (value == null ||
                            value.trim().isEmpty) {
                          return 'Enter department name';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: descriptionController,
                      maxLines: 3,
                      maxLength: 500,
                      decoration: const InputDecoration(
                        labelText: 'Description (Optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (!formKey.currentState!.validate()) {
                  return;
                }

                Navigator.pop(dialogContext, {
                  'name': nameController.text.trim(),
                  'description':
                      descriptionController.text.trim(),
                });
              },
              child: Text(editing ? 'Save' : 'Add'),
            ),
          ],
        );
      },
    );

    final nameData = result;

    // Allow the dialog transition to finish before disposal.
    await Future<void>.delayed(
      const Duration(milliseconds: 350),
    );

    nameController.dispose();
    descriptionController.dispose();

    if (!mounted || nameData == null) return;

    if (editing) {
      await saveDepartment(
        departmentId: department['department_id'] as int,
        data: nameData,
      );
    } else {
      await saveDepartment(
        data: {
          ...nameData,
          'hospital_id': hospitalId,
        },
      );
    }
  }

  Future<void> saveDepartment({
    int? departmentId,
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
            : departmentId == null
                ? '$baseUrl/api/admin/departments'
                : '$baseUrl/api/admin/departments/$departmentId',
      );

      final payload = demo
          ? <String, dynamic>{
              ...data,
              'action': departmentId == null
                  ? 'add_department'
                  : 'update_department',
              'department_id': ?departmentId,
            }
          : data;

      if (demo) payload.remove('hospital_id');

      final response = await (
        demo || departmentId == null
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
              'Department saved successfully',
        );

        await loadDepartments();
      } else {
        showMessage(apiError(response), error: true);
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

  Future<void> toggleDepartment(
    Map<String, dynamic> department,
  ) async {
    final active = department['is_active'] == true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(
            active
                ? 'Deactivate Department'
                : 'Activate Department',
          ),
          content: Text(
            active
                ? 'Deactivate ${department['name']}? '
                    'Patients will no longer see this department.'
                : 'Activate ${department['name']}?',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Confirm'),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmed != true) return;

    await saveDepartment(
      departmentId: department['department_id'] as int,
      data: {'is_active': !active},
    );
  }

  Widget summaryCard(
    String title,
    int count,
    IconData icon,
    Color color,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Icon(icon, color: color, size: 30),
            const SizedBox(height: 8),
            Text(
              '$count',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            Text(
              title,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget departmentCard(Map<String, dynamic> department) {
    final active = department['is_active'] == true;
    final description =
        department['description']?.toString() ?? '';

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
                  backgroundColor: Color(0xFFE0F2F1),
                  child: Icon(
                    Icons.medical_services,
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
                        department['name'].toString(),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Department ID: '
                        '${department['department_id']}',
                      ),
                    ],
                  ),
                ),
                Chip(
                  label: Text(
                    active ? 'Active' : 'Inactive',
                  ),
                  backgroundColor: active
                      ? Colors.green.shade50
                      : Colors.orange.shade50,
                  labelStyle: TextStyle(
                    color: active
                        ? Colors.green.shade800
                        : Colors.orange.shade900,
                  ),
                ),
              ],
            ),
            if (description.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(description),
            ],
            const Divider(height: 28),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: isSaving
                      ? null
                      : () => openDepartmentDialog(
                            department: department,
                          ),
                  icon: const Icon(Icons.edit),
                  label: const Text('Edit'),
                ),
                OutlinedButton.icon(
                  onPressed: isSaving
                      ? null
                      : () => toggleDepartment(department),
                  icon: Icon(
                    active
                        ? Icons.power_settings_new
                        : Icons.check_circle_outline,
                  ),
                  label: Text(
                    active ? 'Deactivate' : 'Activate',
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor:
                        active ? Colors.red : Colors.green,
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
    final activeCount = departments.where(
      (department) => department['is_active'] == true,
    ).length;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F8F8),
      appBar: AppBar(
        title: const Text('Department Management'),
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
                        'Manage Hospital Departments',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Create, edit and manage department availability.',
                      ),
                      const SizedBox(height: 20),

                      if (errorMessage != null)
                        Card(
                          color: Colors.red.shade50,
                          child: Padding(
                            padding:
                                const EdgeInsets.all(16),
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
                              'No approved or activated demo hospitals available. '
                              'Obtain approval or activate Demo Hospital Management.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      else ...[
                        DropdownButtonFormField<int>(
                          key: ValueKey(selectedHospitalId),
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
                                  });
                                  loadDepartments();
                                },
                        ),

                        const SizedBox(height: 20),

                        if ((selectedHospitalId ?? 0) < 0)
                          Card(
                            color: Colors.orange.shade50,
                            child: const Padding(
                              padding: EdgeInsets.all(16),
                              child: Text(
                                'DEMO MODE: Simulated departments only. '
                                'Not an approved hospital service.',
                              ),
                            ),
                          ),

                        Row(
                          children: [
                            Expanded(
                              child: summaryCard(
                                'Total Departments',
                                departments.length,
                                Icons.apartment,
                                Colors.teal,
                              ),
                            ),
                            Expanded(
                              child: summaryCard(
                                'Active Departments',
                                activeCount,
                                Icons.check_circle,
                                Colors.green,
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 20),

                        FilledButton.icon(
                          onPressed: isSaving
                              ? null
                              : () => openDepartmentDialog(),
                          icon: const Icon(Icons.add),
                          label: const Text('Add Department'),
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
                          'Hospital Departments',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        const SizedBox(height: 12),

                        if (departments.isEmpty)
                          const Card(
                            child: Padding(
                              padding: EdgeInsets.all(24),
                              child: Text(
                                'No departments added yet.',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),

                        ...departments.map(
                          (department) => departmentCard(
                            Map<String, dynamic>.from(department),
                          ),
                        ),
                      ],

                      const SizedBox(height: 20),

                      Card(
                        color: Colors.amber.shade50,
                        child: const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text(
                            'College project demonstration. '
                            'Department information is managed by '
                            'the demo hospital administrator and '
                            'is not independently verified.',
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
