import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'auth_session.dart';

class SessionGuard extends StatefulWidget {
  final String requiredRole;
  final Widget child;

  const SessionGuard({
    super.key,
    required this.requiredRole,
    required this.child,
  });

  @override
  State<SessionGuard> createState() =>
      _SessionGuardState();
}

class _SessionGuardState extends State<SessionGuard> {
  Timer? sessionTimer;
  bool redirecting = false;

  bool get hasValidSession {
    return AuthSession.isLoggedIn &&
        AuthSession.role == widget.requiredRole;
  }

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      checkSession();
    });

    sessionTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => checkSession(),
    );
  }

  void checkSession() {
    if (!mounted || redirecting) return;

    if (!hasValidSession) {
      redirecting = true;

      AuthSession.clearSession();

      final messenger = ScaffoldMessenger.of(context);

      Navigator.of(context).popUntil(
        (route) => route.isFirst,
      );

      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Session expired or unauthorized. Please login again.',
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  void dispose() {
    sessionTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!hasValidSession) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    return widget.child;
  }
}