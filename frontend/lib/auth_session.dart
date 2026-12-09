import 'package:http/http.dart' as http;
import 'api_config.dart';

class AuthSession {
  static String? token;
  static int? userId;
  static String? name;
  static String? email;
  static String? role;
  static DateTime? expiresAt;

  // Save login session
  static void saveSession(Map<String, dynamic> data) {
    token = data['token'] as String?;
    userId = (data['user_id'] as num?)?.toInt();
    name = data['name'] as String?;
    email = data['email'] as String?;
    role = data['role'] as String?;

    final seconds = (data['expires_in'] as num?)?.toInt() ?? 0;

    expiresAt = DateTime.now().add(
      Duration(seconds: seconds),
    );
  }

  // Check login status
  static bool get isLoggedIn {
    return token != null &&
        token!.isNotEmpty &&
        expiresAt != null &&
        DateTime.now().isBefore(expiresAt!);
  }

  // Authentication headers
  static Map<String, String> get headers {
    return {
      'Content-Type': 'application/json',
      if (isLoggedIn)
        'Authorization': 'Bearer $token',
    };
  }

  // Check user role
  static bool get isPatient =>
      isLoggedIn && role == 'patient';

  static bool get isAdmin =>
      isLoggedIn && role == 'admin';

  // Clear local session
  static void clearSession() {
    token = null;
    userId = null;
    name = null;
    email = null;
    role = null;
    expiresAt = null;
  }

  // Logout from backend
  static Future<bool> logout() async {
    bool revoked = false;

    try {
      if (token != null) {
        final response = await http.post(
          Uri.parse(
            ApiConfig.uri('/api/logout').toString(),
          ),
          headers: {
            'Authorization': 'Bearer $token',
          },
        ).timeout(ApiConfig.requestTimeout);

        revoked = response.statusCode == 200;
      }
    } catch (_) {
      revoked = false;
    } finally {
      clearSession();
    }

    return revoked;
  }
}