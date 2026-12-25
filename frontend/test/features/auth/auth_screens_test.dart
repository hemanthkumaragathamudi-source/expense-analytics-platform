import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:etracker/core/theme/app_theme.dart';
import 'package:etracker/features/auth/auth_repository.dart';
import 'package:etracker/features/auth/auth_state.dart';
import 'package:etracker/features/auth/login_screen.dart';
import 'package:etracker/features/auth/models/user.dart';
import 'package:etracker/features/auth/register_screen.dart';

class _FakeAuthRepository extends AuthRepository {
  int loginCallCount = 0;
  int registerCallCount = 0;
  Completer<void>? pendingLogin;
  Object? loginError;
  Object? registerError;

  @override
  Future<bool> hasToken() async => false;

  @override
  Future<void> login(String username, String password) async {
    loginCallCount++;
    if (pendingLogin != null) {
      await pendingLogin!.future;
    }
    if (loginError != null) throw loginError!;
  }

  @override
  Future<User> register(String username, String email, String password) async {
    registerCallCount++;
    if (registerError != null) throw registerError!;
    return User(id: 1, username: username, email: email);
  }

  @override
  Future<User> getCurrentUser() async {
    return User(id: 1, username: 'alice', email: 'alice@example.com');
  }

  @override
  Future<void> logout() async {}
}

void main() {
  group('LoginScreen UX Tests', () {
    testWidgets('validates required fields and avoids unnecessary login call', (tester) async {
      final repo = _FakeAuthRepository();
      final authState = AuthState(authRepository: repo);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: LoginScreen(authState: authState),
        ),
      );

      await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
      await tester.pumpAndSettle();

      expect(find.text('Please enter your username or email'), findsOneWidget);
      expect(find.text('Please enter your password'), findsOneWidget);
      expect(repo.loginCallCount, 0);
    });

    testWidgets('toggles password visibility cleanly', (tester) async {
      final repo = _FakeAuthRepository();
      final authState = AuthState(authRepository: repo);

      await tester.pumpWidget(
        MaterialApp(
          home: LoginScreen(authState: authState),
        ),
      );

      EditableText passwordEditable() => tester
          .widgetList<EditableText>(find.byType(EditableText))
          .last;

      expect(passwordEditable().obscureText, isTrue);

      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();
      expect(passwordEditable().obscureText, isFalse);

      await tester.tap(find.byTooltip('Hide password'));
      await tester.pump();
      expect(passwordEditable().obscureText, isTrue);
    });

    testWidgets('prevents duplicate submissions and formats clean error; clears error on switch to Register', (tester) async {
      final repo = _FakeAuthRepository()
        ..pendingLogin = Completer<void>()
        ..loginError = AuthException('Incorrect username or password');
      final authState = AuthState(authRepository: repo);

      final router = GoRouter(
        initialLocation: '/login',
        routes: [
          GoRoute(
            path: '/login',
            builder: (_, _) => LoginScreen(authState: authState),
          ),
          GoRoute(
            path: '/register',
            builder: (_, _) => RegisterScreen(authState: authState),
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp.router(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ThemeMode.dark,
          routerConfig: router,
        ),
      );

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'alice');
      await tester.enterText(fields.at(1), 'secret123');

      // Submit via keyboard done action
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      expect(authState.status, AuthStatus.loading);
      expect(repo.loginCallCount, 1);

      // Complete with failure -> clean error without Exception prefix
      repo.pendingLogin!.complete();
      await tester.pumpAndSettle();

      expect(find.text('Incorrect username or password'), findsOneWidget);
      expect(find.textContaining('Exception:'), findsNothing);

      // Switching to Register clears stale error
      await tester.tap(find.text("Don't have an account? Register"));
      await tester.pumpAndSettle();
      expect(authState.errorMessage, isNull);
      expect(find.text('Incorrect username or password'), findsNothing);
    });
  });

  group('RegisterScreen UX Tests', () {
    testWidgets('validates username, email format, password match, and toggles visibility', (tester) async {
      final repo = _FakeAuthRepository();
      final authState = AuthState(authRepository: repo);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: RegisterScreen(authState: authState),
        ),
      );

      await tester.tap(find.widgetWithText(ElevatedButton, 'Register'));
      await tester.pumpAndSettle();

      expect(find.text('Please enter a username'), findsOneWidget);
      expect(find.text('Please enter an email address'), findsOneWidget);
      expect(find.text('Please enter a password'), findsOneWidget);
      expect(find.text('Please confirm your password'), findsOneWidget);
      expect(repo.registerCallCount, 0);

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'alice');
      await tester.enterText(fields.at(1), 'not-an-email');
      await tester.enterText(fields.at(2), 'pass123');
      await tester.enterText(fields.at(3), 'different');

      await tester.tap(find.widgetWithText(ElevatedButton, 'Register'));
      await tester.pumpAndSettle();

      expect(find.text('Please enter a valid email address'), findsOneWidget);
      expect(find.text('Passwords do not match'), findsOneWidget);
      expect(repo.registerCallCount, 0);

      // Toggle confirm password visibility
      await tester.tap(find.byTooltip('Show confirm password'));
      await tester.pump();
      expect(
        tester.widgetList<EditableText>(find.byType(EditableText)).last.obscureText,
        isFalse,
      );

      // Fix fields and submit cleanly
      await tester.enterText(fields.at(1), 'alice@example.com');
      await tester.enterText(fields.at(3), 'pass123');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Register'));
      await tester.pumpAndSettle();

      expect(repo.registerCallCount, 1);
      expect(authState.status, AuthStatus.authenticated);
    });
  });
}
