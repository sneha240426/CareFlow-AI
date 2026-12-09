import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'auth_session.dart';
import 'api_config.dart';

class AdminQueuePage extends StatefulWidget {
  const AdminQueuePage({super.key});

  @override
  State<AdminQueuePage> createState() => _AdminQueuePageState();
}

class _AdminQueuePageState extends State<AdminQueuePage> {
  final String baseUrl = ApiConfig.baseUrl;

  List<dynamic> hospitals = [];
  List<dynamic> tokens = [];

  int? selectedHospitalId;

  bool loading = true;
  bool refreshing = false;
  bool updating = false;

  String error = '';

  Timer? refreshTimer;

  Map<String, String> get headers => {
        'Authorization': 'Bearer ${AuthSession.token}',
        'Content-Type': 'application/json',
      };

  @override
  void initState() {
    super.initState();

    loadHospitals();

    refreshTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) {
        if (mounted &&
            AuthSession.isLoggedIn &&
            selectedHospitalId != null &&
            !loading &&
            !refreshing &&
            !updating) {
          loadQueue();
        }
      },
    );
  }

  @override
  void dispose() {
    refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> loadHospitals() async {
    setState(() {
      loading = true;
      error = '';
    });

    try {
      final response = await http.get(
        Uri.parse('$baseUrl/api/admin/hospitals'),
        headers: headers,
      ).timeout(ApiConfig.requestTimeout);

      final data = jsonDecode(response.body);

      if (!mounted) return;

      if (response.statusCode == 200) {
        final demoResponse = await http.get(
          Uri.parse('$baseUrl/api/admin/demo/hospitals'),
          headers: headers,
        ).timeout(ApiConfig.requestTimeout);

        if (demoResponse.statusCode != 200) {
          throw Exception('Unable to load demo hospitals');
        }

        final combined = (data as List)
            .where((h) => h['is_verified'] == true)
            .toList();

        for (final hospital in jsonDecode(demoResponse.body) as List) {
          combined.add({
            'hospital_id': -(hospital['demo_hospital_id'] as int),
            'name': "${hospital['name']} (DEMO)",
            'demo': true,
          });
        }

        if (!mounted) return;

        setState(() {
          hospitals = combined;

          selectedHospitalId = hospitals.isNotEmpty
              ? hospitals.first['hospital_id'] as int
              : null;
        });

        if (selectedHospitalId != null) {
          await loadQueue();
        }
      } else {
        setState(() {
          error = data['error'] ?? 'Unable to load hospitals.';
        });
      }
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

  Future<void> loadQueue() async {
    final hospitalId = selectedHospitalId;

    if (hospitalId == null || refreshing) return;

    setState(() {
      refreshing = true;
      error = '';
    });

    try {
      final response = await http.get(
        Uri.parse(
          hospitalId < 0
              ? '$baseUrl/api/admin/demo/manage-queue/${-hospitalId}'
              : '$baseUrl/api/queue/$hospitalId',
        ),
        headers: headers,
      ).timeout(ApiConfig.requestTimeout);

      final data = jsonDecode(response.body);

      if (!mounted) return;

      setState(() {
        if (response.statusCode == 200) {
          tokens = hospitalId < 0
              ? data['tokens'] as List<dynamic>
              : data as List<dynamic>;
        } else {
          tokens = [];
          error = data['error'] ?? 'Unable to load queue.';
        }
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        tokens = [];
        error = 'Queue connection failed. Please refresh.';
      });
    } finally {
      if (mounted) {
        setState(() => refreshing = false);
      }
    }
  }

  Future<void> updateStatus(
    int tokenId,
    String newStatus,
  ) async {
    if (updating || refreshing || error.isNotEmpty || !AuthSession.isLoggedIn) return;

    setState(() {
      updating = true;
    });

    try {
      final hospitalId = selectedHospitalId;
      if (hospitalId == null) return;

      final demo = hospitalId < 0;

      final actions = {
        'In Progress': 'start',
        'Completed': 'complete',
        'Cancelled': 'cancel',
      };

      final action = actions[newStatus];

      if (demo && action == null) {
        throw Exception('Invalid demo status transition');
      }

      final response = await (
        demo
            ? http.post(
                Uri.parse(
                  '$baseUrl/api/admin/demo/manage-queue/${-hospitalId}',
                ),
                headers: headers,
                body: jsonEncode({
                  'token_id': tokenId,
                  'action': action,
                }),
              )
            : http.patch(
                Uri.parse('$baseUrl/api/queue/$tokenId/status'),
                headers: headers,
                body: jsonEncode({'status': newStatus}),
              )
      ).timeout(ApiConfig.requestTimeout);

      final data = jsonDecode(response.body);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: response.statusCode == 200
              ? Colors.green
              : Colors.red,
          content: Text(
            response.statusCode == 200
                ? 'Token status updated successfully.'
                : data['error'] ?? 'Update failed.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Update result unavailable. Checking queue again.',
          ),
        ),
      );
    } finally {
      if (mounted) {
        await loadQueue();

        if (mounted) {
          setState(() => updating = false);
        }
      }
    }
  }

  Future<void> updatePriority(
    int tokenId,
    String newPriority,
  ) async {
    if (updating || refreshing || error.isNotEmpty || !AuthSession.isLoggedIn) return;

    setState(() {
      updating = true;
    });

    try {
      final hospitalId = selectedHospitalId;
      if (hospitalId == null) return;

      final response = await (
        hospitalId < 0
            ? http.post(
                Uri.parse(
                  '$baseUrl/api/admin/demo/manage-queue/${-hospitalId}',
                ),
                headers: headers,
                body: jsonEncode({
                  'token_id': tokenId,
                  'action': 'priority',
                  'priority': newPriority,
                }),
              )
            : http.patch(
                Uri.parse('$baseUrl/api/queue/$tokenId/priority'),
                headers: headers,
                body: jsonEncode({'priority': newPriority}),
              )
      ).timeout(ApiConfig.requestTimeout);

      final data = jsonDecode(response.body);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: response.statusCode == 200
              ? Colors.green
              : Colors.red,
          content: Text(
            response.statusCode == 200
                ? 'Token priority updated successfully.'
                : data['error'] ?? 'Update failed.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Update result unavailable. Checking queue again.',
          ),
        ),
      );
    } finally {
      if (mounted) {
        await loadQueue();

        if (mounted) {
          setState(() => updating = false);
        }
      }
    }
  }

  Future<void> confirmPriority(int tokenId, String priority) async {
    final hospitalId = selectedHospitalId;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Change priority to $priority?'),
        content: const Text('College demo only. Emergency priority must be assigned by authorized staff, not used as real medical triage.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Confirm')),
        ],
      ),
    );
    if (confirmed == true && mounted && selectedHospitalId == hospitalId) {
      await updatePriority(tokenId, priority);
    }
  }

  bool canStart(int tokenId) {
    if (countStatus('In Progress') > 0) return false;
    final waiting = tokens.where((t) => t['status'] == 'Waiting');
    return waiting.isNotEmpty && waiting.first['token_id'] == tokenId;
  }

  Future<void> confirmCancel(int tokenId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancel Token?'),
        content: const Text(
          'This token will be cancelled permanently.',
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.pop(dialogContext, false),
            child: const Text('Go Back'),
          ),
          ElevatedButton(
            onPressed: () =>
                Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Confirm Cancellation'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await updateStatus(tokenId, 'Cancelled');
    }
  }

  int countStatus(String status) {
    return tokens.where((t) => t['status'] == status).length;
  }

  Color statusColor(String status) {
    switch (status) {
      case 'Waiting':
        return Colors.orange;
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

  Widget statCard(String title, int count, Color color) {
    return SizedBox(
      width: 180,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title),
              const SizedBox(height: 8),
              Text(
                count.toString(),
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget tokenCard(dynamic token) {
    final status = token['status'].toString();
    final tokenId = token['token_id'] as int;
    final busy = updating || refreshing || error.isNotEmpty || !AuthSession.isLoggedIn;
    final emergency = token['priority'] == 'Emergency';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    "Token #${token['token_number']}",
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Chip(
                  label: Text(
                    status,
                    style: TextStyle(
                      color: statusColor(status),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            Text("Patient ID: ${token['patient_id']}"),
            const SizedBox(height: 6),
            Text(
              "Department: ${token['department_name'] ?? 'Not assigned'}",
              style: const TextStyle(
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              "Doctor: ${token['doctor_name'] ?? 'Not assigned'}",
              style: const TextStyle(
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Chip(
              avatar: Icon(emergency ? Icons.warning_amber : Icons.person,
                  color: emergency ? Colors.red : Colors.teal),
              label: Text(emergency ? 'Emergency' : 'Normal',
                style: TextStyle(color: emergency ? Colors.red : Colors.teal,
                    fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 16),

            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                if (status == 'Waiting')
                  OutlinedButton.icon(
                    onPressed: busy ? null : () => confirmPriority(tokenId, emergency ? 'Normal' : 'Emergency'),
                    icon: Icon(emergency ? Icons.restore : Icons.warning_amber),
                    label: Text(emergency ? 'Change to Normal' : 'Mark as Emergency'),
                    style: OutlinedButton.styleFrom(foregroundColor: emergency ? Colors.teal : Colors.red),
                  ),
                if (status == 'Waiting')
                  ElevatedButton.icon(
                    onPressed: busy || !canStart(tokenId)
                        ? null
                        : () => updateStatus(
                              tokenId,
                              'In Progress',
                            ),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Start Consultation'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.teal,
                      foregroundColor: Colors.white,
                    ),
                  ),

                if (status == 'In Progress')
                  ElevatedButton.icon(
                    onPressed: busy
                        ? null
                        : () => updateStatus(
                              tokenId,
                              'Completed',
                            ),
                    icon: const Icon(Icons.check_circle),
                    label: const Text('Complete Consultation'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                    ),
                  ),

                if (status == 'Waiting' ||
                    status == 'In Progress')
                  OutlinedButton.icon(
                    onPressed: busy
                        ? null
                        : () => confirmCancel(tokenId),
                    icon: const Icon(
                      Icons.cancel,
                      color: Colors.red,
                    ),
                    label: const Text(
                      'Cancel Token',
                      style: TextStyle(color: Colors.red),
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
    return Scaffold(
      backgroundColor: const Color(0xFFF2F7F8),
      appBar: AppBar(
        title: const Text('Manage Patient Queue'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: loading || refreshing || updating
                ? null
                : () async {
                    if (selectedHospitalId == null) {
                      await loadHospitals();
                    } else {
                      await loadQueue();
                    }
                  },
          ),
        ],
      ),

      body: loading
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 1000,
                ),
                child: ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    const Text(
                      'Hospital Queue Management',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: Colors.teal,
                      ),
                    ),

                    const SizedBox(height: 8),

                    const Text(
                      'College demonstration only. '
                      'Queue refreshes every 10 seconds.',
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

                    if (hospitals.isEmpty && error.isEmpty)
                      const Card(
                        child: Padding(
                          padding: EdgeInsets.all(20),
                          child: Text(
                            'No approved or activated demo hospitals available.',
                          ),
                        ),
                      ),

                    if (hospitals.isNotEmpty) ...[
                      DropdownButtonFormField<int>(
                        initialValue: selectedHospitalId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Select Hospital',
                          border: OutlineInputBorder(),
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
                        onChanged: updating || refreshing
                            ? null
                            : (value) async {
                                setState(() {
                                  selectedHospitalId = value;
                                  tokens = [];
                                });

                                await loadQueue();
                              },
                      ),

                      const SizedBox(height: 20),

                      if (refreshing || updating)
                        const LinearProgressIndicator(),

                      const SizedBox(height: 12),

                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          statCard(
                            'Emergency Waiting',
                            tokens.where((t) => t['status'] == 'Waiting' && t['priority'] == 'Emergency').length,
                            Colors.red,
                          ),
                          statCard(
                            'Waiting',
                            countStatus('Waiting'),
                            Colors.orange,
                          ),
                          statCard(
                            'In Progress',
                            countStatus('In Progress'),
                            Colors.blue,
                          ),
                          statCard(
                            'Completed',
                            countStatus('Completed'),
                            Colors.green,
                          ),
                          statCard(
                            'Cancelled',
                            countStatus('Cancelled'),
                            Colors.red,
                          ),
                        ],
                      ),

                      const SizedBox(height: 24),

                      Text(
                        'Patient Tokens (${tokens.length})',
                        style: const TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 16),

                      if (tokens.isEmpty &&
                          !refreshing &&
                          error.isEmpty)
                        const Center(
                          child: Text('No tokens available.'),
                        ),

                      ...tokens.map(tokenCard),
                    ],
                  ],
                ),
              ),
            ),
    );
  }
}
