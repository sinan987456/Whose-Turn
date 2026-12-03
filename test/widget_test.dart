import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sira_kimde/authentication.dart';

void main() {
  testWidgets('registration submits validated email and password', (
    WidgetTester tester,
  ) async {
    String? submittedEmail;
    String? submittedPassword;

    await tester.pumpWidget(
      MaterialApp(
        home: AuthPage(
          onSignIn: (_, _) async {},
          onRegister: (email, password) async {
            submittedEmail = email;
            submittedPassword = password;
          },
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('auth-mode-toggle')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('auth-email')),
      ' user@example.com ',
    );
    await tester.enterText(find.byKey(const Key('auth-password')), 'secure123');
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();

    expect(submittedEmail, 'user@example.com');
    expect(submittedPassword, 'secure123');
  });

  testWidgets('invalid credentials are not submitted', (
    WidgetTester tester,
  ) async {
    var submitted = false;
    await tester.pumpWidget(
      MaterialApp(
        home: AuthPage(
          onSignIn: (_, _) async {
            submitted = true;
          },
          onRegister: (_, _) async {
            submitted = true;
          },
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();

    expect(submitted, isFalse);
    expect(find.text('E-posta adresini girin.'), findsOneWidget);
    expect(find.text('Şifrenizi girin.'), findsOneWidget);
  });

  testWidgets('Firebase authentication errors are shown to the user', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AuthPage(
          onSignIn: (_, _) async {
            throw FirebaseAuthException(code: 'wrong-password');
          },
          onRegister: (_, _) async {},
        ),
      ),
    );
    await tester.enterText(
      find.byKey(const Key('auth-email')),
      'user@example.com',
    );
    await tester.enterText(find.byKey(const Key('auth-password')), 'password');
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();

    expect(find.text('E-posta veya şifre hatalı.'), findsOneWidget);
  });
}
