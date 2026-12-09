import 'dart:convert';
import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import 'auth_session.dart';
import 'api_config.dart';

class AdminDemoPage extends StatefulWidget {
  const AdminDemoPage({super.key});

  @override
  State<AdminDemoPage> createState() => _AdminDemoPageState();
}

class _AdminDemoPageState extends State<AdminDemoPage> {
  List<dynamic> registered = [];
  List<dynamic> hospitals = [];
  List<dynamic> departments = [];
  List<dynamic> tokens = [];
  Map<String, dynamic> statistics = {};

  int? registeredId;
  int? demoId;
  bool busy = false;
  String? error;
  Timer? timer;

  Future<dynamic> api(String path, {Map<String, dynamic>? body}) async {
    if (!AuthSession.isAdmin) {
      throw Exception('Admin session expired');
    }

    final uri = Uri.parse('${ApiConfig.baseUrl}$path');

    final response =
        await (body == null
                ? http.get(uri, headers: AuthSession.headers)
                : http.post(
                    uri,
                    headers: AuthSession.headers,
                    body: jsonEncode(body),
                  ))
            .timeout(ApiConfig.requestTimeout);

    final data = jsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        data is Map ? data['error'] ?? 'Request failed' : 'Request failed',
      );
    }

    return data;
  }

  @override
  void initState() {
    super.initState();
    loadHospitals();

    timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted && !busy && demoId != null) {
        refresh();
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> runTask(Future<void> Function() task) async {
    if (busy || !mounted) return;

    setState(() {
      busy = true;
      error = null;
    });

    try {
      await task();
    } catch (e) {
      if (mounted) {
        setState(() => error = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Future<void> loadHospitals() async {
    await runTask(() async {
      final real = await api('/api/admin/hospitals');
      final demo = await api('/api/admin/demo/hospitals');

      if (!mounted) return;

      setState(() {
        registered = List<dynamic>.from(real);
        hospitals = List<dynamic>.from(demo);
      });
    });
  }

  Future<void> loadDetails() async {
    final id = demoId;
    if (id == null) return;

    final catalog = await api('/api/admin/demo/catalog/$id');

    final queue = await api('/api/admin/demo/manage-queue/$id');

    if (!mounted || demoId != id) return;

    setState(() {
      departments = List<dynamic>.from(catalog);
      tokens = List<dynamic>.from(queue['tokens']);
      statistics = Map<String, dynamic>.from(queue['statistics']);
    });
  }

  Future<void> refresh() async {
    await runTask(loadDetails);
  }

  Future<void> activateDemoHospital() async {
    final id = registeredId;
    if (id == null) return;

    await runTask(() async {
      final result = await api(
        '/api/admin/demo/activate',
        body: {'hospital_id': id, 'confirmed': true},
      );

      final list = await api('/api/admin/demo/hospitals');

      if (!mounted) return;

      setState(() {
        hospitals = List<dynamic>.from(list);
        demoId = result['demo_hospital_id'] as int;
      });

      await loadDetails();
    });
  }

  Future<void> catalogAction(Map<String, dynamic> body) async {
    await runTask(() async {
      await api('/api/admin/demo/catalog/$demoId', body: body);
      await loadDetails();
    });
  }

  Future<void> queueAction(
    int tokenId,
    String action, {
    String? priority,
  }) async {
    await runTask(() async {
      await api(
        '/api/admin/demo/manage-queue/$demoId',
        body: {'token_id': tokenId, 'action': action, 'priority': ?priority},
      );
      await loadDetails();
    });
  }

  Future<String?> ask(String title, String label) async {
    String value = '';

    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          autofocus: true,
          decoration: InputDecoration(labelText: label),
          onChanged: (text) => value = text,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, value.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> downloadCsv() async {
    final id = demoId;
    if (id == null) return;

    await runTask(() async {
      if (!AuthSession.isAdmin) {
        throw Exception('Admin session expired');
      }

      final response = await http
          .get(
            Uri.parse('${ApiConfig.baseUrl}/api/admin/demo/export/$id'),
            headers: AuthSession.headers,
          )
          .timeout(ApiConfig.requestTimeout);

      if (response.statusCode != 200) {
        throw Exception('Unable to download demo report');
      }

      if (!mounted || !AuthSession.isAdmin) return;

      final blob = web.Blob(
        [response.bodyBytes.toJS].toJS,
        web.BlobPropertyBag(type: 'text/csv;charset=utf-8'),
      );

      final url = web.URL.createObjectURL(blob);

      final anchor = web.HTMLAnchorElement()
        ..href = url
        ..download = 'CareFlow_Demo_Report.csv';

      web.document.body?.appendChild(anchor);
      anchor.click();
      anchor.remove();

      await Future<void>.delayed(const Duration(seconds: 1));

      web.URL.revokeObjectURL(url);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Demo CSV report prepared')),
        );
      }
    });
  }

  Future<void> addDepartment() async {
    final name = await ask('Add Demo Department', 'Department name');

    if (name == null || name.isEmpty || !mounted) return;

    await catalogAction({'action': 'add_department', 'name': name});
  }

  Future<void> addDoctor(dynamic department) async {
    final name = await ask('Add Demo Doctor', 'Synthetic doctor name');

    if (name == null || name.isEmpty || !mounted) return;

    await catalogAction({
      'action': 'add_doctor',
      'department_id': department['department_id'],
      'name': name,
      'specialization': department['name'],
      'avg_consultation_minutes': 10,
    });
  }

  Future<void> editDuration(dynamic doctor) async {
    final value = await ask('Consultation Duration', 'Minutes (1-120)');

    if (value == null || !mounted) return;

    final minutes = int.tryParse(value);

    if (minutes == null || minutes < 1 || minutes > 120) {
      setState(() => error = 'Enter 1 to 120 minutes.');
      return;
    }

    await catalogAction({
      'action': 'update_doctor',
      'doctor_id': doctor['doctor_id'],
      'avg_consultation_minutes': minutes,
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Demo Hospital Management'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            onPressed: busy
                ? null
                : () => demoId == null ? loadHospitals() : refresh(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            color: Colors.orange.shade50,
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'COLLEGE DEMONSTRATION ONLY\n'
                'All departments, doctors and bookings '
                'are simulated. No actual hospital approval '
                'or medical appointment.',
              ),
            ),
          ),
          if (busy) const LinearProgressIndicator(),
          if (error != null)
            Text(error!, style: const TextStyle(color: Colors.red)),
          const SizedBox(height: 16),
          DropdownButtonFormField<int>(
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Registered Hospital'),
            items: registered.map((h) {
              return DropdownMenuItem<int>(
                value: (h['hospital_id'] ?? h['id']) as int,
                child: Text(
                  h['name'].toString(),
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }).toList(),
            onChanged: busy
                ? null
                : (value) => setState(() => registeredId = value),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: busy || registeredId == null
                ? null
                : activateDemoHospital,
            child: const Text('Activate Simulation'),
          ),
          const SizedBox(height: 20),
          DropdownButtonFormField<int>(
            key: ValueKey(demoId),
            initialValue: demoId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Select Demo Hospital',
            ),
            items: hospitals.map((h) {
              return DropdownMenuItem<int>(
                value: h['demo_hospital_id'] as int,
                child: Text(
                  h['name'].toString(),
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }).toList(),
            onChanged: busy
                ? null
                : (value) {
                    setState(() {
                      demoId = value;
                      departments = [];
                      tokens = [];
                      statistics = {};
                    });
                    refresh();
                  },
          ),
          if (demoId != null) ...[
            const SizedBox(height: 24),
            const Text(
              'Demo Statistics',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: statistics.entries.map((entry) {
                return Chip(
                  label: Text(
                    '${entry.key.replaceAll("_", " ")}: '
                    '${entry.value}',
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: busy ? null : downloadCsv,
              icon: const Icon(Icons.download),
              label: const Text('Download CSV Report'),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: busy ? null : addDepartment,
              icon: const Icon(Icons.add),
              label: const Text('Add Department'),
            ),
            const Text(
              'Departments and Doctors',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            ...departments.map((department) {
              return Card(
                child: ExpansionTile(
                  title: Text(department['name'].toString()),
                  children: [
                    ...List<dynamic>.from(department['doctors']).map((doctor) {
                      return ListTile(
                        title: Text(doctor['name'].toString()),
                        subtitle: Text(
                          '${doctor["specialization"]}\n'
                          '${doctor["avg_consultation_minutes"]} min',
                        ),
                        leading: IconButton(
                          icon: const Icon(Icons.edit),
                          onPressed: busy ? null : () => editDuration(doctor),
                        ),
                        trailing: Switch(
                          value: doctor['is_available'] == true,
                          onChanged: busy
                              ? null
                              : (value) {
                                  catalogAction({
                                    'action': 'update_doctor',
                                    'doctor_id': doctor['doctor_id'],
                                    'is_available': value,
                                  });
                                },
                        ),
                      );
                    }),
                    TextButton.icon(
                      onPressed: busy ? null : () => addDoctor(department),
                      icon: const Icon(Icons.person_add),
                      label: const Text('Add Demo Doctor'),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 24),
            const Text(
              'Live Queue and AI Predictions',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const Text('Automatically refreshes every 10 seconds.'),
            if (tokens.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'No demo tokens yet. Book a simulated '
                  'token from the Patient Portal.',
                ),
              ),
            ...tokens.map((token) {
              final id = token['token_id'] as int;
              final status = token['status'];
              final priority = token['priority'];

              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Demo Token #${token["token_number"]}',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Chip(
                        avatar: Icon(
                          status == 'In Progress'
                              ? Icons.timelapse
                              : status == 'Completed'
                              ? Icons.check_circle
                              : status == 'Cancelled'
                              ? Icons.cancel
                              : Icons.schedule,
                          color: Colors.white,
                        ),
                        label: Text(
                          'Status: $status',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        backgroundColor: status == 'In Progress'
                            ? Colors.blue.shade800
                            : status == 'Completed'
                            ? Colors.green.shade800
                            : status == 'Cancelled'
                            ? Colors.red.shade800
                            : Colors.orange.shade900,
                      ),
                      Text('Priority: $priority'),
                      Text('Department: ${token["department_name"]}'),
                      Text('Doctor: ${token["doctor_name"]}'),
                      Text(
                        'Patients ahead: '
                        '${token["patients_ahead"] ?? "--"}',
                      ),
                      Text(
                        'Estimated wait: '
                        '${token["estimated_wait_minutes"] ?? "--"} min',
                      ),
                      Text('Method: ${token["prediction_method"] ?? "--"}'),
                      Wrap(
                        spacing: 8,
                        children: [
                          if (status == 'Waiting') ...[
                            ElevatedButton(
                              onPressed: busy
                                  ? null
                                  : () => queueAction(id, 'start'),
                              child: const Text('Start'),
                            ),
                            OutlinedButton(
                              onPressed: busy
                                  ? null
                                  : () => queueAction(
                                      id,
                                      'priority',
                                      priority: priority == 'Emergency'
                                          ? 'Normal'
                                          : 'Emergency',
                                    ),
                              child: Text(
                                priority == 'Emergency'
                                    ? 'Set Normal'
                                    : 'Set Emergency',
                              ),
                            ),
                          ],
                          if (status == 'In Progress')
                            ElevatedButton(
                              onPressed: busy
                                  ? null
                                  : () => queueAction(id, 'complete'),
                              child: const Text('Complete'),
                            ),
                          if (status == 'Waiting' || status == 'In Progress')
                            TextButton(
                              onPressed: busy
                                  ? null
                                  : () => queueAction(id, 'cancel'),
                              child: const Text('Cancel Token'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}
