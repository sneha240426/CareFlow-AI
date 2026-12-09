import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ApiConfig {
  static const String baseUrl = String.fromEnvironment(
    'CAREFLOW_API_BASE_URL',
    defaultValue: 'http://127.0.0.1:5000',
  );

  static Uri uri(String path) => Uri.parse('$baseUrl$path');

  static bool get isRemoteBackend {
    final host = Uri.tryParse(baseUrl)?.host.toLowerCase() ?? '';
    return host.isNotEmpty &&
        host != '127.0.0.1' &&
        host != 'localhost' &&
        host != '::1';
  }

  static Duration get requestTimeout =>
      isRemoteBackend ? const Duration(seconds: 65) : const Duration(seconds: 25);

  static Future<void>? _warmUpInFlight;
  static DateTime? _lastWarmUpAt;

  static Future<void> warmUp() {
    if (!kIsWeb || !isRemoteBackend) {
      return Future<void>.value();
    }

    final now = DateTime.now();
    if (_warmUpInFlight != null) {
      return _warmUpInFlight!;
    }
    if (_lastWarmUpAt != null &&
        now.difference(_lastWarmUpAt!) < const Duration(seconds: 60)) {
      return Future<void>.value();
    }

    _lastWarmUpAt = now;
    _warmUpInFlight = http
        .get(uri('/api/hospitals'))
        .timeout(requestTimeout)
        .then<void>((_) {}, onError: (_) {})
        .whenComplete(() {
          _warmUpInFlight = null;
        });

    return _warmUpInFlight!;
  }

  static Map<String, dynamic>? decodeJsonMap(String body) {
    if (body.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {}
    return null;
  }

  static String extractErrorMessage(http.Response response, String fallback) {
    final data = decodeJsonMap(response.body);
    final apiError = data?['error']?.toString().trim();
    if (apiError != null && apiError.isNotEmpty) {
      return apiError;
    }

    if (response.statusCode == 502 ||
        response.statusCode == 503 ||
        response.statusCode == 504) {
      return 'Server is waking up or temporarily unavailable '
          '(HTTP ${response.statusCode}). Please try again in a moment.';
    }

    return fallback;
  }
}
