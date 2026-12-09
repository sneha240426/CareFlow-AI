import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:fl_chart/fl_chart.dart';

import 'auth_session.dart';
import 'api_config.dart';
import 'csv_download.dart';

class AdminAnalyticsPage extends StatefulWidget {
  const AdminAnalyticsPage({super.key});

  @override
  State<AdminAnalyticsPage> createState() => _AdminAnalyticsPageState();
}

class _AdminAnalyticsPageState extends State<AdminAnalyticsPage> {
  final String baseUrl = ApiConfig.baseUrl;

  List<Map<String, dynamic>> hospitals = [];

  Map<String, dynamic>? report;

  int selectedHospital = 0;

  DateTime? startDate;
  DateTime? endDate;

  bool loading = true;
  bool downloading = false;
  bool hospitalsReady = false;

  String? error;

  Map<String, String> appliedFilters = {};

  Map<String, String> get headers => {
    'Authorization': 'Bearer ${AuthSession.token}',
  };

  @override
  void initState() {
    super.initState();
    initialize();
  }

  String formatDate(DateTime date) {
    return '${date.year}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  Map<String, String> buildFilters() {
    return {
      if (selectedHospital != 0) 'hospital_id': selectedHospital.toString(),
      if (startDate != null) 'start_date': formatDate(startDate!),
      if (endDate != null) 'end_date': formatDate(endDate!),
    };
  }

  bool get authorized => AuthSession.isLoggedIn && AuthSession.role == 'admin';

