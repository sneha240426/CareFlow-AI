import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import 'auth_session.dart';
import 'api_config.dart';
import 'patient_profile.dart';

class MyTokensPage extends StatefulWidget {
  const MyTokensPage({super.key});

  @override
  State<MyTokensPage> createState() => _MyTokensPageState();
}

class _MyTokensPageState extends State<MyTokensPage> {
  final String baseUrl = ApiConfig.baseUrl;

  List<dynamic> tokens = [];
  List<dynamic> normalTokens = [];
  List<dynamic> demoTokens = [];

  bool loading = true;
  bool refreshing = false;
  bool profileRequired = false;

  String error = '';

  DateTime? lastUpdated;
  Timer? refreshTimer;

  @override
  void initState() {
    super.initState();

    loadTokens();

    refreshTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted &&
          AuthSession.isLoggedIn &&
          !refreshing &&
          !profileRequired) {
        loadTokens();
      }
    });
  }

  @override
  void dispose() {
    refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> loadTokens() async {
    if (!mounted || refreshing) return;

    if (!AuthSession.isLoggedIn || AuthSession.role != 'patient') {
      setState(() {
        tokens = [];
        normalTokens = [];
        demoTokens = [];
        loading = false;
        error = 'Please login as a patient.';
      });
      return;
    }

    setState(() => refreshing = true);

    final sessionToken = AuthSession.token;
    final problems = <String>[];

    Future<void> fetchTokens(bool demo) async {
      final label = demo ? 'Demo' : 'Connected';
      final path = demo
          ? '/api/demo/queue/my-tokens'
          : '/api/queue/my-tokens';

      try {
        final response = await http.get(
          Uri.parse('$baseUrl$path'),
          headers: {'Authorization': 'Bearer $sessionToken'},
        ).timeout(const Duration(seconds: 20));

        if (!mounted || AuthSession.token != sessionToken) return;

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);

          if (data is! List) {
            throw const FormatException('Invalid token response');
          }

          final items = data.map((item) {
            return <String, dynamic>{
              ...Map<String, dynamic>.from(item as Map),
              'demo': demo,
            };
          }).toList();

          if (demo) {
            demoTokens = items;
          } else {
            normalTokens = items;
            profileRequired = false;
          }
        } else if (response.statusCode == 404 && !demo) {
          profileRequired = true;
          normalTokens = [];
          problems.add('Complete your patient profile first.');
        } else if (response.statusCode == 401 ||
                   response.statusCode == 403) {
          if (demo) {
            demoTokens = [];
          } else {
            normalTokens = [];
          }
          problems.add('$label tokens: access denied.');
        } else {
          problems.add('$label tokens unavailable. Data may be outdated.');
        }
      } catch (_) {
        problems.add('$label tokens unavailable. Data may be outdated.');
      }
    }

    try {
      await Future.wait([
        fetchTokens(false),
        fetchTokens(true),
      ]);

      if (!mounted) return;

      if (AuthSession.token != sessionToken ||
          !AuthSession.isLoggedIn) {
        setState(() {
          tokens = [];
          normalTokens = [];
          demoTokens = [];
          error = 'Session changed. Please login again.';
        });
        return;
      }

      setState(() {
        tokens = [...normalTokens, ...demoTokens];
        error = problems.join(' ');
        if (problems.isEmpty) {
          lastUpdated = DateTime.now();
        }
      });
    } finally {
      if (mounted) {
        setState(() {
          loading = false;
          refreshing = false;
        });
      }
    }
  }

  Color statusColor(String status) {
    switch (status) {
      case 'Waiting':
        return Colors.orange.shade800;

      case 'In Progress':
        return Colors.blue;

      case 'Completed':
        return Colors.green;

      case 'Cancelled':
        return Colors.red;

      default:
        return Colors.grey;
    }
  }

  IconData statusIcon(String status) {
    switch (status) {
      case 'Waiting':
        return Icons.schedule;

      case 'In Progress':
        return Icons.medical_services;

      case 'Completed':
        return Icons.check_circle;

      case 'Cancelled':
        return Icons.cancel;

      default:
        return Icons.info_outline;
    }
  }

  String statusMessage(String status) {
    switch (status) {
      case 'Waiting':
        return 'Your token is in the waiting queue.';

      case 'In Progress':
        return 'Your demo consultation is in progress.';

      case 'Completed':
        return 'Your demo consultation is completed.';

      case 'Cancelled':
        return 'This queue token has been cancelled.';

      default:
        return 'Token status unavailable.';
    }
  }

  Widget informationBox(IconData icon, String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFF2F7F8),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Icon(icon, color: Colors.teal, size: 28),

            const SizedBox(height: 10),

            Text(
              value,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 5),

            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget progressStep(String label, IconData icon, bool reached, Color color) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: reached ? color : Colors.grey, size: 27),

          const SizedBox(height: 8),

          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              fontWeight: reached ? FontWeight.bold : FontWeight.normal,
              color: reached ? color : Colors.grey,
            ),
          ),
        ],
      ),
    );
  }

  Widget consultationProgress(String status) {
    if (status == 'Cancelled') {
      return const Center(
        child: Text(
          'Token Cancelled',
          style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
        ),
      );
    }

    final inProgress = status == 'In Progress' || status == 'Completed';

    final completed = status == 'Completed';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        progressStep('Booked', Icons.check_circle, true, Colors.green),

        progressStep(
          'Waiting',
          Icons.schedule,
          true,
          inProgress ? Colors.green : Colors.orange,
        ),

        progressStep(
          'Consultation',
          Icons.medical_services,
          inProgress,
          completed ? Colors.green : Colors.blue,
        ),

        progressStep('Completed', Icons.check_circle, completed, Colors.green),
      ],
    );
  }

  Widget tokenCard(Map<String, dynamic> token) {
    final isDemo = token['demo'] == true;
    final status = token['status']?.toString() ?? 'Unknown';

    final number = token['token_number']?.toString() ?? '--';

    final hospitalName = token['hospital_name']?.toString() ?? 'Hospital';

    final active = status == 'Waiting' || status == 'In Progress';

    final patientsAhead = token['patients_ahead'];

    final estimatedWait = token['estimated_wait_minutes'];
    final predictionMethod = token['prediction_method'];
    final duration = token['consultation_duration_minutes'];

    final predictionLabel = predictionMethod == 'random_forest_synthetic'
        ? 'AI Estimated Wait'
        : predictionMethod == 'rule_based_fallback'
        ? 'Rule-Based Wait'
        : 'Estimated Wait';

    final predictionDescription = predictionMethod == 'random_forest_synthetic'
        ? 'Random Forest model trained on synthetic data.'
        : predictionMethod == 'rule_based_fallback'
        ? 'Rule-based estimate used when ML is unavailable or inputs are outside its trained range.'
        : predictionMethod == 'queue_rule'
        ? 'Estimate based on current queue position.'
        : 'Prediction method unavailable.';

    final priority = token['priority']?.toString();
    final isEmergency = priority == 'Emergency';
    final priorityColor = isEmergency ? Colors.red.shade800 : Colors.teal;
    final color = statusColor(status);

    return Card(
      color: Colors.white,
      elevation: 3,
      margin: const EdgeInsets.only(bottom: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.local_hospital, color: Colors.teal, size: 30),

                const SizedBox(width: 12),

                Expanded(
                  child: Text(
                    hospitalName,
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),

            if (isDemo)
              Container(
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.orange),
                ),
                child: Text(
                  'DEMO BOOKING — NOT A REAL APPOINTMENT',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.orange.shade900,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),

            const SizedBox(height: 16),

            Text(
              "Department: ${token['department_name'] ?? 'Not assigned'}",
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
            ),

            const SizedBox(height: 8),

            Text(
              "Doctor: ${token['doctor_name'] ?? 'Not assigned'}",
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
            ),

            const SizedBox(height: 20),

            const Center(
              child: Text(
                'Your Token Number',
                style: TextStyle(color: Colors.grey),
              ),
            ),

            Center(
              child: Text(
                '#$number',
                style: const TextStyle(
                  fontSize: 54,
                  fontWeight: FontWeight.bold,
                  color: Colors.teal,
                ),
              ),
            ),

            Center(
              child: Chip(
                avatar: Icon(statusIcon(status), color: color, size: 20),
                label: Text(
                  status,
                  style: TextStyle(color: color, fontWeight: FontWeight.bold),
                ),
                backgroundColor: color.withAlpha(20),
              ),
            ),

            Center(
              child: Chip(
                avatar: Icon(
                  isEmergency ? Icons.warning_amber : Icons.info_outline,
                  color: priorityColor,
                  size: 20,
                ),
                label: Text(
                  isEmergency
                      ? 'Emergency Priority'
                      : priority == 'Normal'
                      ? 'Normal Priority'
                      : 'Priority unavailable',
                  style: TextStyle(
                    color: priorityColor,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                backgroundColor: priorityColor.withAlpha(20),
              ),
            ),
            const SizedBox(height: 12),

            Text(
              status == 'Waiting' && patientsAhead == 0 && error.isEmpty
                  ? 'Your token is next in the demo queue.'
                  : statusMessage(status),
              textAlign: TextAlign.center,
            ),

            if (active) ...[
              const SizedBox(height: 24),

              Row(
                children: [
                  informationBox(
                    Icons.groups,
                    'Patients Ahead',
                    patientsAhead?.toString() ?? '--',
                  ),

                  const SizedBox(width: 12),

                  informationBox(
                    Icons.timer,
                    predictionLabel,
                    estimatedWait == null ? '--' : '$estimatedWait min',
                  ),
                ],
              ),

              if (estimatedWait == null)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'Waiting-time estimate '
                    'is not available yet.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                )
              else
                Container(
                  margin: const EdgeInsets.only(top: 16),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.teal.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.teal.shade100),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.info_outline,
                        color: Colors.teal,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              predictionLabel,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Colors.teal,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              '$predictionDescription '
                              '${duration == null ? "" : "Average configured duration ahead: $duration min. "}'
                              'Zero minutes does not guarantee '
                              'immediate consultation. '
                              'Actual waiting time may vary.',
                              style: TextStyle(
                                color: Colors.grey.shade700,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],

            const Divider(height: 36),

            const Text(
              'Consultation Status',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 20),

            consultationProgress(status),
          ],
        ),
      ),
    );
  }

  Widget summaryCard(String label, int count, Color color) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
          child: Column(
            children: [
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),

              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget emptyTokens() {
    return const Padding(
      padding: EdgeInsets.all(30),
      child: Column(
        children: [
          Icon(
            Icons.confirmation_number_outlined,
            size: 75,
            color: Colors.grey,
          ),

          SizedBox(height: 20),

          Text(
            'No Queue Tokens Yet',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),

          SizedBox(height: 12),

          Text(
            'Find a connected or demo hospital '
            'and book your first queue token.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeTokens = tokens
        .where(
          (token) =>
              token['status'] == 'Waiting' || token['status'] == 'In Progress',
        )
        .toList();

    final previousTokens = tokens
        .where(
          (token) =>
              token['status'] != 'Waiting' && token['status'] != 'In Progress',
        )
        .toList();

    final completedCount = tokens
        .where((token) => token['status'] == 'Completed')
        .length;

    final cancelledCount = tokens
        .where((token) => token['status'] == 'Cancelled')
        .length;

    return Scaffold(
      backgroundColor: const Color(0xFFF2F7F8),

      appBar: AppBar(
        title: const Text('My Queue Tokens'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Refresh Queue',
            onPressed: refreshing ? null : loadTokens,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),

      body: loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 800),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Live Queue Tracking',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: Colors.teal,
                        ),
                      ),

                      const SizedBox(height: 12),

                      Card(
                        color: error.isEmpty
                            ? Colors.green.shade50
                            : Colors.orange.shade50,
                        child: ListTile(
                          leading: Icon(
                            error.isEmpty ? Icons.sensors : Icons.warning_amber,
                            color: error.isEmpty ? Colors.green : Colors.orange,
                          ),
                          title: Text(
                            error.isEmpty
                                ? 'Automatic Queue Updates'
                                : 'Queue Update Unavailable',
                          ),
                          subtitle: Text(
                            profileRequired
                                ? 'Patient profile required'
                                : refreshing
                                ? 'Refreshing...'
                                : 'Refreshes every 5 seconds',
                          ),
                        ),
                      ),

                      if (lastUpdated != null)
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            'Last updated: '
                            '${TimeOfDay.fromDateTime(lastUpdated!).format(context)}',
                            style: const TextStyle(color: Colors.grey),
                          ),
                        ),

                      if (error.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(
                            error,
                            style: const TextStyle(color: Colors.red),
                          ),
                        ),

                      if (profileRequired)
                        ElevatedButton.icon(
                          onPressed: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) =>
                                    const PatientProfilePage(),
                              ),
                            );

                            if (mounted) {
                              await loadTokens();
                            }
                          },
                          icon: const Icon(Icons.person),
                          label: const Text('Complete Patient Profile'),
                        ),

                      const SizedBox(height: 16),

                      if (!profileRequired || tokens.isNotEmpty) ...[
                        Row(
                          children: [
                            summaryCard(
                              'Active',
                              activeTokens.length,
                              Colors.orange,
                            ),

                            summaryCard(
                              'Completed',
                              completedCount,
                              Colors.green,
                            ),

                            summaryCard(
                              'Cancelled',
                              cancelledCount,
                              Colors.red,
                            ),
                          ],
                        ),

                        const SizedBox(height: 24),

                        if (tokens.isEmpty && error.isEmpty) emptyTokens(),

                        if (activeTokens.isNotEmpty) ...[
                          const Text(
                            'Active Queue Tokens',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),

                          const SizedBox(height: 16),

                          ...activeTokens.map(
                            (token) =>
                                tokenCard(Map<String, dynamic>.from(token)),
                          ),
                        ],

                        if (previousTokens.isNotEmpty) ...[
                          const SizedBox(height: 20),

                          const Text(
                            'Previous Tokens',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),

                          const SizedBox(height: 16),

                          ...previousTokens.map(
                            (token) =>
                                tokenCard(Map<String, dynamic>.from(token)),
                          ),
                        ],
                      ],

                      const SizedBox(height: 20),

                      const Text(
                        'College project demonstration only. '
                        'Queue information does not represent '
                        'a real hospital appointment.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
