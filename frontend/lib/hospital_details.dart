import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:http/http.dart' as http;

import 'auth_session.dart';
import 'patient_profile.dart';
import 'patient_consultation.dart';
import 'api_config.dart';

class HospitalDetailsPage extends StatefulWidget {
  final Map<String, dynamic> hospital;
  final double? userLatitude;
  final double? userLongitude;

  const HospitalDetailsPage({
    super.key,
    required this.hospital,
    required this.userLatitude,
    required this.userLongitude,
  });

  @override
  State<HospitalDetailsPage> createState() => _HospitalDetailsPageState();
}

class _HospitalDetailsPageState extends State<HospitalDetailsPage> {
  final String baseUrl = ApiConfig.baseUrl;

  bool checkingConnection = true;
  bool booking = false;

  int? connectedHospitalId;
  Map<String, dynamic>? selectedDepartment;
  Map<String, dynamic>? selectedDoctor;
  bool demoEnabled = false;
  bool demoLoading = false;
  int? demoHospitalId;
  List<dynamic> demoDepartments = [];
  List<dynamic> demoDoctors = [];

  String connectionError = '';

  Map<String, dynamic> get hospital => widget.hospital;

  Map<String, String> get headers => {
    'Authorization': 'Bearer ${AuthSession.token}',
    'Content-Type': 'application/json',
  };

  @override
  void initState() {
    super.initState();
    checkHospitalConnection();
  }

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> checkHospitalConnection() async {
    setState(() {
      checkingConnection = true;
      connectionError = '';
      connectedHospitalId = null;
      selectedDepartment = null;
      selectedDoctor = null;
      demoEnabled = false;
      demoHospitalId = null;
      demoDepartments = [];
      demoDoctors = [];
    });

    try {
      final response = await http
          .get(Uri.parse('$baseUrl/api/hospitals'))
          .timeout(const Duration(seconds: 30));

      if (!mounted) return;

      if (response.statusCode != 200) {
        setState(() {
          connectionError = 'Unable to check hospital connection.';
        });
        return;
      }

      final List<dynamic> connectedHospitals = jsonDecode(response.body);

      final placeId = hospital['place_id'];

      int? matchedId;

      for (final item in connectedHospitals) {
        if (placeId is String &&
            placeId.isNotEmpty &&
            item['place_id'] == placeId &&
            item['is_verified'] == true &&
            item['id'] is int) {
          matchedId = item['id'];
          break;
        }
      }

      setState(() {
        connectedHospitalId = matchedId;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        connectionError = 'Unable to connect to CareFlow AI server.';
      });
    } finally {
      if (mounted) {
        setState(() {
          checkingConnection = false;
        });
      }
    }
  }

