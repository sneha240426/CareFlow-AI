import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import 'register_page.dart';
import 'auth_session.dart';
import 'api_config.dart';

class LoginPage extends StatefulWidget {
  final String role;
  final void Function(Map<String, dynamic>) onLoginSuccess;

  const LoginPage({
    super.key,
    required this.role,
    required this.onLoginSuccess,
  });

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  bool isLoading = false;
  bool hidePassword = true;
  String errorMessage = '';
  String statusMessage = '';

  @override
  void initState() {
    super.initState();
    ApiConfig.warmUp();
  }

  Future<void> login() async {
    final email = emailController.text.trim();
    final password = passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      setState(() {
        errorMessage = 'Please enter email and password';
      });
      return;
    }

    setState(() {
      isLoading = true;
      errorMessage = '';
      statusMessage = '';
    });

    Timer? coldStartNotice;
    if (ApiConfig.isRemoteBackend) {
      coldStartNotice = Timer(const Duration(seconds: 6), () {
        if (mounted && isLoading) {
          setState(() {
            statusMessage =
                'Waking up backend server... this may take up to a minute.';
          });
        }
      });
    }

    try {
      final response = await http
          .post(
            ApiConfig.uri('/api/login'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'email': email, 'password': password}),
          )
          .timeout(ApiConfig.requestTimeout);

      if (!mounted) return;

      final data = ApiConfig.decodeJsonMap(response.body);

      if (response.statusCode == 200 &&
          data != null &&
          data['token'] is String &&
          (data['token'] as String).isNotEmpty) {
        if (data['role'] != widget.role) {
          try {
            await http
                .post(
                  ApiConfig.uri('/api/logout'),
                  headers: {'Authorization': 'Bearer ${data['token']}'},
                )
                .timeout(const Duration(seconds: 10));
          } catch (_) {}

          if (!mounted) return;

          setState(() {
            errorMessage = 'This account cannot access this portal';
          });
          return;
        }

        AuthSession.saveSession(data);
        passwordController.clear();

        widget.onLoginSuccess(data);
      } else {
        setState(() {
          errorMessage = ApiConfig.extractErrorMessage(
            response,
            'Login failed',
          );
        });
      }
    } on TimeoutException {
      if (!mounted) return;

      setState(() {
        errorMessage =
            'Server request timed out while starting up. Please try again.';
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        errorMessage = 'Unable to connect to server. Please try again.';
      });
    } finally {
      coldStartNotice?.cancel();
      if (mounted) {
        setState(() {
          isLoading = false;
          statusMessage = '';
        });
      }
    }
  }

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = widget.role == 'admin';

    return Scaffold(
      backgroundColor: const Color(0xFFF1F7F8),
      appBar: AppBar(
        title: const Text('CareFlow AI'),
        backgroundColor: const Color(0xFF087F8C),
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              elevation: 5,
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isAdmin ? Icons.admin_panel_settings : Icons.person,
                      size: 70,
                      color: const Color(0xFF087F8C),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      isAdmin ? 'Hospital Admin Login' : 'Patient Login',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Welcome to CareFlow AI',
                      style: TextStyle(color: Colors.grey),
                    ),
                    const SizedBox(height: 28),
                    TextField(
                      controller: emailController,
                      enabled: !isLoading,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Email address',
                        prefixIcon: Icon(Icons.email),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: passwordController,
                      enabled: !isLoading,
                      obscureText: hidePassword,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) {
                        if (!isLoading) login();
                      },
                      decoration: InputDecoration(
                        labelText: 'Password',
                        prefixIcon: const Icon(Icons.lock),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          icon: Icon(
                            hidePassword
                                ? Icons.visibility
                                : Icons.visibility_off,
                          ),
                          onPressed: () {
                            setState(() {
                              hidePassword = !hidePassword;
                            });
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (statusMessage.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          statusMessage,
                          style: const TextStyle(color: Color(0xFF087F8C)),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    if (errorMessage.isNotEmpty)
                      Text(
                        errorMessage,
                        style: const TextStyle(color: Colors.red),
                        textAlign: TextAlign.center,
                      ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        onPressed: isLoading ? null : login,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF087F8C),
                          foregroundColor: Colors.white,
                        ),
                        child: isLoading
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text(
                                'Login',
                                style: TextStyle(fontSize: 17),
                              ),
                      ),
                    ),
                    if (widget.role == 'patient') ...[
                      const SizedBox(height: 16),

                      TextButton(
                        onPressed: isLoading
                            ? null
                            : () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => const RegisterPage(),
                                  ),
                                );
                              },
                        child: const Text('Create New Account'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
