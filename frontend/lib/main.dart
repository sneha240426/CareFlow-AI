import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:geolocator/geolocator.dart';

import 'hospital_details.dart';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'welcome_page.dart';
import 'admin_dashboard.dart';
import 'login_page.dart';
import 'auth_session.dart';
import 'session_guard.dart';
import 'patient_profile.dart';
import 'my_tokens.dart';
import 'department_recommendation.dart';
import 'api_config.dart';

void main() {
  runApp(const CareFlowApp());
}

class CareFlowApp extends StatelessWidget {
  const CareFlowApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'CareFlow AI',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF087F8C)),
        useMaterial3: true,
      ),
      home: Builder(
        builder: (context) => WelcomePage(
          onPatientPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (loginContext) => LoginPage(
                  role: 'patient',
                  onLoginSuccess: (userData) {
                    Navigator.pushReplacement(
                      loginContext,
                      MaterialPageRoute(
                        builder: (context) => SessionGuard(
                          requiredRole: 'patient',
                          child: const CareFlowHomePage(),
                        ),
                      ),
                    );
                  },
                ),
              ),
            );
          },
          onAdminPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (loginContext) => LoginPage(
                  role: 'admin',
                  onLoginSuccess: (userData) {
                    Navigator.pushReplacement(
                      loginContext,
                      MaterialPageRoute(
                        builder: (context) => SessionGuard(
                          requiredRole: 'admin',
                          child: AdminDashboard(),
                        ),
                      ),
                    );
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class CareFlowHomePage extends StatefulWidget {
  const CareFlowHomePage({super.key});

  @override
  State<CareFlowHomePage> createState() => _CareFlowHomePageState();
}

class _CareFlowHomePageState extends State<CareFlowHomePage> {
  String backendStatus = 'Not checked yet';
  bool isChecking = false;
  String locationStatus = 'Detecting your location...';
  double? latitude;
  double? longitude;
  List<dynamic> nearbyHospitals = [];
  bool isLoadingHospitals = false;
  String hospitalStatus = 'Waiting for location...';
  int searchRadius = 5;
  bool isSelectingLocation = false;
  int hospitalSearchGeneration = 0;
  final MapController mapController = MapController();
  String? selectedHospitalPlaceId;
  double mapZoom = 13;
  String hospitalFilter = 'All Hospitals';
  final TextEditingController hospitalNameController =
      TextEditingController();

  LatLng? selectedMapLocation;
  final TextEditingController locationController = TextEditingController();

  bool isSearchingLocation = false;

  String manualLocationStatus = '';

  List<dynamic> locationSuggestions = [];
  Future<void> searchManualLocation() async {
    final query = locationController.text.trim();

    if (query.length < 3) {
      setState(() {
        manualLocationStatus = 'Enter at least 3 characters';
        locationSuggestions = [];
      });
      return;
    }

    setState(() {
      isSearchingLocation = true;
      manualLocationStatus = 'Searching locations...';
      locationSuggestions = [];
    });

    try {
      final url = ApiConfig.uri('/api/search-location').replace(queryParameters: {
        'query': query,
      });

      final response = await http
          .get(url)
          .timeout(ApiConfig.requestTimeout);

      if (!mounted) return;

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        setState(() {
          locationSuggestions = data['locations'] ?? [];

          manualLocationStatus = locationSuggestions.isEmpty
              ? 'No locations found'
              : 'Select your location';
        });
      } else {
        setState(() {
          manualLocationStatus = 'Location search failed';
        });
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        manualLocationStatus = 'Unable to search locations';
      });
    } finally {
      if (mounted) {
        setState(() {
          isSearchingLocation = false;
        });
      }
    }
  }

  Future<void> fetchNearbyHospitals() async {
    if (latitude == null || longitude == null) {
      return;
    }

    final generation = ++hospitalSearchGeneration;
    final requestLatitude = latitude;
    final requestLongitude = longitude;
    final requestRadius = searchRadius;

    setState(() {
      isLoadingHospitals = true;
      nearbyHospitals = [];
      hospitalStatus = 'Searching for nearby hospitals...';
    });

    try {
      final url = Uri.parse(
        '${ApiConfig.baseUrl}/api/nearby-hospitals'
        '?lat=$requestLatitude&lon=$requestLongitude&radius=$requestRadius',
      );

      final response = await http.get(url).timeout(const Duration(seconds: 50));

      if (!mounted) return;
      if (generation != hospitalSearchGeneration) return;

      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        setState(() {
          nearbyHospitals = data['hospitals'] ?? [];
          hospitalStatus = nearbyHospitals.isEmpty
              ? 'No mapped hospitals found within $searchRadius km.'
              : '${nearbyHospitals.length} nearby hospitals found.';
        });
      } else {
        setState(() {
          hospitalStatus = data['error'] ?? 'Unable to retrieve hospitals.';
        });
      }
    } catch (error) {
      if (!mounted) return;

      setState(() {
        hospitalStatus = 'Hospital discovery unavailable. Please try again.';
      });
    } finally {
      if (mounted) {
        setState(() {
          isLoadingHospitals = false;
        });
      }
    }
  }

  @override
  void initState() {
    super.initState();
    detectLocation();
  }

  Future<void> detectLocation() async {
    try {
      LocationPermission permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        setState(() {
          locationStatus = 'Please allow location access.';
        });
        return;
      }

      Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 30),
        ),
      );

      if (!mounted) return;

      setState(() {
        latitude = position.latitude;
        longitude = position.longitude;
        locationStatus = position.accuracy <= 100
            ? 'Location detected successfully!\nAccuracy: ${position.accuracy.toStringAsFixed(1)} metres'
            : 'Warning: Low location accuracy.\nAccuracy: ${position.accuracy.toStringAsFixed(1)} metres';
      });

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        mapController.move(LatLng(position.latitude, position.longitude), 13);
        mapZoom = 13;
      });
      await fetchNearbyHospitals();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        locationStatus = 'Unable to detect location: $error';
      });
    }
  }

  Future<void> checkBackend() async {
    setState(() {
      isChecking = true;
      backendStatus = 'Checking backend...';
    });

    try {
      var response = await http
          .get(ApiConfig.uri('/api/health'))
          .timeout(ApiConfig.requestTimeout);

      if (response.statusCode == 404) {
        response = await http
            .get(ApiConfig.uri('/api/hospitals'))
            .timeout(ApiConfig.requestTimeout);
      }

      if (!mounted) return;

      if (response.statusCode == 200) {
        final data = ApiConfig.decodeJsonMap(response.body);
        setState(() {
          backendStatus =
              data?['message']?.toString() ?? 'CareFlow AI backend connected!';
        });
      } else {
        setState(() {
          backendStatus = 'Backend returned status ${response.statusCode}';
        });
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        backendStatus = 'Could not connect. Check that Flask is running.';
      });
    } finally {
      if (mounted) {
        setState(() {
          isChecking = false;
        });
      }
    }
  }

  void recenterMap() {
    if (latitude == null || longitude == null) return;
    mapController.move(LatLng(latitude!, longitude!), mapZoom);
  }

  void useCurrentLocation() {
    detectLocation();
  }

  List<dynamic> get filteredHospitals {
    final query = hospitalNameController.text.trim().toLowerCase();
    return nearbyHospitals.where((hospital) {
      final name = hospital['name']?.toString().toLowerCase() ?? '';
      final status =
          hospital['booking_status']?.toString() ?? 'demo_available';
      if (query.isNotEmpty && !name.contains(query)) return false;
      if (hospitalFilter == 'Connected Hospitals') {
        return status == 'connected';
      }
      if (hospitalFilter == 'Demo Booking Available') {
        return status != 'connected';
      }
      return true;
    }).toList();
  }

  void fitAllHospitals() {
    final points = <LatLng>[];
    if (latitude != null && longitude != null) {
      points.add(LatLng(latitude!, longitude!));
    }
    for (final hospital in nearbyHospitals) {
      if (hospital['latitude'] is num && hospital['longitude'] is num) {
        points.add(LatLng(
          (hospital['latitude'] as num).toDouble(),
          (hospital['longitude'] as num).toDouble(),
        ));
      }
    }
    if (points.length == 1) {
      mapController.move(points.first, 13);
    } else if (points.length > 1) {
      mapController.fitCamera(
        CameraFit.coordinates(
          coordinates: points,
          padding: const EdgeInsets.all(48),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F8FA),
      appBar: AppBar(
        backgroundColor: const Color(0xFF087F8C),
        foregroundColor: Colors.white,
        title: const Text(
          'CareFlow AI',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            tooltip: 'Department Guidance',
            icon: const Icon(Icons.medical_services_outlined),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const DepartmentRecommendationPage(),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'My Queue Tokens',
            icon: const Icon(Icons.confirmation_number),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const MyTokensPage()),
              );
            },
          ),
          IconButton(
            tooltip: 'My Profile',
            icon: const Icon(Icons.person),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const PatientProfilePage(),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'Logout',
            icon: const Icon(Icons.logout),
            onPressed: () async {
              final revoked = await AuthSession.logout();

              if (!context.mounted) return;

              Navigator.of(context).popUntil((route) => route.isFirst);

              ScaffoldMessenger.of(context).showSnackBar(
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
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Welcome to CareFlow AI',
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF163344),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Healthcare navigation and intelligent queue management',
                  style: TextStyle(fontSize: 16, color: Colors.black54),
                ),
                const SizedBox(height: 28),
                Card(
                  color: Colors.white,
                  child: ListTile(
                    leading: const Icon(
                      Icons.my_location,
                      color: Color(0xFF087F8C),
                      size: 32,
                    ),
                    title: const Text('Your Current Location'),
                    subtitle: Text(
                      latitude != null && longitude != null
                          ? '$locationStatus\nLatitude: $latitude\nLongitude: $longitude'
                          : locationStatus,
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.refresh),
                      onPressed: detectLocation,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Search Location Manually',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        const SizedBox(height: 12),

                        TextField(
                          controller: locationController,
                          decoration: const InputDecoration(
                            hintText: 'Enter city, area or address',
                            prefixIcon: Icon(Icons.location_on),
                            border: OutlineInputBorder(),
                          ),
                          onSubmitted: (_) {
                            if (!isSearchingLocation) {
                              searchManualLocation();
                            }
                          },
                        ),

                        const SizedBox(height: 12),

                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: isSearchingLocation
                                ? null
                                : searchManualLocation,
                            icon: const Icon(Icons.search),
                            label: const Text('Search Location'),
                          ),
                        ),

                        if (isSearchingLocation)
                          const Center(child: CircularProgressIndicator()),

                        if (manualLocationStatus.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.all(8),
                            child: Text(manualLocationStatus),
                          ),

                        ...locationSuggestions.map((location) {
                          return ListTile(
                            leading: const Icon(Icons.location_on),
                            title: Text(
                              location['address'] ?? 'Unknown location',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () async {
                              final lat = location['latitude'];
                              final lon = location['longitude'];

                              if (lat is! num || lon is! num) {
                                return;
                              }

                              setState(() {
                                latitude = lat.toDouble();
                                longitude = lon.toDouble();

                                locationStatus = 'Location selected manually';

                                locationController.text =
                                    location['address'] ?? '';

                                manualLocationStatus =
                                    'Selected: ${locationController.text}';

                                locationSuggestions = [];
                                nearbyHospitals = [];
                              });

                              FocusScope.of(context).unfocus();
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (!mounted) return;
                                mapController.move(
                                  LatLng(lat.toDouble(), lon.toDouble()),
                                  13,
                                );
                                mapZoom = 13;
                              });

                              await fetchNearbyHospitals();
                            },
                          );
                        }),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 20),
                if (latitude != null && longitude != null)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Nearby Hospitals Map',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),

                          const SizedBox(height: 12),

                          ElevatedButton.icon(
                            onPressed: () {
                              setState(() {
                                isSelectingLocation = !isSelectingLocation;
                                selectedMapLocation = null;
                              });
                            },
                            icon: Icon(
                              isSelectingLocation
                                  ? Icons.close
                                  : Icons.my_location,
                            ),
                            label: Text(
                              isSelectingLocation
                                  ? 'Cancel Selection'
                                  : 'Correct My Location',
                            ),
                          ),

                          if (isSelectingLocation)
                            const Padding(
                              padding: EdgeInsets.all(8),
                              child: Text(
                                'Tap your correct location on the map.',
                                style: TextStyle(
                                  color: Colors.orange,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),

                          const SizedBox(height: 12),
                          if (isSelectingLocation &&
                              selectedMapLocation != null)
                            ElevatedButton.icon(
                              onPressed: () async {
                                final point = selectedMapLocation!;

                                setState(() {
                                  latitude = point.latitude;
                                  longitude = point.longitude;

                                  locationStatus =
                                      'Location corrected using map';

                                  locationController.clear();
                                  locationSuggestions = [];
                                  manualLocationStatus =
                                      'Location selected on map';

                                  isSelectingLocation = false;
                                  selectedMapLocation = null;
                                  nearbyHospitals = [];
                                });

                                await fetchNearbyHospitals();
                              },
                              icon: const Icon(Icons.check_circle),
                              label: const Text('Confirm Location'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.teal,
                                foregroundColor: Colors.white,
                              ),
                            ),

                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              IconButton(
                                tooltip: 'Zoom in',
                                onPressed: () {
                                  mapZoom = (mapZoom + 1).clamp(2, 18).toDouble();
                                  mapController.move(
                                    mapController.camera.center,
                                    mapZoom,
                                  );
                                },
                                icon: const Icon(Icons.zoom_in),
                              ),
                              IconButton(
                                tooltip: 'Zoom out',
                                onPressed: () {
                                  mapZoom = (mapZoom - 1).clamp(2, 18).toDouble();
                                  mapController.move(
                                    mapController.camera.center,
                                    mapZoom,
                                  );
                                },
                                icon: const Icon(Icons.zoom_out),
                              ),
                              TextButton.icon(
                                onPressed: recenterMap,
                                icon: const Icon(Icons.my_location),
                                label: const Text('Recenter'),
                              ),
                              TextButton.icon(
                                onPressed: useCurrentLocation,
                                icon: const Icon(Icons.gps_fixed),
                                label: const Text('Use My Location'),
                              ),
                              TextButton.icon(
                                onPressed: fitAllHospitals,
                                icon: const Icon(Icons.zoom_out_map),
                                label: const Text('Fit All'),
                              ),
                              TextButton.icon(
                                onPressed: () {
                                  mapZoom = 13;
                                  recenterMap();
                                },
                                icon: const Icon(Icons.restart_alt),
                                label: const Text('Reset View'),
                              ),
                            ],
                          ),
                          SizedBox(
                            height: 350,
                            child: FlutterMap(
                              mapController: mapController,
                              options: MapOptions(
                                initialCenter: LatLng(latitude!, longitude!),
                                initialZoom: 13,

                                onTap: (tapPosition, point) {
                                  if (isSelectingLocation) {
                                    setState(() {
                                      selectedMapLocation = point;
                                    });
                                  }
                                },
                              ),
                              children: [
                                TileLayer(
                                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                  userAgentPackageName: 'com.careflow.ai',
                                ),

                                MarkerLayer(
                                  markers: [
                                    Marker(
                                      point: LatLng(latitude!, longitude!),
                                      width: 45,
                                      height: 45,
                                      child: const Icon(
                                        Icons.location_on,
                                        color: Colors.blue,
                                        size: 45,
                                      ),
                                    ),
                                    if (isSelectingLocation &&
                                        selectedMapLocation != null)
                                      Marker(
                                        point: selectedMapLocation!,
                                        width: 50,
                                        height: 50,
                                        child: const Icon(
                                          Icons.location_on,
                                          color: Colors.orange,
                                          size: 50,
                                        ),
                                      ),
                                    ...nearbyHospitals
                                        .where((hospital) {
                                          return hospital['latitude'] is num &&
                                              hospital['longitude'] is num;
                                        })
                                        .map((hospital) {
                                          return Marker(
                                            point: LatLng(
                                              (hospital['latitude'] as num)
                                                  .toDouble(),
                                              (hospital['longitude'] as num)
                                                  .toDouble(),
                                            ),
                                            width: 40,
                                            height: 40,
                                            child: Tooltip(
                                              message:
                                                  hospital['name'] ??
                                                  'Hospital',
                                              child: GestureDetector(
                                                onTap: () {
                                                  final placeId =
                                                      hospital['place_id']
                                                          ?.toString();
                                                  setState(() {
                                                    selectedHospitalPlaceId =
                                                        placeId;
                                                  });
                                                  showModalBottomSheet<void>(
                                                    context: context,
                                                    builder: (sheetContext) =>
                                                        ListTile(
                                                          leading: const Icon(
                                                            Icons.local_hospital,
                                                          ),
                                                          title: Text(
                                                            hospital['name'] ??
                                                                'Hospital',
                                                          ),
                                                          subtitle: Text(
                                                            hospital['address']
                                                                    ?.toString() ??
                                                                'Address unavailable',
                                                          ),
                                                          trailing:
                                                              const Icon(
                                                            Icons.open_in_new,
                                                          ),
                                                          onTap: () {
                                                            Navigator.pop(
                                                              sheetContext,
                                                            );
                                                            Navigator.push(
                                                              context,
                                                              MaterialPageRoute(
                                                                builder:
                                                                    (context) =>
                                                                        HospitalDetailsPage(
                                                                          hospital:
                                                                              Map<String, dynamic>.from(hospital),
                                                                          userLatitude:
                                                                              latitude,
                                                                          userLongitude:
                                                                              longitude,
                                                                        ),
                                                              ),
                                                            );
                                                          },
                                                        ),
                                                  );
                                                },
                                                child: Icon(
                                                  Icons.local_hospital,
                                                  color: selectedHospitalPlaceId ==
                                                          hospital['place_id']
                                                      ? Colors.amber
                                                      : hospital['booking_status'] ==
                                                              'connected'
                                                          ? Colors.green
                                                          : Colors.red,
                                                  size: selectedHospitalPlaceId ==
                                                          hospital['place_id']
                                                      ? 42
                                                      : 32,
                                                ),
                                              ),
                                            ),
                                          );
                                        }),
                                  ],
                                ),

                                SimpleAttributionLayer.singleLink(
                                  text: 'OpenStreetMap contributors',
                                  onTap: () => launchUrl(
                                    Uri.parse(
                                      'https://www.openstreetmap.org/copyright',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                const SizedBox(height: 20),
                const Text(
                  'Nearby Hospitals',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF163344),
                  ),
                ),

                const SizedBox(height: 12),

                Row(
                  children: [
                    const Text('Search Radius: '),
                    const SizedBox(width: 10),
                    DropdownButton<int>(
                      value: searchRadius,
                      items: [5, 10, 15, 25].map((radius) {
                        return DropdownMenuItem<int>(
                          value: radius,
                          child: Text('$radius km'),
                        );
                      }).toList(),
                      onChanged: isLoadingHospitals
                          ? null
                          : (value) {
                              if (value != null) {
                                setState(() {
                                  searchRadius = value;
                                });
                                fetchNearbyHospitals();
                              }
                            },
                    ),
                    IconButton(
                      icon: const Icon(Icons.refresh),
                      onPressed: isLoadingHospitals
                          ? null
                          : fetchNearbyHospitals,
                    ),
                  ],
                ),

                const SizedBox(height: 10),

                Text(hospitalStatus),

                const SizedBox(height: 12),
                TextField(
                  controller: hospitalNameController,
                  decoration: const InputDecoration(
                    labelText: 'Search hospital name',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: hospitalFilter,
                  decoration: const InputDecoration(
                    labelText: 'Hospital filter',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    'All Hospitals',
                    'Connected Hospitals',
                    'Demo Booking Available',
                    'Nearest Hospitals',
                  ]
                      .map((filter) => DropdownMenuItem(
                            value: filter,
                            child: Text(filter),
                          ))
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() {
                        hospitalFilter = value;
                      });
                    }
                  },
                ),
                const SizedBox(height: 12),

                if (isLoadingHospitals)
                  const Center(child: CircularProgressIndicator()),

                ...filteredHospitals.map((hospital) {
                  return Card(
                    color: Colors.white,
                    margin: const EdgeInsets.only(bottom: 12),
                    child: ListTile(
                      onTap: () {
                        final placeId = hospital['place_id']?.toString();
                        setState(() {
                          selectedHospitalPlaceId = placeId;
                        });
                        if (hospital['latitude'] is num &&
                            hospital['longitude'] is num) {
                          mapController.move(
                            LatLng(
                              (hospital['latitude'] as num).toDouble(),
                              (hospital['longitude'] as num).toDouble(),
                            ),
                            15,
                          );
                        }
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => HospitalDetailsPage(
                              hospital: Map<String, dynamic>.from(hospital),
                              userLatitude: latitude,
                              userLongitude: longitude,
                            ),
                          ),
                        );
                      },
                      leading: const Icon(
                        Icons.local_hospital,
                        color: Color(0xFF087F8C),
                        size: 35,
                      ),
                      title: Text(
                        hospital['name'] ?? 'Unknown Hospital',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        '${hospital['address']}\n'
                        'Phone: ${hospital['phone']}\n'
                        '${hospital['booking_status'] == 'connected'
                            ? 'Connected — Booking Available'
                            : 'Demo Booking Available'}',
                      ),
                      trailing: Text(
                        '${hospital['distance_km']} km',
                        style: const TextStyle(
                          color: Color(0xFF087F8C),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  );
                }),

                const Text(
                  'Data: © OpenStreetMap contributors',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),

                const SizedBox(height: 28),
                Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  children: const [
                    FeatureCard(
                      icon: Icons.local_hospital,
                      title: 'Find Hospitals',
                      description:
                          'Discover nearby hospitals using your location.',
                    ),
                    FeatureCard(
                      icon: Icons.confirmation_number,
                      title: 'Manage Queue',
                      description:
                          'Register and view your hospital queue token.',
                    ),
                    FeatureCard(
                      icon: Icons.access_time,
                      title: 'Waiting Time',
                      description: 'View estimated waiting time information.',
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                Card(
                  color: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Backend Connection Test',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(backendStatus),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: isChecking ? null : checkBackend,
                          child: Text(
                            isChecking ? 'Checking...' : 'Check Backend',
                          ),
                        ),
                      ],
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

class FeatureCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;

  const FeatureCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 280,
      child: Card(
        color: Colors.white,
        elevation: 1,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 36, color: const Color(0xFF087F8C)),
              const SizedBox(height: 16),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(description),
            ],
          ),
        ),
      ),
    );
  }
}
