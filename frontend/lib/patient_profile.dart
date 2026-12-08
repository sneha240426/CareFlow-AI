import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'auth_session.dart';
import 'api_config.dart';

class PatientProfilePage extends StatefulWidget {
  const PatientProfilePage({super.key});

  @override
  State<PatientProfilePage> createState() =>
      _PatientProfilePageState();
}

class _PatientProfilePageState
    extends State<PatientProfilePage> {
  final formKey = GlobalKey<FormState>();

  final ageController = TextEditingController();
  final phoneController = TextEditingController();

  final String baseUrl = ApiConfig.baseUrl;

  Map<String, dynamic>? profile;

  bool loading = true;
  bool saving = false;
  bool canCreate = false;

  String error = '';

  Map<String, String> get headers => {
        'Authorization': 'Bearer ${AuthSession.token}',
        'Content-Type': 'application/json',
      };

  @override
  void initState() {
    super.initState();
    loadProfile();
  }

  @override
  void dispose() {
    ageController.dispose();
    phoneController.dispose();
    super.dispose();
  }

  Future<void> loadProfile() async {
    setState(() {
      loading = true;
      error = '';
      canCreate = false;
      profile = null;
    });

    try {
      final response = await http.get(
        Uri.parse('$baseUrl/api/patients/me'),
        headers: headers,
      ).timeout(const Duration(seconds: 30));

      final data = jsonDecode(response.body);

      if (!mounted) return;

      setState(() {
        if (response.statusCode == 200) {
          profile = Map<String, dynamic>.from(data);
        } else if (response.statusCode == 404) {
          canCreate = true;
        } else {
          error = data['error'] ?? 'Unable to load profile.';
        }
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        error = 'Unable to connect to the server.';
      });
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  Future<void> saveProfile() async {
    if (saving || !canCreate) return;

    if (!formKey.currentState!.validate()) return;

    if (!AuthSession.isLoggedIn ||
        AuthSession.role != 'patient') {
      setState(() {
        error = 'Patient login required.';
      });
      return;
    }

    setState(() {
      saving = true;
      error = '';
    });

    try {
      final response = await http.post(
        Uri.parse('$baseUrl/api/patients'),
        headers: headers,
        body: jsonEncode({
          'age': int.parse(ageController.text.trim()),
          'phone': phoneController.text.trim(),
        }),
      ).timeout(const Duration(seconds: 30));

      final data = jsonDecode(response.body);

      if (!mounted) return;

      if (response.statusCode == 201) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Colors.green,
            content: Text(
              'Patient profile created successfully.',
            ),
          ),
        );

        await loadProfile();
      } else if (response.statusCode == 409) {
        await loadProfile();
      } else {
        setState(() {
          error = data['error'] ?? 'Profile creation failed.';
        });
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        error =
            'Profile creation result unavailable. '
            'Refresh before trying again.';
        canCreate = false;
      });
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  Widget detailRow(
    IconData icon,
    String label,
    String value,
  ) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: Colors.teal),
      title: Text(label),
      subtitle: Text(
        value,
        style: const TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  Widget existingProfile() {
    final data = profile!;

    return Card(
      color: Colors.white,
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Center(
              child: CircleAvatar(
                radius: 45,
                backgroundColor: Colors.teal,
                child: Icon(
                  Icons.person,
                  size: 50,
                  color: Colors.white,
                ),
              ),
            ),

            const SizedBox(height: 20),

            const Center(
              child: Chip(
                avatar: Icon(
                  Icons.check_circle,
                  color: Colors.green,
                ),
                label: Text('Profile Completed'),
              ),
            ),

            const Divider(height: 32),

            detailRow(
              Icons.badge,
              'Patient ID',
              '${data['patient_id']}',
            ),

            detailRow(
              Icons.person,
              'Full Name',
              '${data['name']}',
            ),

            detailRow(
              Icons.email,
              'Email Address',
              AuthSession.email ?? '',
            ),

            detailRow(
              Icons.cake,
              'Age',
              '${data['age']} years',
            ),

            detailRow(
              Icons.phone,
              'Mobile Number',
              '${data['phone']}',
            ),

            const SizedBox(height: 20),

            const Text(
              'Your profile is ready for demo hospital '
              'queue token booking.',
              style: TextStyle(
                color: Colors.teal,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget createProfileForm() {
    return Card(
      color: Colors.white,
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Create Patient Profile',
                style: TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.bold,
                  color: Colors.teal,
                ),
              ),

              const SizedBox(height: 10),

              const Text(
                'Complete your profile before booking '
                'a hospital queue token.',
              ),

              const SizedBox(height: 24),

              InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Full Name',
                  prefixIcon: Icon(Icons.person),
                  border: OutlineInputBorder(),
                ),
                child: Text(AuthSession.name ?? ''),
              ),

              const SizedBox(height: 16),

              InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Email Address',
                  prefixIcon: Icon(Icons.email),
                  border: OutlineInputBorder(),
                ),
                child: Text(AuthSession.email ?? ''),
              ),

              const SizedBox(height: 16),

              TextFormField(
                controller: ageController,
                enabled: !saving,
                keyboardType: TextInputType.text,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(3),
                ],
                decoration: const InputDecoration(
                  labelText: 'Age',
                  hintText: 'Enter age in years',
                  prefixIcon: Icon(Icons.cake),
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  final age = int.tryParse(value ?? '');

                  if (age == null) {
                    return 'Please enter your age';
                  }

                  if (age < 0 || age > 120) {
                    return 'Enter a valid age (0–120)';
                  }

                  return null;
                },
              ),

              const SizedBox(height: 16),

              TextFormField(
                controller: phoneController,
                enabled: !saving,
                keyboardType: TextInputType.text,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
                decoration: const InputDecoration(
                  labelText: 'Mobile Number',
                  hintText: 'Enter 10-digit mobile number',
                  prefixIcon: Icon(Icons.phone),
                  prefixText: '+91 ',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  final phone = value?.trim() ?? '';

                  if (!RegExp(r'^[6-9][0-9]{9}$')
                      .hasMatch(phone)) {
                    return 'Enter a valid Indian mobile number';
                  }

                  return null;
                },
              ),

              const SizedBox(height: 24),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: saving ? null : saveProfile,
                  icon: saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.save),
                  label: Text(
                    saving ? 'Saving...' : 'Save Profile',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.teal,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.all(20),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F7F8),

      appBar: AppBar(
        title: const Text('My Patient Profile'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Refresh Profile',
            onPressed: loading || saving
                ? null
                : loadProfile,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),

      body: loading
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 650,
                  ),
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Patient Profile',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: Colors.teal,
                        ),
                      ),

                      const SizedBox(height: 12),

                      const Text(
                        'College demonstration only. '
                        'Use fictional patient details for testing.',
                      ),

                      const SizedBox(height: 20),

                      if (error.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(
                            bottom: 16,
                          ),
                          child: Text(
                            error,
                            style: const TextStyle(
                              color: Colors.red,
                            ),
                          ),
                        ),

                      if (profile != null)
                        existingProfile()
                      else if (canCreate)
                        createProfileForm()
                      else
                        ElevatedButton.icon(
                          onPressed: saving
                              ? null
                              : loadProfile,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Retry'),
                        ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}