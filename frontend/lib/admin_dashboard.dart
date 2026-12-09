import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import 'auth_session.dart';
import 'api_config.dart';
import 'hospital_registration.dart';
import 'my_hospitals.dart';
import 'admin_queue.dart';
import 'admin_ai_prediction.dart';
import 'admin_analytics.dart';
import 'admin_departments.dart';
import 'admin_doctors.dart';
import 'admin_demo.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  final String baseUrl = ApiConfig.baseUrl;

  Map<String, dynamic>? statistics;

  bool loading = true;
  bool refreshing = false;

  String? error;
  DateTime? lastUpdated;
  Timer? refreshTimer;

  @override
  void initState() {
    super.initState();

    loadStatistics();

    refreshTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted && AuthSession.isLoggedIn && !refreshing) {
        loadStatistics();
      }
    });
  }

  @override
  void dispose() {
    refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> loadStatistics() async {
    if (!mounted || refreshing) return;

    if (!AuthSession.isLoggedIn || AuthSession.role != 'admin') {
      setState(() {
        statistics = null;
        loading = false;
        error = 'Session expired or access denied.';
      });
      return;
    }

    setState(() {
      refreshing = true;
      error = null;
    });

    try {
      final response = await http
          .get(
            Uri.parse('$baseUrl/api/admin/dashboard'),
            headers: {'Authorization': 'Bearer ${AuthSession.token}'},
          )
          .timeout(ApiConfig.requestTimeout);

      if (!mounted) return;

      if (!AuthSession.isLoggedIn || AuthSession.role != 'admin') {
        setState(() {
          statistics = null;
          error = 'Session expired or access denied.';
        });
        return;
      }

      if (response.statusCode == 200) {
        final data = Map<String, dynamic>.from(jsonDecode(response.body));

        setState(() {
          statistics = data;
          lastUpdated = DateTime.now();
        });
      } else {
        setState(() {
          error = 'Unable to load dashboard statistics.';

          if (response.statusCode == 401 || response.statusCode == 403) {
            statistics = null;
            error = 'Session expired or access denied.';
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          error = 'Connection failed. Displayed data may be outdated.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          loading = false;
          refreshing = false;
        });
      }
    }
  }

  String statValue(String key) {
    return statistics?[key]?.toString() ?? '--';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F7F8),

      appBar: AppBar(
        title: const Text('Hospital Admin Dashboard'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            tooltip: 'Refresh Statistics',
            icon: const Icon(Icons.refresh),
            onPressed: refreshing ? null : () => loadStatistics(),
          ),
          IconButton(
            tooltip: 'Logout',
            icon: const Icon(Icons.logout),
            onPressed: () async {
              final revoked = await AuthSession.logout();

              if (!context.mounted) return;

              final messenger = ScaffoldMessenger.of(context);

              Navigator.of(context).popUntil((route) => route.isFirst);

              messenger.showSnackBar(
                SnackBar(
                  content: Text(
                    revoked
                        ? 'Logged out successfully'
                        : 'Signed out locally. Server logout not confirmed.',
                  ),
                ),
              );
            },
          ),
        ],
      ),

      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Welcome, ${statistics?['admin_name'] ?? 'Hospital Admin'}',
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: Colors.teal,
                  ),
                ),

                const SizedBox(height: 8),

                const Text(
                  'Manage hospital operations and patient queues.',
                  style: TextStyle(fontSize: 16, color: Colors.black54),
                ),

                const SizedBox(height: 20),

                const Text(
                  'Hospital Overview',
                  style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
                ),

                const SizedBox(height: 8),

                const Text('Live statistics • Refreshes every 10 seconds'),

                if (lastUpdated != null)
                  Text(
                    'Last updated: '
                    '${TimeOfDay.fromDateTime(lastUpdated!).format(context)}',
                    style: const TextStyle(color: Colors.grey),
                  ),

                if (refreshing) ...[
                  const SizedBox(height: 10),
                  const LinearProgressIndicator(),
                ],

                if (error != null) ...[
                  const SizedBox(height: 12),
                  Text(error!, style: const TextStyle(color: Colors.red)),
                  TextButton(
                    onPressed: refreshing ? null : () => loadStatistics(),
                    child: const Text('Retry'),
                  ),
                ],

                const SizedBox(height: 20),

                if (loading)
                  const Center(child: CircularProgressIndicator())
                else
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      statCard(
                        'Registered Hospitals',
                        statValue('registered_hospitals'),
                        Icons.local_hospital,
                        Colors.teal,
                      ),
                      statCard(
                        'Approved Hospitals',
                        statValue('approved_hospitals'),
                        Icons.verified,
                        Colors.green,
                      ),
                      statCard(
                        'Pending Hospitals',
                        statValue('pending_hospitals'),
                        Icons.pending_actions,
                        Colors.orange,
                      ),
                      statCard(
                        'Unique Patients Served or Booked',
                        statValue('total_patients'),
                        Icons.people,
                        Colors.blue,
                      ),
                    ],
                  ),

                const SizedBox(height: 28),

                const Text(
                  'Queue Statistics',
                  style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
                ),

                const SizedBox(height: 8),

                const Text('Queue statistics from approved hospitals, or activated DEMO hospitals when no approved hospitals exist. Demo records are simulations only.'),

                const SizedBox(height: 16),

                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    statCard(
                      'Waiting Patients',
                      statValue('waiting_patients'),
                      Icons.access_time,
                      Colors.orange,
                    ),
                    statCard(
                      'Active Consultations',
                      statValue('active_consultations'),
                      Icons.medical_services,
                      Colors.blue,
                    ),
                    statCard(
                      'Emergency Waiting',
                      statValue('emergency_patients'),
                      Icons.emergency,
                      Colors.red,
                    ),
                    statCard(
                      'Active Tokens',
                      statValue('active_tokens'),
                      Icons.confirmation_number,
                      Colors.teal,
                    ),
                    statCard(
                      'Completed Consultations',
                      statValue('completed_consultations'),
                      Icons.check_circle,
                      Colors.green,
                    ),
                    statCard(
                      'Cancelled Tokens',
                      statValue('cancelled_tokens'),
                      Icons.cancel,
                      Colors.red,
                    ),
                    statCard(
                      'Total Tokens',
                      statValue('total_tokens'),
                      Icons.receipt_long,
                      Colors.deepPurple,
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                const Text(
                  'Historical counts include all recorded dates.',
                  style: TextStyle(color: Colors.black54, fontSize: 12),
                ),

                const SizedBox(height: 30),

                const Text(
                  'Hospital Management',
                  style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
                ),

                const SizedBox(height: 16),

                menuCard(
                  Icons.local_hospital,
                  'Hospital Registration',
                  'Register and manage hospital information',
                  const HospitalRegistrationPage(),
                ),

                menuCard(
                  Icons.apartment,
                  'My Hospitals',
                  'View registered hospitals and approval status',
                  const MyHospitalsPage(),
                ),
                menuCard(
                  Icons.science,
                  'Demo Hospital Management',
                  'Manage simulated hospitals, doctors and queues',
                  const AdminDemoPage(),
                ),

                menuCard(
                  Icons.medical_services,
                  'Department Management',
                  'Add, edit and manage hospital departments',
                  const AdminDepartmentsPage(),
                ),
                menuCard(
                  Icons.person_outline,
                  'Doctor Management',
                  'Add, edit and manage doctor availability',
                  const AdminDoctorsPage(),
                ),

                menuCard(
                  Icons.people_alt,
                  'Manage Patient Queue',
                  'View and manage waiting patients',
                  const AdminQueuePage(),
                ),

                menuCard(
                  Icons.confirmation_number,
                  'Manage Digital Tokens',
                  'Manage and update patient tokens',
                  const AdminQueuePage(),
                ),

                menuCard(
                  Icons.emergency,
                  'Emergency Priority',
                  'Manage demo emergency priority cases',
                  const AdminQueuePage(),
                ),

                menuCard(
                  Icons.psychology,
                  'AI Waiting-Time Prediction',
                  'Estimate patient waiting time',
                  const AdminAIPredictionPage(),
                ),

                menuCard(
                  Icons.analytics,
                  'Reports and Analytics',
                  'View hospital performance reports',
                  const AdminAnalyticsPage(),
                ),

                const SizedBox(height: 20),

                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.orange.shade200),
                  ),
                  child: const Text(
                    'College Project Demonstration\n'
                    'CareFlow AI is a prototype. '
                    'Hospital approvals, digital tokens and '
                    'emergency priority operations are for '
                    'demonstration purposes only.',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget statCard(String title, String value, IconData icon, Color color) {
    return SizedBox(
      width: 240,
      height: 195,
      child: Card(
        elevation: 2,
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 32, color: color),

              const SizedBox(height: 12),

              Text(
                value,
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),

              const SizedBox(height: 8),

              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget menuCard(IconData icon, String title, String subtitle, Widget? page) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: Icon(icon, color: Colors.teal, size: 32),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: () async {
          if (page == null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('$title will be available soon')),
            );
            return;
          }

          await Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => page),
          );

          if (mounted) {
            loadStatistics();
          }
        },
      ),
    );
  }
}
