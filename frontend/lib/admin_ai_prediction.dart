import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import 'auth_session.dart';
import 'api_config.dart';

class AdminAIPredictionPage extends StatefulWidget {
  const AdminAIPredictionPage({super.key});

  @override
  State<AdminAIPredictionPage> createState() => _AdminAIPredictionPageState();
}

class _AdminAIPredictionPageState extends State<AdminAIPredictionPage> {
  final String baseUrl = ApiConfig.baseUrl;

  List<dynamic> hospitals = [];
  int? selectedHospitalId;

  Map<String, dynamic>? predictionData;

  bool loading = true;
  bool refreshing = false;

  String? error;
  DateTime? lastUpdated;
  Timer? refreshTimer;

  Map<String, String> get headers => {
    'Authorization': 'Bearer ${AuthSession.token}',
    'Content-Type': 'application/json',
  };

  @override
  void initState() {
    super.initState();

    loadHospitals();

    refreshTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted &&
          AuthSession.isLoggedIn &&
          !loading &&
          !refreshing &&
          selectedHospitalId != null) {
        loadPredictions();
      }
    });
  }

  @override
  void dispose() {
    refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> loadHospitals() async {
    if (!mounted) return;

    setState(() {
      loading = true;
      error = null;
      predictionData = null;
    });

    try {
      final response = await http
          .get(Uri.parse('$baseUrl/api/admin/hospitals'), headers: headers)
          .timeout(ApiConfig.requestTimeout);

      if (!mounted) return;

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);

        final demoResponse = await http.get(
          Uri.parse('$baseUrl/api/admin/demo/hospitals'),
          headers: headers,
        ).timeout(ApiConfig.requestTimeout);

        if (!mounted) return;

        if (demoResponse.statusCode != 200) {
          throw Exception('Unable to load demo hospitals');
        }

        hospitals = data.where((h) => h['is_verified'] == true).toList();

        for (final hospital in jsonDecode(demoResponse.body) as List) {
          hospitals.add({
            'hospital_id': -(hospital['demo_hospital_id'] as int),
            'name': "${hospital['name']} (DEMO)",
            'demo': true,
          });
        }

        selectedHospitalId = hospitals.isNotEmpty
            ? hospitals.first['hospital_id'] as int
            : null;

        if (selectedHospitalId != null) {
          await loadPredictions();
        }
      } else {
        error = 'Unable to load approved hospitals.';
      }
    } catch (_) {
      if (mounted) {
        error = 'Unable to connect to the backend.';
      }
    } finally {
      if (mounted) {
        setState(() {
          loading = false;
        });
      }
    }
  }

  Future<void> loadPredictions() async {
    final hospitalId = selectedHospitalId;

    if (hospitalId == null || refreshing || !mounted) {
      return;
    }

    if (!AuthSession.isLoggedIn) {
      setState(() {
        predictionData = null;
        error = 'Session expired. Please log in again.';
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
            Uri.parse(
              hospitalId < 0
                  ? '$baseUrl/api/admin/demo/predictions/${-hospitalId}'
                  : '$baseUrl/api/admin/predictions/$hospitalId',
            ),
            headers: headers,
          )
          .timeout(ApiConfig.requestTimeout);

      if (!mounted || selectedHospitalId != hospitalId) {
        return;
      }

      if (!AuthSession.isLoggedIn) {
        setState(() {
          predictionData = null;
          error = 'Session expired.';
        });
        return;
      }

      if (response.statusCode == 200) {
        final data = Map<String, dynamic>.from(jsonDecode(response.body));

        setState(() {
          predictionData = data;
          lastUpdated = DateTime.now();
        });
      } else {
        final data = jsonDecode(response.body);

        setState(() {
          error = data['error']?.toString() ?? 'Unable to load predictions.';

          if (response.statusCode == 401 ||
              response.statusCode == 403 ||
              response.statusCode == 404) {
            predictionData = null;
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
          refreshing = false;
        });
      }
    }
  }

  Widget statCard(String label, String value, IconData icon, Color color) {
    return SizedBox(
      width: 235,
      child: Card(
        elevation: 2,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: 30),
              const SizedBox(height: 12),
              Text(
                value,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
              const SizedBox(height: 6),
              Text(label),
            ],
          ),
        ),
      ),
    );
  }

  String formatMetric(dynamic value, int digits) {
    return value is num ? value.toStringAsFixed(digits) : 'Unavailable';
  }

  Widget predictionCard(dynamic token) {
    final bool emergency = token['priority'] == 'Emergency';

    final wait = token['estimated_wait_minutes'];
    final method = token['prediction_method'];
    final duration = token['consultation_duration_minutes'];

    final methodLabel = method == 'random_forest_synthetic'
        ? 'Random Forest (synthetic data)'
        : method == 'rule_based_fallback'
        ? 'Rule-based fallback'
        : method == 'queue_rule'
        ? 'Queue-based calculation'
        : 'Method unavailable';

    final Color color = emergency ? Colors.red : Colors.teal;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              methodLabel,
              style: const TextStyle(
                fontWeight: FontWeight.w500,
                color: Colors.teal,
              ),
            ),
            if (duration != null) Text('Average duration ahead: $duration min'),
            const SizedBox(height: 12),
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: color,
                  foregroundColor: Colors.white,
                  child: Text('${token['token_number']}'),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Token #${token['token_number']}',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Chip(
                  label: Text(
                    '${token['priority']}',
                    style: TextStyle(color: color),
                  ),
                ),
              ],
            ),
            const Divider(),
            Wrap(
              spacing: 30,
              runSpacing: 12,
              children: [
                Text('Status: ${token['status']}'),
                Text(
                  'Patients Ahead: '
                  '${token['patients_ahead']}',
                ),
                Text(
                  wait == null ? 'AI Wait: Unavailable' : 'AI Wait: $wait min',
                  style: const TextStyle(
                    color: Colors.teal,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget featureImportance(String label, dynamic value) {
    final double fraction = value is num
        ? value.toDouble().clamp(0.0, 1.0).toDouble()
        : 0.0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label)),
              Text(
                '${(fraction * 100).toStringAsFixed(2)}%',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: fraction,
            minHeight: 10,
            color: Colors.teal,
            backgroundColor: Colors.grey.shade200,
            borderRadius: BorderRadius.circular(8),
          ),
        ],
      ),
    );
  }

  Widget modelPerformance(Map<String, dynamic> data) {
    final metrics = data['model_metrics'];

    if (metrics is! Map) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text('Model evaluation metrics unavailable.'),
        ),
      );
    }

    final importance = metrics['feature_importance'];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Random Forest Model Performance',
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Text('Data source: ${metrics['data_source']}'),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                statCard(
                  'R² Score',
                  formatMetric(metrics['r2_score'], 4),
                  Icons.insights,
                  Colors.teal,
                ),
                statCard(
                  'MAE (minutes)',
                  formatMetric(metrics['mae_minutes'], 2),
                  Icons.analytics,
                  Colors.blue,
                ),
                statCard(
                  'RMSE (minutes)',
                  formatMetric(metrics['rmse_minutes'], 2),
                  Icons.show_chart,
                  Colors.deepPurple,
                ),
              ],
            ),
            const SizedBox(height: 20),
            const Text(
              'Dataset Information',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Text(
              'Total Records: '
              '${metrics['total_records']}',
            ),
            Text(
              'Training Records: '
              '${metrics['training_records']}',
            ),
            Text(
              'Testing Records: '
              '${metrics['testing_records']}',
            ),
            const SizedBox(height: 24),
            if (importance is Map) ...[
              const Text(
                'Feature Importance',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 18),
              featureImportance('Patients Ahead', importance['patients_ahead']),
              featureImportance(
                'Consultation Duration',
                importance['avg_consultation_minutes'],
              ),
              featureImportance('Hour of Day', importance['hour_of_day']),
              featureImportance(
                'Emergency Patients Ahead',
                importance['emergency_ahead'],
              ),
              featureImportance(
                'Ongoing Consultation',
                importance['ongoing_consultation'],
              ),
            ],
            const Text(
              'Evaluation results are based on synthetic '
              'test data, not real hospital performance.',
              style: TextStyle(color: Colors.deepOrange),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = predictionData;

    final predictions = data?['predictions'] as List? ?? [];

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text('AI Waiting-Time Prediction'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: loading || refreshing
                ? null
                : () {
                    if (selectedHospitalId == null) {
                      loadHospitals();
                    } else {
                      loadPredictions();
                    }
                  },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1100),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'AI Prediction Dashboard',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Monitor queue conditions and '
                        'AI-powered demo waiting-time estimates.',
                      ),
                      const SizedBox(height: 20),
                      if (hospitals.isNotEmpty)
                        DropdownButtonFormField<int>(
                          initialValue: selectedHospitalId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Select Approved Hospital',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.local_hospital),
                          ),
                          items: hospitals.map((h) {
                            return DropdownMenuItem<int>(
                              value: h['hospital_id'] as int,
                              child: Text(
                                '${h['name']}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                          onChanged: refreshing
                              ? null
                              : (value) {
                                  setState(() {
                                    selectedHospitalId = value;
                                    predictionData = null;
                                    lastUpdated = null;
                                  });

                                  loadPredictions();
                                },
                        ),
                      if (hospitals.isEmpty && error == null)
                        const Card(
                          child: Padding(
                            padding: EdgeInsets.all(20),
                            child: Text('No approved or activated demo hospitals available.'),
                          ),
                        ),
                      if (refreshing) ...[
                        const SizedBox(height: 10),
                        const LinearProgressIndicator(),
                      ],
                      if (error != null) ...[
                        const SizedBox(height: 16),
                        Text(error!, style: const TextStyle(color: Colors.red)),
                        TextButton(
                          onPressed: refreshing
                              ? null
                              : () {
                                  if (selectedHospitalId == null) {
                                    loadHospitals();
                                  } else {
                                    loadPredictions();
                                  }
                                },
                          child: const Text('Retry'),
                        ),
                      ],
                      if (data != null) ...[
                        const SizedBox(height: 20),
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            statCard(
                              'Waiting Patients',
                              '${data['waiting_count']}',
                              Icons.groups,
                              Colors.teal,
                            ),
                            statCard(
                              'Emergency Waiting',
                              '${data['emergency_count']}',
                              Icons.emergency,
                              Colors.red,
                            ),
                            statCard(
                              'Active Consultation',
                              '${data['in_progress_count']}',
                              Icons.medical_services,
                              Colors.blue,
                            ),
                            statCard(
                              'Avg. Configured Duration',
                              data['avg_consultation_minutes'] == null
                                  ? '--'
                                  : '${data['avg_consultation_minutes']} min',
                              Icons.timer,
                              Colors.orange,
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        const Text(
                          'Live Queue Predictions',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text('Automatically refreshes every 10 seconds.'),
                        if (lastUpdated != null)
                          Text(
                            'Last updated: '
                            '${TimeOfDay.fromDateTime(lastUpdated!).format(context)}',
                          ),
                        const SizedBox(height: 14),
                        if (predictions.isEmpty)
                          const Card(
                            child: Padding(
                              padding: EdgeInsets.all(20),
                              child: Text('No active queue tokens.'),
                            ),
                          ),
                        ...predictions.map((token) => predictionCard(token)),
                        const SizedBox(height: 20),
                        modelPerformance(data),
                        const SizedBox(height: 20),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.orange.shade200),
                          ),
                          child: const Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.info_outline, color: Colors.orange),
                              SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'College Project Demonstration\n\n'
                                  'The Random Forest model is trained '
                                  'on synthetic data. Consultation '
                                  'duration is an assumed demo value. '
                                  'Actual waiting times may vary. '
                                  'Zero minutes does not guarantee '
                                  'immediate consultation. '
                                  'This system is not intended for '
                                  'real clinical triage.',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