  Future<void> initialize() async {
    setState(() {
      loading = true;
      error = null;
      hospitalsReady = false;
    });

    try {
      if (!authorized) {
        throw Exception('Session expired.');
      }

      final response = await http
          .get(Uri.parse('$baseUrl/api/admin/hospitals'), headers: headers)
          .timeout(ApiConfig.requestTimeout);

      if (!mounted) return;

      if (response.statusCode != 200) {
        throw Exception('Unable to load hospitals.');
      }

      final data = jsonDecode(response.body) as List;

      hospitals = data
          .map((item) => Map<String, dynamic>.from(item))
          .where((item) => item['is_verified'] == true)
          .toList();

      final demoResponse = await http.get(
        Uri.parse('$baseUrl/api/admin/demo/hospitals'),
        headers: headers,
      ).timeout(ApiConfig.requestTimeout);

      if (!mounted) return;

      if (demoResponse.statusCode != 200) {
        throw Exception('Unable to load demo hospitals.');
      }

      final demoHospitals = jsonDecode(demoResponse.body) as List;

      final hasApproved = hospitals.isNotEmpty;

      for (final hospital in demoHospitals) {
        hospitals.add({
          'hospital_id': -(hospital['demo_hospital_id'] as int),
          'name': "${hospital['name']} (DEMO)",
          'demo': true,
        });
      }

      if (!hasApproved && hospitals.isNotEmpty) {
        selectedHospital = hospitals.first['hospital_id'] as int;
      }

      hospitalsReady = true;

      await loadReport();
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e.toString();
          loading = false;
          report = null;
        });
      }
    }
  }

  Future<void> loadReport() async {
    if (!mounted) return;

    if (startDate != null && endDate != null && startDate!.isAfter(endDate!)) {
      setState(() {
        error = 'Start date must be before or equal to end date.';
        loading = false;
        report = null;
      });
      return;
    }

    final filters = buildFilters();

    setState(() {
      loading = true;
      error = null;
      report = null;
    });

    try {
      if (!authorized) {
        throw Exception('Session expired.');
      }

      final uri = Uri.parse('$baseUrl/api/admin/analytics')
          .replace(queryParameters: filters);

      final response = await http
          .get(uri, headers: headers)
          .timeout(ApiConfig.requestTimeout);

      if (!mounted) return;

      if (!authorized) {
        throw Exception('Session expired.');
      }

      if (response.statusCode != 200) {
        throw Exception('Unable to load analytics.');
      }

      final data = Map<String, dynamic>.from(jsonDecode(response.body));

      setState(() {
        report = data;
        appliedFilters = Map.of(filters);
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e.toString();
          report = null;
        });
      }
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  Future<void> selectDate(bool isStart) async {
    final selected = await showDatePicker(
      context: context,
      initialDate: (isStart ? startDate : endDate) ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );

    if (!mounted || selected == null) return;

    setState(() {
      if (isStart) {
        startDate = selected;
      } else {
        endDate = selected;
      }

      report = null;
      error = null;
    });
  }

  Future<void> downloadReport() async {
    if (report == null || downloading || loading || !authorized) {
      return;
    }

    setState(() => downloading = true);

    try {
      final uri = Uri.parse('$baseUrl/api/admin/analytics/export')
          .replace(queryParameters: appliedFilters);

      final response = await http
          .get(uri, headers: headers)
          .timeout(ApiConfig.requestTimeout);

      if (!mounted) return;

      if (!authorized || response.statusCode != 200) {
        throw Exception('CSV download failed.');
      }

      await downloadCsv(
        response.bodyBytes,
        'CareFlow_AI_Analytics_Report.csv',
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('CSV report download started.'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) {
        setState(() => downloading = false);
      }
    }
  }

  String value(String key, {String suffix = ''}) {
    final result = report?[key];

    if (result == null) {
      return 'N/A';
    }

    return '$result$suffix';
  }

  Widget metricCard(String title, String amount, IconData icon, Color color) {
    final screenWidth = MediaQuery.sizeOf(context).width;

    final cardWidth = screenWidth < 400
        ? screenWidth - 48
        : screenWidth < 600
        ? (screenWidth - 64) / 2
        : 230.0;

    return SizedBox(
      width: cardWidth,
      height: 210,
      child: Card(
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: 30),
              const SizedBox(height: 12),
              Text(
                amount,
                style: TextStyle(
                  color: color,
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(title, style: const TextStyle(fontSize: 15)),
            ],
          ),
        ),
      ),
    );
  }

  Widget statusChart() {
    final distribution = Map<String, dynamic>.from(
      report?['status_distribution'] ?? {},
    );

    final statuses = ['Waiting', 'In Progress', 'Completed', 'Cancelled'];

    final colors = [Colors.orange, Colors.blue, Colors.green, Colors.red];

    final total = (report?['total_tokens'] as num?) ?? 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Queue Status Distribution',
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),
            if (total == 0)
              const Center(child: Text('No token records available.'))
            else
              SizedBox(
                height: 260,
                child: PieChart(
                  PieChartData(
                    centerSpaceRadius: 45,
                    sectionsSpace: 3,
                    sections: List.generate(statuses.length, (index) {
                      final count =
                          (distribution[statuses[index]] as num?) ?? 0;

                      return PieChartSectionData(
                        value: count.toDouble(),
                        color: colors[index],
                        radius: 75,
                        showTitle: count > 0,
                        title: count.toString(),
                        titleStyle: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      );
                    }).where((section) => section.value > 0).toList(),
                  ),
                ),
              ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 20,
              runSpacing: 12,
              children: List.generate(
                statuses.length,
                (index) => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(width: 14, height: 14, color: colors[index]),
                    const SizedBox(width: 8),
                    Text(
                      '${statuses[index]}: '
                      '${distribution[statuses[index]] ?? 0}',
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget dailyChart() {
    final records = (report?['daily_report'] as List?) ?? [];

    final visibleRecords = records.length > 14
        ? records.sublist(records.length - 14)
        : records;

    double maxCount = 1;

    for (final item in visibleRecords) {
      final count = (item['total_tokens'] as num).toDouble();

      if (count > maxCount) {
        maxCount = count;
      }
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Daily Token Bookings',
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text('Booking dates in Indian Standard Time'),
            if (records.length > 14)
              const Text(
                'Showing latest 14 dates with bookings. '
                'CSV includes all selected records.',
              ),
            const SizedBox(height: 24),
            if (visibleRecords.isEmpty)
              const Center(child: Text('No booking records.'))
            else
              SizedBox(
                height: 280,
                child: BarChart(
                  BarChartData(
                    minY: 0,
                    maxY: maxCount + 1,
                    borderData: FlBorderData(show: false),
                    gridData: const FlGridData(
                      show: true,
                      drawVerticalLine: false,
                    ),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 40,
                          interval: maxCount > 10
                              ? (maxCount / 5).ceilToDouble()
                              : 1,
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 42,
                          interval: 1,
                          getTitlesWidget: (value, meta) {
                            final index = value.toInt();

                            if (index < 0 || index >= visibleRecords.length) {
                              return const SizedBox();
                            }

                            final date = visibleRecords[index]['date']
                                .toString();

                            return Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                date.substring(5),
                                style: const TextStyle(fontSize: 10),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    barGroups: List.generate(
                      visibleRecords.length,
                      (index) => BarChartGroupData(
                        x: index,
                        barRods: [
                          BarChartRodData(
                            toY: (visibleRecords[index]['total_tokens'] as num)
                                .toDouble(),
                            color: Colors.teal,
                            width: 18,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget filtersCard() {
    final disabled = loading || downloading || !hospitalsReady;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Report Filters',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              initialValue: selectedHospital,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Select Hospital',
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem(
                  value: 0,
                  child: Text('All approved hospitals'),
                ),
                ...hospitals.map(
                  (hospital) => DropdownMenuItem<int>(
                    value: hospital['hospital_id'] as int,
                    child: Text(
                      hospital['name'].toString(),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
              onChanged: disabled
                  ? null
                  : (selected) {
                      setState(() {
                        selectedHospital = selected ?? 0;
                        report = null;
                        error = null;
                      });
                    },
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                OutlinedButton.icon(
                  onPressed: disabled ? null : () => selectDate(true),
                  icon: const Icon(Icons.calendar_month),
                  label: Text(
                    startDate == null ? 'Start Date' : formatDate(startDate!),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: disabled ? null : () => selectDate(false),
                  icon: const Icon(Icons.calendar_month),
                  label: Text(
                    endDate == null ? 'End Date' : formatDate(endDate!),
                  ),
                ),
                FilledButton.icon(
                  onPressed: disabled ? null : () => loadReport(),
                  icon: const Icon(Icons.filter_alt),
                  label: const Text('Apply Filters'),
                ),
                TextButton(
                  onPressed: disabled
                      ? null
                      : () {
                          setState(() {
                            selectedHospital = 0;
                            startDate = null;
                            endDate = null;
                          });

                          loadReport();
                        },
                  child: const Text('Reset Filters'),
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
        title: const Text('Reports and Analytics'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Download CSV',
            icon: const Icon(Icons.download),
            onPressed: loading || downloading || report == null
                ? null
                : () => downloadReport(),
          ),
          IconButton(
            tooltip: 'Refresh Report',
            icon: const Icon(Icons.refresh),
            onPressed: loading || downloading
                ? null
                : () {
                    if (hospitalsReady) {
                      loadReport();
                    } else {
                      initialize();
                    }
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
                const Text(
                  'Hospital Performance Reports',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: Colors.teal,
                  ),
                ),
                const SizedBox(height: 8),
                const Text('Analyze hospital queue and booking records.'),
                const SizedBox(height: 20),
                filtersCard(),
                const SizedBox(height: 20),
                if (loading) const Center(child: CircularProgressIndicator()),
                if (error != null) ...[
                  Text(error!, style: const TextStyle(color: Colors.red)),
                  TextButton(
                    onPressed: loading
                        ? null
                        : () {
                            if (hospitalsReady) {
                              loadReport();
                            } else {
                              initialize();
                            }
                          },
                    child: const Text('Retry'),
                  ),
                ],
                if (!loading && report == null && error == null)
                  const Text('Apply filters to generate the report.'),
                if (report != null) ...[
                  const Text(
                    'Analytics Overview',
                    style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      metricCard(
                        'Total Tokens',
                        value('total_tokens'),
                        Icons.confirmation_number,
                        Colors.teal,
                      ),
                      metricCard(
                        'Unique Patients',
                        value('unique_patients'),
                        Icons.people,
                        Colors.blue,
                      ),
                      metricCard(
                        'Completed Tokens',
                        value('completed_tokens'),
                        Icons.check_circle,
                        Colors.green,
                      ),
                      metricCard(
                        'Cancelled Tokens',
                        value('cancelled_tokens'),
                        Icons.cancel,
                        Colors.red,
                      ),
                      metricCard(
                        'Waiting Tokens',
                        value('waiting_tokens'),
                        Icons.access_time,
                        Colors.orange,
                      ),
                      metricCard(
                        'Emergency Priority Tokens',
                        value('emergency_tokens'),
                        Icons.emergency,
                        Colors.red,
                      ),
                      metricCard(
                        'Completion Rate',
                        value('completion_rate', suffix: '%'),
                        Icons.trending_up,
                        Colors.green,
                      ),
                      metricCard(
                        'Cancellation Rate',
                        value('cancellation_rate', suffix: '%'),
                        Icons.trending_down,
                        Colors.red,
                      ),
                      metricCard(
                        'Average Consultation',
                        value('avg_consultation_minutes', suffix: ' min'),
                        Icons.medical_services,
                        Colors.purple,
                      ),
                      metricCard(
                        'Average Recorded Waiting',
                        value('avg_recorded_waiting_minutes', suffix: ' min'),
                        Icons.timer,
                        Colors.orange,
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Consultation duration samples: '
                    '${value('consultation_sample_count')}',
                  ),
                  Text(
                    'Recorded waiting time samples: '
                    '${value('waiting_sample_count')}',
                  ),
                  const SizedBox(height: 20),
                  statusChart(),
                  const SizedBox(height: 20),
                  dailyChart(),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: downloading || loading
                          ? null
                          : () => downloadReport(),
                      icon: const Icon(Icons.download),
                      label: Text(
                        downloading ? 'Downloading...' : 'Download CSV Report',
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.orange.shade200),
                  ),
                  child: const Text(
                    'College Project Demonstration\n\n'
                    'Reports contain development and '
                    'demonstration records only. '
                    'They do not represent actual '
                    'hospital performance.\n\n'
                    'Date filters use token booking dates. '
                    'Duration averages exclude missing '
                    'or invalid timestamps. '
                    'Emergency counts represent stored '
                    'token priorities.',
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
