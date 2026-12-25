import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:etracker/core/api/api_client.dart';
import 'package:etracker/features/auth/auth_state.dart';
import 'package:etracker/features/auth/auth_repository.dart';
import 'package:etracker/features/auth/models/user.dart';

class MockAuthRepository extends AuthRepository {
  bool hasTokenVal = false;
  bool shouldThrowOnUser = false;
  bool loginSuccess = true;
  Object? loginError;
  Object? registerError;
  Object? deleteError;
  String? deletedPassword;
  List<AuthStatus> observedStatusesDuringDelete = [];
  AuthState? authStateRef;

  @override
  Future<bool> hasToken() async => hasTokenVal;

  @override
  Future<User> getCurrentUser() async {
    if (shouldThrowOnUser) throw AuthException('Error');
    return User(id: 1, username: 'testuser', email: 'test@example.com');
  }

  @override
  Future<void> login(String username, String password) async {
    if (loginError != null) throw loginError!;
    if (!loginSuccess) throw AuthException('Invalid login');
  }

  @override
  Future<User> register(String username, String email, String password) async {
    if (registerError != null) throw registerError!;
    return User(id: 1, username: username, email: email);
  }

  @override
  Future<void> logout() async {
    hasTokenVal = false;
  }

  @override
  Future<void> deleteAccount(String password) async {
    if (authStateRef != null) {
      observedStatusesDuringDelete.add(authStateRef!.status);
    }
    if (deleteError != null) throw deleteError!;
    deletedPassword = password;
    hasTokenVal = false;
  }
}

void main() {
  group('AuthState', () {
    late AuthState authState;
    late MockAuthRepository mockRepository;

    setUp(() {
      mockRepository = MockAuthRepository();
      authState = AuthState(authRepository: mockRepository);
    });

    test('initial status is AuthStatus.initial', () {
      expect(authState.status, AuthStatus.initial);
    });

    test('checkAuthentication without token sets unauthenticated', () async {
      mockRepository.hasTokenVal = false;
      await authState.checkAuthentication();
      expect(authState.status, AuthStatus.unauthenticated);
      expect(authState.user, isNull);
    });

    test('checkAuthentication with token sets authenticated', () async {
      mockRepository.hasTokenVal = true;
      await authState.checkAuthentication();
      expect(authState.status, AuthStatus.authenticated);
      expect(authState.user, isNotNull);
      expect(authState.user!.username, 'testuser');
    });

    test('login success sets authenticated', () async {
      mockRepository.loginSuccess = true;
      final result = await authState.login('test', 'password');
      expect(result, isTrue);
      expect(authState.status, AuthStatus.authenticated);
    });

    test('login failure sets unauthenticated and sets error', () async {
      mockRepository.loginSuccess = false;
      final result = await authState.login('test', 'wrong');
      expect(result, isFalse);
      expect(authState.status, AuthStatus.unauthenticated);
      expect(authState.errorMessage, 'Invalid login');
    });

    test('logout sets unauthenticated', () async {
      mockRepository.hasTokenVal = true;
      await authState.checkAuthentication(); // become authenticated

      await authState.logout();
      expect(authState.status, AuthStatus.unauthenticated);
      expect(authState.user, isNull);
    });

    test('login timeout shows friendly cold-start message without raw text', () async {
      mockRepository.loginError = ApiTimeoutException();
      final result = await authState.login('test', 'password');
      expect(result, isFalse);
      expect(authState.status, AuthStatus.unauthenticated);
      expect(authState.errorMessage, ApiTimeoutException.defaultMessage);
      expect(authState.errorMessage, isNot(contains('Future not completed')));
      expect(authState.errorMessage, isNot(contains('TimeoutException:')));
    });

    test('register timeout shows friendly message and login hint even for raw TimeoutException', () async {
      mockRepository.registerError = TimeoutException('Future not completed');
      final result = await authState.register('newuser', 'new@example.com', 'password123');
      expect(result, isFalse);
      expect(authState.status, AuthStatus.unauthenticated);
      expect(
        authState.errorMessage,
        '${ApiTimeoutException.defaultMessage} If your account was already created, try logging in.',
      );
      expect(authState.errorMessage, isNot(contains('Future not completed')));
    });

    test('deleteAccount success transitions authenticated -> unauthenticated without loading flicker', () async {
      mockRepository.hasTokenVal = true;
      mockRepository.authStateRef = authState;
      await authState.checkAuthentication();
      expect(authState.status, AuthStatus.authenticated);

      final error = await authState.deleteAccount('  exact-pass  ');
      expect(error, isNull);
      expect(mockRepository.deletedPassword, '  exact-pass  ');
      expect(mockRepository.observedStatusesDuringDelete, [AuthStatus.authenticated]);
      expect(authState.isDeletingAccount, isFalse);
      expect(authState.status, AuthStatus.unauthenticated);
      expect(authState.user, isNull);
    });

    test('deleteAccount failure keeps user authenticated and returns error string', () async {
      mockRepository.hasTokenVal = true;
      await authState.checkAuthentication();
      mockRepository.deleteError = AuthException('Incorrect password');

      final error = await authState.deleteAccount('wrong');
      expect(error, 'Incorrect password');
      expect(authState.isDeletingAccount, isFalse);
      expect(authState.status, AuthStatus.authenticated);
      expect(authState.user, isNotNull);
    });
  });
}
