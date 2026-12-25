import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mocktail/mocktail.dart';
import 'package:etracker/core/api/api_client.dart';
import 'package:etracker/core/storage/token_storage.dart';
import 'package:etracker/features/auth/auth_repository.dart';

class MockApiClient extends Mock implements ApiClient {}

class MockTokenStorage extends Mock implements TokenStorage {}

void main() {
  group('AuthRepository', () {
    late MockApiClient mockApiClient;
    late MockTokenStorage mockTokenStorage;
    late AuthRepository repository;

    setUp(() {
      mockApiClient = MockApiClient();
      mockTokenStorage = MockTokenStorage();
      repository = AuthRepository(
        apiClient: mockApiClient,
        tokenStorage: mockTokenStorage,
      );
    });

    test('login posts form credentials to /api/auth/login and stores access token', () async {
      when(
        () => mockApiClient.postForm(
          '/api/auth/login',
          body: {'username': 'qa_user', 'password': 'secret'},
        ),
      ).thenAnswer(
        (_) async => http.Response(
          jsonEncode({'access_token': 'jwt_token_value', 'token_type': 'bearer'}),
          200,
        ),
      );
      when(() => mockTokenStorage.saveToken('jwt_token_value'))
          .thenAnswer((_) async {});

      await repository.login('qa_user', 'secret');

      verify(
        () => mockApiClient.postForm(
          '/api/auth/login',
          body: {'username': 'qa_user', 'password': 'secret'},
        ),
      ).called(1);
      verify(() => mockTokenStorage.saveToken('jwt_token_value')).called(1);
    });

    test('login throws AuthException with server detail on 401', () async {
      when(
        () => mockApiClient.postForm(
          '/api/auth/login',
          body: {'username': 'qa_user', 'password': 'wrong'},
        ),
      ).thenAnswer(
        (_) async => http.Response(
          jsonEncode({'detail': 'Incorrect username or password'}),
          401,
        ),
      );

      await expectLater(
        repository.login('qa_user', 'wrong'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            'Incorrect username or password',
          ),
        ),
      );
    });

    test('register posts JSON payload to /api/auth/register and returns User', () async {
      when(
        () => mockApiClient.post(
          '/api/auth/register',
          body: {
            'username': 'new_user',
            'email': 'new@example.com',
            'password': 'password123',
          },
        ),
      ).thenAnswer(
        (_) async => http.Response(
          jsonEncode({
            'id': 7,
            'username': 'new_user',
            'email': 'new@example.com',
          }),
          201,
        ),
      );

      final user = await repository.register(
        'new_user',
        'new@example.com',
        'password123',
      );

      verify(
        () => mockApiClient.post(
          '/api/auth/register',
          body: {
            'username': 'new_user',
            'email': 'new@example.com',
            'password': 'password123',
          },
        ),
      ).called(1);
      expect(user.id, 7);
      expect(user.username, 'new_user');
      expect(user.email, 'new@example.com');
    });

    test('getCurrentUser requests /api/auth/me and returns User', () async {
      when(() => mockApiClient.get('/api/auth/me')).thenAnswer(
        (_) async => http.Response(
          jsonEncode({
            'id': 1,
            'username': 'qa_user',
            'email': 'qa_user@example.com',
          }),
          200,
        ),
      );

      final user = await repository.getCurrentUser();

      verify(() => mockApiClient.get('/api/auth/me')).called(1);
      expect(user.id, 1);
      expect(user.username, 'qa_user');
      expect(user.email, 'qa_user@example.com');
    });

    test('getCurrentUser deletes token on 401', () async {
      when(() => mockApiClient.get('/api/auth/me'))
          .thenAnswer((_) async => http.Response('', 401));
      when(() => mockTokenStorage.deleteToken()).thenAnswer((_) async {});

      await expectLater(
        repository.getCurrentUser(),
        throwsA(
          isA<AuthException>().having((e) => e.message, 'message', 'Unauthorized'),
        ),
      );

      verify(() => mockApiClient.get('/api/auth/me')).called(1);
      verify(() => mockTokenStorage.deleteToken()).called(1);
    });

    test('deleteAccount posts untrimmed password and deletes token on 204', () async {
      when(
        () => mockApiClient.post(
          '/api/auth/me/delete',
          body: {'password': '  MyPass!1  '},
        ),
      ).thenAnswer((_) async => http.Response('', 204));
      when(() => mockTokenStorage.deleteToken()).thenAnswer((_) async {});

      await repository.deleteAccount('  MyPass!1  ');

      verify(
        () => mockApiClient.post(
          '/api/auth/me/delete',
          body: {'password': '  MyPass!1  '},
        ),
      ).called(1);
      verify(() => mockTokenStorage.deleteToken()).called(1);
    });

    test('deleteAccount throws AuthException and preserves token on 403', () async {
      when(
        () => mockApiClient.post(
          '/api/auth/me/delete',
          body: {'password': 'wrong'},
        ),
      ).thenAnswer(
        (_) async => http.Response(
          jsonEncode({'detail': 'Incorrect password'}),
          403,
        ),
      );

      await expectLater(
        repository.deleteAccount('wrong'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            'Incorrect password',
          ),
        ),
      );

      verifyNever(() => mockTokenStorage.deleteToken());
    });
  });
}
