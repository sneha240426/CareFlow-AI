import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:frontend/main.dart';
import 'package:frontend/welcome_page.dart';
import 'package:frontend/login_page.dart';
import 'package:frontend/register_page.dart';

void main() {
  testWidgets('CareFlow AI welcome page loads successfully',
      (WidgetTester tester) async {
    await tester.pumpWidget(const CareFlowApp());
    await tester.pumpAndSettle();

    expect(find.byType(CareFlowApp), findsOneWidget);
    expect(find.byType(WelcomePage), findsOneWidget);
    expect(find.byType(LoginPage), findsNothing);
  });

  testWidgets('Patient portal opens login page',
      (WidgetTester tester) async {
    await tester.pumpWidget(const CareFlowApp());
    await tester.pumpAndSettle();

    final welcomePage = tester.widget<WelcomePage>(
      find.byType(WelcomePage),
    );

    welcomePage.onPatientPressed();

    await tester.pumpAndSettle();

    expect(find.byType(LoginPage), findsOneWidget);

    final loginPage = tester.widget<LoginPage>(
      find.byType(LoginPage),
    );

    expect(loginPage.role, 'patient');
  });

  testWidgets('Admin portal opens login page',
      (WidgetTester tester) async {
    await tester.pumpWidget(const CareFlowApp());
    await tester.pumpAndSettle();

    final welcomePage = tester.widget<WelcomePage>(
      find.byType(WelcomePage),
    );

    welcomePage.onAdminPressed();

    await tester.pumpAndSettle();

    expect(find.byType(LoginPage), findsOneWidget);

    final loginPage = tester.widget<LoginPage>(
      find.byType(LoginPage),
    );

    expect(loginPage.role, 'admin');
  });

  testWidgets('Patient login validates empty credentials and opens register',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LoginPage(
          role: 'patient',
          onLoginSuccess: (_) {},
        ),
      ),
    );

    await tester.tap(find.text('Login'));
    await tester.pump();
    expect(find.text('Please enter email and password'), findsOneWidget);

    await tester.tap(find.text('Create New Account'));
    await tester.pumpAndSettle();
    expect(find.byType(RegisterPage), findsOneWidget);
  });
}
