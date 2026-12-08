import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'auth_session.dart';
import 'api_config.dart';

class MyHospitalsPage extends StatefulWidget {
  const MyHospitalsPage({super.key});

  @override
  State<MyHospitalsPage> createState() =>
      _MyHospitalsPageState();
}

class _MyHospitalsPageState extends State<MyHospitalsPage> {
  List<dynamic> hospitals = [];
  bool loading = true;
  String error = '';

  @override
  void initState() {
    super.initState();
    loadHospitals();
  }

  Future<void> loadHospitals() async {
    setState(() {
      loading = true;
      error = '';
      hospitals = [];
    });

    try {
      final response = await http.get(
        ApiConfig.uri('/api/admin/hospitals'),
        headers: {
          'Authorization': 'Bearer ${AuthSession.token}',
        },
      ).timeout(const Duration(seconds: 30));

      final data = jsonDecode(response.body);

      if (!mounted) return;

      setState(() {
        if (response.statusCode == 200) {
          hospitals = data as List<dynamic>;
        } else {
          error = data['error'] ?? 'Unable to load hospitals';
        }
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        error = 'Unable to connect. Please try again.';
      });
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F7F8),
      appBar: AppBar(
        title: const Text('My Hospitals'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: loading ? null : loadHospitals,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 850),
          child: loading
              ? const CircularProgressIndicator()
              : error.isNotEmpty
                  ? Center(child: Text(error))
                  : ListView(
                      padding: const EdgeInsets.all(24),
                      children: [
                        const Text(
                          'Registered Hospitals',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: Colors.teal,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Total hospitals: ${hospitals.length}',
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'College demo only. Approval does not '
                          'represent an official hospital partnership.',
                        ),
                        const SizedBox(height: 20),

                        if (hospitals.isEmpty)
                          const Card(
                            child: Padding(
                              padding: EdgeInsets.all(24),
                              child: Text(
                                'No hospitals registered yet.',
                              ),
                            ),
                          ),

                        ...hospitals.map((hospital) {
                          final approved =
                              hospital['is_verified'] == true;

                          return Card(
                            margin: const EdgeInsets.only(
                              bottom: 16,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.local_hospital,
                                    color: Colors.teal,
                                    size: 35,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    hospital['name'] ?? 'Hospital',
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    hospital['address'] ?? '',
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Hospital ID: '
                                    '${hospital['hospital_id']}',
                                  ),
                                  const SizedBox(height: 12),
                                  Chip(
                                    avatar: Icon(
                                      approved
                                          ? Icons.check_circle
                                          : Icons.access_time,
                                      color: approved
                                          ? Colors.green
                                          : Colors.orange,
                                    ),
                                    label: Text(
                                      approved
                                          ? 'Approved'
                                          : 'Pending Approval',
                                    ),
                                    backgroundColor: approved
                                        ? Colors.green.shade50
                                        : Colors.orange.shade50,
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
        ),
      ),
    );
  }
}