import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mocktail/mocktail.dart';
import 'package:etracker/core/api/api_client.dart';
import 'package:etracker/core/storage/token_storage.dart';

class _MockHttpClient extends Mock implements http.Client {}

class _MockTokenStorage extends Mock implements TokenStorage {}

void main() {
  setUpAll(() {
    registerFallbackValue(Uri.parse('https://example.com'));
  });

  group('ApiClient Security & Reliability', () {
    test('allows default local HTTP URL when enforceHttps is false', () {
      final client = ApiClient(enforceHttps: false);
      expect(client.baseUrl, 'http://10.0.2.2:8000');
    });

    test('enforces HTTPS when enforceHttps is true', () {
      expect(
        () => ApiClient(baseUrl: 'http://staging.example.com', enforceHttps: true),
        throwsStateError,
      );

      final secureClient = ApiClient(
        baseUrl: 'https://staging.example.com',
        enforceHttps: true,
      );
      expect(secureClient.baseUrl, 'https://staging.example.com');
    });

    test('rejects empty or invalid API base URLs', () {
      expect(() => ApiClient(baseUrl: ''), throwsArgumentError);
      expect(() => ApiClient(baseUrl: 'ftp://example.com'), throwsArgumentError);
      expect(() => ApiClient(baseUrl: 'not-a-url'), throwsArgumentError);
    });

    test('defaults request timeout to 65 seconds for server cold starts', () {
      final client = ApiClient(enforceHttps: false);
      expect(client.timeout, const Duration(seconds: 65));
    });

    test('applies request timeout to API calls and throws friendly ApiTimeoutException', () async {
      final httpClient = _MockHttpClient();
      final storage = _MockTokenStorage();
      when(() => storage.getToken()).thenAnswer((_) async => 'jwt_token');
      when(() => httpClient.get(any(), headers: any(named: 'headers'))).thenAnswer(
        (_) async {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          return http.Response('{}', 200);
        },
      );
      when(
        () => httpClient.post(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        return http.Response('{}', 200);
      });

      final client = ApiClient(
        client: httpClient,
        tokenStorage: storage,
        baseUrl: 'https://staging.example.com',
        enforceHttps: true,
        timeout: const Duration(milliseconds: 20),
      );

      for (final future in [
        client.get('/api/health'),
        client.post('/api/auth/register', body: {'username': 'u'}),
      ]) {
        await expectLater(
          future,
          throwsA(
            isA<ApiTimeoutException>()
                .having((e) => e, 'is TimeoutException', isA<TimeoutException>())
                .having(
                  (e) => e.toString(),
                  'toString',
                  ApiTimeoutException.defaultMessage,
                )
                .having(
                  (e) => e.toString(),
                  'no raw Future text',
                  isNot(contains('Future not completed')),
                ),
          ),
        );
      }
    });
  });
}
