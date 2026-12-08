class ApiConfig {
  static const String baseUrl = String.fromEnvironment(
    'CAREFLOW_API_BASE_URL',
    defaultValue: 'http://127.0.0.1:5000',
  );

  static Uri uri(String path) => Uri.parse('$baseUrl$path');
}
