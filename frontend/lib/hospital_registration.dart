import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'auth_session.dart';
import 'api_config.dart';

class HospitalRegistrationPage extends StatefulWidget {
  const HospitalRegistrationPage({super.key});

  @override
  State<HospitalRegistrationPage> createState() =>
      _HospitalRegistrationPageState();
}

class _HospitalRegistrationPageState
    extends State<HospitalRegistrationPage> {
  final locationController = TextEditingController();

  final String baseUrl = ApiConfig.baseUrl;

  List<dynamic> locations = [];
  List<dynamic> hospitals = [];

  bool loading = false;
  bool registering = false;

  String message = '';
  double radius = 10;

  Map<String, dynamic>? selectedLocation;
  Map<String, dynamic>? selectedHospital;

  @override
  void dispose() {
    locationController.dispose();
    super.dispose();
  }

  Future<void> searchLocation() async {
    final query = locationController.text.trim();

    if (query.length < 3) {
      setState(() {
        message = 'Enter at least 3 characters.';
      });
      return;
    }

    setState(() {
      loading = true;
      message = '';
      locations = [];
      hospitals = [];
      selectedLocation = null;
      selectedHospital = null;
    });

    try {
      final uri = Uri.parse(
        '$baseUrl/api/search-location',
      ).replace(queryParameters: {'query': query});

      final response = await http
          .get(uri)
          .timeout(const Duration(seconds: 40));

      final data = jsonDecode(response.body);

      if (!mounted) return;

      if (response.statusCode == 200) {
        setState(() {
          locations = data['locations'] ?? [];
          message = locations.isEmpty
              ? 'No locations found.'
              : 'Select your hospital location.';
        });
      } else {
        setState(() {
          message = data['error'] ?? 'Location search failed.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        message = 'Unable to search locations. Please retry.';
      });
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  Future<void> discoverHospitals(
    Map<String, dynamic> location,
  ) async {
    setState(() {
      loading = true;
      selectedLocation = location;
      selectedHospital = null;
      hospitals = [];
      locations = [];
      message = '';
    });

    try {
      final uri = Uri.parse(
        '$baseUrl/api/nearby-hospitals',
      ).replace(queryParameters: {
        'lat': location['latitude'].toString(),
        'lon': location['longitude'].toString(),
        'radius': radius.toInt().toString(),
      });

      final response = await http
          .get(uri)
          .timeout(const Duration(seconds: 40));

      final data = jsonDecode(response.body);

      if (!mounted) return;

      if (response.statusCode == 200) {
        setState(() {
          hospitals = data['hospitals'] ?? [];
          message = hospitals.isEmpty
              ? 'No hospitals found in this area.'
              : '${hospitals.length} hospitals found.';
        });
      } else {
        setState(() {
          message = data['error'] ?? 'Hospital search failed.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        message = 'Hospital discovery unavailable. Please retry.';
      });
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  Future<void> registerHospital() async {
    final hospital = selectedHospital;

    if (hospital == null || registering) return;

    if (!AuthSession.isLoggedIn ||
        AuthSession.role != 'admin') {
      setState(() {
        message = 'Admin login required.';
      });
      return;
    }

    setState(() {
      registering = true;
      message = '';
    });

    try {
      final response = await http.post(
        Uri.parse('$baseUrl/api/hospitals/register'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${AuthSession.token}',
        },
        body: jsonEncode({
          'place_id': hospital['place_id'],
        }),
      ).timeout(const Duration(seconds: 40));

      final data = jsonDecode(response.body);

      if (!mounted) return;

      if (response.statusCode == 201) {
        setState(() {
          message =
              '${data['name']} registered. Approval pending.';
          selectedHospital = null;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Colors.green,
            content: Text(
              'Hospital registration submitted successfully.',
            ),
          ),
        );
      } else {
        setState(() {
          message = data['error'] ?? 'Registration failed.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        message =
            'Registration result unavailable. Check before retrying.';
      });
    } finally {
      if (mounted) {
        setState(() => registering = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = loading || registering;

    return Scaffold(
      backgroundColor: const Color(0xFFF2F7F8),
      appBar: AppBar(
        title: const Text('Hospital Registration'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Register Your Hospital',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: Colors.teal,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Search your location and select a real hospital.',
                ),
                const SizedBox(height: 16),
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'College demonstration only. Registration '
                      'does not establish an official hospital '
                      'partnership or real appointment service.',
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: locationController,
                  enabled: !busy,
                  decoration: const InputDecoration(
                    labelText: 'Enter city or area',
                    hintText: 'Search hospital location',
                    prefixIcon: Icon(Icons.location_on),
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) {
                    if (!busy) searchLocation();
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<double>(
                  initialValue: radius,
                  decoration: const InputDecoration(
                    labelText: 'Search radius',
                    border: OutlineInputBorder(),
                  ),
                  items: [5.0, 10.0, 15.0, 25.0]
                      .map(
                        (value) => DropdownMenuItem(
                          value: value,
                          child: Text('${value.toInt()} km'),
                        ),
                      )
                      .toList(),
                  onChanged: busy
                      ? null
                      : (value) {
                          if (value == null) return;
                          setState(() => radius = value);

                          final location = selectedLocation;
                          if (location != null) {
                            discoverHospitals(location);
                          }
                        },
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: busy ? null : searchLocation,
                    icon: const Icon(Icons.search),
                    label: const Text('Search Location'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.teal,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.all(18),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                if (busy)
                  const Center(
                    child: CircularProgressIndicator(),
                  ),
                if (message.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                    ),
                    child: Text(
                      message,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ...locations.map(
                  (location) => Card(
                    child: ListTile(
                      leading: const Icon(
                        Icons.location_on,
                        color: Colors.teal,
                      ),
                      title: Text(
                        location['address']?.toString() ??
                            'Location',
                      ),
                      onTap: busy
                          ? null
                          : () => discoverHospitals(
                                Map<String, dynamic>.from(
                                  location,
                                ),
                              ),
                    ),
                  ),
                ),
                if (selectedLocation != null)
                  Text(
                    'Location: '
                    '${selectedLocation!['address'] ?? ''}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ...hospitals.map((hospital) {
                  final selected =
                      selectedHospital?['place_id'] ==
                          hospital['place_id'];

                  return Card(
                    color: selected
                        ? Colors.teal.shade50
                        : Colors.white,
                    child: ListTile(
                      leading: const Icon(
                        Icons.local_hospital,
                        color: Colors.teal,
                      ),
                      title: Text(
                        hospital['name']?.toString() ??
                            'Hospital',
                      ),
                      subtitle: Text(
                        '${hospital['address'] ?? ''}\n'
                        'Distance: '
                        '${hospital['distance_km'] ?? '-'} km',
                      ),
                      trailing: Icon(
                        selected
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked,
                        color: Colors.teal,
                      ),
                      onTap: busy
                          ? null
                          : () {
                              setState(() {
                                selectedHospital =
                                    Map<String, dynamic>.from(
                                  hospital,
                                );
                              });
                            },
                    ),
                  );
                }),
                const SizedBox(height: 20),
                if (selectedHospital != null)
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: busy
                          ? null
                          : registerHospital,
                      icon: const Icon(Icons.app_registration),
                      label: const Text(
                        'Submit Hospital Registration',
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
      ),
    );
  }
}