  Future<void> enableDemoBooking() async {
    if (!AuthSession.isLoggedIn || AuthSession.role != 'patient') {
      showMessage('Please login as a patient.');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Enter Demo Booking Mode?'),
        content: const Text(
          'College Demonstration — This is a simulated booking. '
          'No actual hospital appointment has been scheduled.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Enter Demo Mode'),
          ),
        ],
      ),
    );

    if (!mounted || confirmed != true) return;

    setState(() {
      demoLoading = true;
    });

    try {
      final placeId = hospital['place_id'];
      final latitude = hospital['latitude'];
      final longitude = hospital['longitude'];
      if (placeId is! String ||
          placeId.isEmpty ||
          latitude is! num ||
          longitude is! num) {
        showMessage('This hospital does not provide a stable demo identifier.');
        return;
      }

      final response = await http
          .post(
            Uri.parse('$baseUrl/api/demo/hospital/enable'),
            headers: headers,
            body: jsonEncode({
              'confirmed': true,
              'place_id': placeId,
              'name': hospital['name'],
              'address': hospital['address'],
              'latitude': latitude,
              'longitude': longitude,
            }),
          )
          .timeout(const Duration(seconds: 30));

      if (!mounted) return;
      final data = jsonDecode(response.body);
      if (response.statusCode != 200) {
        showMessage(data['error'] ?? 'Unable to enter demo mode.');
        return;
      }

      final demoHospitalIdValue = data['demo_hospital_id'];
      if (demoHospitalIdValue is! int) return;

      setState(() {
        demoEnabled = true;
        demoHospitalId = demoHospitalIdValue;
        selectedDepartment = null;
        selectedDoctor = null;
      });

      await loadDemoDepartments(demoHospitalIdValue);
    } catch (_) {
      if (mounted) {
        showMessage('Unable to enter demo booking mode.');
      }
    } finally {
      if (mounted) {
        setState(() {
          demoLoading = false;
        });
      }
    }
  }

  Map<int, Map<String, dynamic>> demoOptions(
    List<dynamic> records,
    String idField,
  ) {
    final result = <int, Map<String, dynamic>>{};

    for (final record in records) {
      if (record is Map<String, dynamic>) {
        final id = record[idField];

        if (id is int && id > 0) {
          result.putIfAbsent(id, () => record);
        }
      }
    }

    return result;
  }

  int? validDemoId(
    List<dynamic> records,
    String idField,
    Map<String, dynamic>? selected,
  ) {
    final id = selected?[idField];

    if (id is int && demoOptions(records, idField).containsKey(id)) {
      return id;
    }

    return null;
  }

  Future<void> loadDemoDepartments(int demoHospitalId) async {
    setState(() {
      demoLoading = true;
    });
    try {
      final response = await http
          .get(
            Uri.parse('$baseUrl/api/demo/departments/$demoHospitalId'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 30));
      if (!mounted) return;
      final data = jsonDecode(response.body);
      if (response.statusCode == 200) {
        setState(() {
          demoDepartments = data is List ? data : [];
        });
      } else {
        showMessage(data['error'] ?? 'Unable to load demo departments.');
      }
    } catch (_) {
      if (mounted) {
        showMessage('Unable to load demo departments.');
      }
    } finally {
      if (mounted) {
        setState(() {
          demoLoading = false;
        });
      }
    }
  }

  Future<void> loadDemoDoctors(int departmentId) async {
    setState(() {
      demoLoading = true;
      demoDoctors = [];
      selectedDoctor = null;
    });
    try {
      final response = await http
          .get(
            Uri.parse('$baseUrl/api/demo/doctors/$departmentId'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 30));
      if (!mounted) return;
      final data = jsonDecode(response.body);
      if (response.statusCode == 200) {
        setState(() {
          demoDoctors = data is List ? data : [];
        });
      } else {
        showMessage(data['error'] ?? 'Unable to load demo doctors.');
      }
    } catch (_) {
      if (mounted) {
        showMessage('Unable to load demo doctors.');
      }
    } finally {
      if (mounted) {
        setState(() {
          demoLoading = false;
        });
      }
    }
  }

  Future<void> bookDemoToken() async {
    if (demoHospitalId == null ||
        selectedDepartment == null ||
        selectedDoctor == null ||
        booking) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Confirm Simulated Booking'),
        content: const Text(
          'College Demonstration — This is a simulated booking. '
          'No actual hospital appointment has been scheduled.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Confirm Demo Booking'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    setState(() {
      booking = true;
    });
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/api/demo/queue'),
            headers: headers,
            body: jsonEncode({
              'confirmed': true,
              'demo_hospital_id': demoHospitalId,
              'department_id': selectedDepartment!['department_id'],
              'doctor_id': selectedDoctor!['doctor_id'],
              'emergency': selectedDepartment!['name'] == 'Emergency',
            }),
          )
          .timeout(const Duration(seconds: 30));
      if (!mounted) return;
      final data = jsonDecode(response.body);
      if (response.statusCode == 201) {
        await showTokenDialog(
          data['token_number'].toString(),
          data['status'].toString(),
        );
      } else {
        showMessage(data['error'] ?? 'Unable to create demo token.');
      }
    } catch (_) {
      if (mounted) {
        showMessage('Unable to create demo token.');
      }
    } finally {
      if (mounted) {
        setState(() {
          booking = false;
        });
      }
    }
  }

  Future<void> openDirections() async {
    final lat = hospital['latitude'];
    final lon = hospital['longitude'];

    if (lat == null || lon == null) {
      showMessage('Hospital location unavailable');
      return;
    }

    final url = Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      if (widget.userLatitude != null && widget.userLongitude != null)
        'origin': '${widget.userLatitude},${widget.userLongitude}',
      'destination': '$lat,$lon',
      'travelmode': 'driving',
    });

    try {
      if (!await launchUrl(url)) {
        showMessage('Unable to open Google Maps');
      }
    } catch (e) {
      showMessage('Unable to open directions');
    }
  }

  Future<void> bookToken() async {
    if (booking || checkingConnection || connectedHospitalId == null) {
      return;
    }

    if (!AuthSession.isLoggedIn || AuthSession.role != 'patient') {
      showMessage('Please login as a patient.');
      return;
    }

    final hospitalId = connectedHospitalId!;
    final departmentId = selectedDepartment?['department_id'];
    final doctorId = selectedDoctor?['doctor_id'];

    if (departmentId is! int || doctorId is! int) {
      showMessage('Please select a department and doctor.');
      return;
    }

    final departmentName = selectedDepartment?['name']?.toString() ?? '';

    final doctorName = selectedDoctor?['name']?.toString() ?? '';

    setState(() {
      booking = true;
    });

    bool bookingSubmitted = false;

    try {
      final profileResponse = await http
          .get(Uri.parse('$baseUrl/api/patients/me'), headers: headers)
          .timeout(const Duration(seconds: 30));

      if (!mounted) return;

      if (profileResponse.statusCode == 404) {
        showMessage('Complete your patient profile before booking.');

        await Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const PatientProfilePage()),
        );

        return;
      }

      if (profileResponse.statusCode != 200) {
        final data = jsonDecode(profileResponse.body);

        showMessage(data['error'] ?? 'Unable to verify patient profile.');

        return;
      }

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text('Confirm Queue Booking'),
            content: Text(
              'Hospital: ${hospital['name']}\n\n'
              'Department: $departmentName\n\n'
              'Doctor: $doctorName\n\n'
              'Do you want to generate a demo queue token?\n\n'
              'This is a college project demonstration, '
              'not a real hospital appointment.',
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogContext, false);
                },
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(dialogContext, true);
                },
                child: const Text('Confirm Booking'),
              ),
            ],
          );
        },
      );

      if (!mounted || confirmed != true) return;

      if (!AuthSession.isLoggedIn || AuthSession.role != 'patient') {
        showMessage('Your session has expired.');
        return;
      }

      bookingSubmitted = true;

      final response = await http
          .post(
            Uri.parse('$baseUrl/api/queue'),
            headers: headers,
            body: jsonEncode({
              'hospital_id': hospitalId,
              'department_id': departmentId,
              'doctor_id': doctorId,
            }),
          )
          .timeout(const Duration(seconds: 30));

      if (!mounted) return;

      final data = jsonDecode(response.body);

      if (response.statusCode == 201) {
        await showTokenDialog(
          data['token_number'].toString(),
          data['status'].toString(),
        );
      } else if (response.statusCode == 409) {
        showMessage(
          data['token_number'] != null
              ? 'You already have an active token: '
                    '#${data['token_number']}'
              : data['error'] ?? 'Booking conflict. Retry.',
        );
      } else {
        showMessage(data['error'] ?? 'Unable to book queue token.');
      }
    } catch (e) {
      showMessage(
        bookingSubmitted
            ? 'Booking result unavailable. '
                  'The server may have saved your token.'
            : 'Unable to verify booking requirements.',
      );
    } finally {
      if (mounted) {
        setState(() {
          booking = false;
        });
      }
    }
  }

  Future<void> showTokenDialog(String tokenNumber, String status) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text(
            'Token Booked Successfully',
            textAlign: TextAlign.center,
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.check_circle, color: Colors.green, size: 75),

              const SizedBox(height: 20),

              Text(
                hospital['name'] ?? 'Hospital',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 15),

              const Text('Your Token Number'),

              Text(
                '#$tokenNumber',
                style: const TextStyle(
                  fontSize: 50,
                  fontWeight: FontWeight.bold,
                  color: Colors.teal,
                ),
              ),

              const SizedBox(height: 10),

              Chip(
                label: Text(status),
                backgroundColor: Colors.orange.shade100,
              ),

              const SizedBox(height: 15),

              const Text(
                'Demo token only. This does not confirm '
                'a real hospital appointment.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              child: const Text('Done'),
            ),
          ],
        );
      },
    );
  }

  Widget connectionStatus() {
    if (checkingConnection) {
      return const Card(
        child: ListTile(
          leading: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          title: Text('Checking hospital connection...'),
        ),
      );
    }

    if (connectionError.isNotEmpty) {
      return Card(
        color: Colors.red.shade50,
        child: ListTile(
          leading: const Icon(Icons.error_outline, color: Colors.red),
          title: Text(connectionError),
          trailing: IconButton(
            onPressed: booking ? null : checkHospitalConnection,
            icon: const Icon(Icons.refresh),
          ),
        ),
      );
    }

    final connected = connectedHospitalId != null;

    return Card(
      color: connected ? Colors.green.shade50 : Colors.orange.shade50,
      child: ListTile(
        leading: Icon(
          connected ? Icons.verified : Icons.info_outline,
          color: connected ? Colors.green : Colors.orange,
        ),
        title: Text(
          connected ? 'CareFlow Connected — Demo' : 'External Hospital',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          connected
              ? 'Demo online queue booking available'
              : 'Online queue booking unavailable',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hospital Details'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Refresh Hospital Connection',
            onPressed: checkingConnection || booking
                ? null
                : checkHospitalConnection,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),

      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 750),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.local_hospital, size: 90, color: Colors.teal),

                const SizedBox(height: 20),

                Text(
                  hospital['name'] ?? 'Hospital',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 20),

                connectionStatus(),
                if (connectedHospitalId != null && !checkingConnection) ...[
                  const SizedBox(height: 16),

                  PatientConsultation(
                    key: ValueKey(connectedHospitalId),
                    hospitalId: connectedHospitalId!,
                    enabled: !booking,
                    onSelectionChanged: (department, doctor) {
                      setState(() {
                        selectedDepartment = department;
                        selectedDoctor = doctor;
                      });
                    },
                  ),
                ],
                if (connectedHospitalId == null &&
                    !checkingConnection &&
                    !demoEnabled) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: demoLoading ? null : enableDemoBooking,
                    icon: const Icon(Icons.science_outlined),
                    label: const Text('Enter Demo Booking Mode'),
                  ),
                ],
                if (demoEnabled) ...[
                  const SizedBox(height: 12),
                  const Card(
                    color: Color(0xFFFFF3E0),
                    child: Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(
                        'College Demonstration — This is a simulated booking. '
                        'No actual hospital appointment has been scheduled.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    key: ValueKey(
                      'demo-department-${selectedDepartment?["department_id"]}',
                    ),
                    isExpanded: true,
                    initialValue: validDemoId(
                      demoDepartments,
                      'department_id',
                      selectedDepartment,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Synthetic Demo Department',
                      border: OutlineInputBorder(),
                    ),
                    items: demoOptions(demoDepartments, 'department_id').entries
                        .map((entry) {
                          return DropdownMenuItem<int>(
                            value: entry.key,
                            child: Text(
                              entry.value['name']?.toString() ?? 'Department',
                            ),
                          );
                        })
                        .toList(),
                    onChanged: demoLoading || booking
                        ? null
                        : (id) {
                            final department = demoOptions(
                              demoDepartments,
                              'department_id',
                            )[id];

                            if (department == null || id == null) return;

                            setState(() {
                              selectedDepartment = department;
                              selectedDoctor = null;
                              demoDoctors = [];
                            });

                            loadDemoDoctors(id);
                          },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    key: ValueKey(
                      'demo-doctor-${selectedDepartment?["department_id"]}-${selectedDoctor?["doctor_id"]}',
                    ),
                    isExpanded: true,
                    initialValue: validDemoId(
                      demoDoctors,
                      'doctor_id',
                      selectedDoctor,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Synthetic Demo Doctor',
                      border: OutlineInputBorder(),
                    ),
                    items: demoOptions(demoDoctors, 'doctor_id').entries.map((
                      entry,
                    ) {
                      return DropdownMenuItem<int>(
                        value: entry.key,
                        child: Text(
                          entry.value['name']?.toString() ?? 'Doctor',
                        ),
                      );
                    }).toList(),
                    onChanged: demoLoading || booking
                        ? null
                        : (id) {
                            setState(() {
                              selectedDoctor = demoOptions(
                                demoDoctors,
                                'doctor_id',
                              )[id];
                            });
                          },
                  ),
                ],

                const SizedBox(height: 15),

                Card(
                  child: ListTile(
                    leading: const Icon(Icons.location_on, color: Colors.teal),
                    title: const Text('Address'),
                    subtitle: Text(hospital['address'] ?? 'Unavailable'),
                  ),
                ),

                Card(
                  child: ListTile(
                    leading: const Icon(Icons.phone, color: Colors.teal),
                    title: const Text('Phone Number'),
                    subtitle: Text(hospital['phone'] ?? 'Unavailable'),
                  ),
                ),

                Card(
                  child: ListTile(
                    leading: const Icon(
                      Icons.social_distance,
                      color: Colors.teal,
                    ),
                    title: const Text('Straight-line Distance'),
                    subtitle: Text(
                      hospital['distance_km'] == null
                          ? 'Unknown'
                          : '${hospital['distance_km']} km',
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                ElevatedButton.icon(
                  onPressed: openDirections,
                  icon: const Icon(Icons.directions),
                  label: const Text('Get Directions'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.all(18),
                  ),
                ),

                const SizedBox(height: 12),

                ElevatedButton.icon(
                  onPressed: booking
                      ? null
                      : connectedHospitalId != null &&
                            selectedDepartment != null &&
                            selectedDoctor != null &&
                            !checkingConnection
                      ? bookToken
                      : demoEnabled &&
                            selectedDepartment != null &&
                            selectedDoctor != null &&
                            !demoLoading
                      ? bookDemoToken
                      : null,
                  icon: booking
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.confirmation_number),
                  label: const Text('Book Queue Token'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.teal,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.all(18),
                  ),
                ),

                const SizedBox(height: 20),

                const Text(
                  'College project demonstration only. '
                  'Online booking is available only for '
                  'locally approved demo hospitals. '
                  'For actual medical appointments, '
                  'contact the hospital directly.',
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
