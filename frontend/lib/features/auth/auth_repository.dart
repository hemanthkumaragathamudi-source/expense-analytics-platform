import 'dart:convert';
import '../../core/api/api_client.dart';
import '../../core/storage/token_storage.dart';
import 'models/user.dart';

class AuthException implements Exception {
  final String message;
  AuthException(this.message);

  @override
  String toString() => message;
}

class AuthRepository {
  final ApiClient _apiClient;
  final TokenStorage _tokenStorage;

  AuthRepository({
    ApiClient? apiClient,
    TokenStorage? tokenStorage,
  })  : _apiClient = apiClient ?? ApiClient(),
        _tokenStorage = tokenStorage ?? TokenStorage();

  Future<void> login(String username, String password) async {
    final response = await _apiClient.postForm(
      '/api/auth/login',
      body: {
        'username': username,
        'password': password,
      },
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final token = data['access_token'];
      if (token != null) {
        await _tokenStorage.saveToken(token);
      } else {
        throw AuthException('Invalid response format');
      }
    } else {
      final errorData = _parseError(response.body);
      throw AuthException(errorData ?? 'Login failed');
    }
  }

  Future<User> register(String username, String email, String password) {
    return registerWithCurrency(username, email, password);
  }

  Future<User> registerWithCurrency(
    String username,
    String email,
    String password, {
    String? displayCurrency,
  }) async {
    final body = <String, dynamic>{
      'username': username,
      'email': email,
      'password': password,
    };
    if (displayCurrency != null) {
      body['display_currency'] = displayCurrency;
    }

    final response = await _apiClient.post(
      '/api/auth/register',
      body: body,
    );

    if (response.statusCode == 201) {
      final data = jsonDecode(response.body);
      return User.fromJson(data);
    } else {
      final errorData = _parseError(response.body);
      throw AuthException(errorData ?? 'Registration failed');
    }
  }

  Future<User> updateCurrencyPreferences({
    String? displayCurrency,
    String? reportingCurrency,
    bool clearReportingCurrency = false,
  }) async {
    final body = <String, dynamic>{};
    if (displayCurrency != null) {
      body['display_currency'] = displayCurrency;
    }
    if (clearReportingCurrency) {
      body['reporting_currency'] = null;
    } else if (reportingCurrency != null) {
      body['reporting_currency'] = reportingCurrency;
    }

    final response = await _apiClient.patch(
      '/api/auth/me/preferences',
      body: body,
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return User.fromJson(data);
    } else {
      final errorData = _parseError(response.body);
      throw AuthException(errorData ?? 'Failed to update currency preferences');
    }
  }

  Future<User> getCurrentUser() async {
    final response = await _apiClient.get('/api/auth/me');

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return User.fromJson(data);
    } else if (response.statusCode == 401) {
       await _tokenStorage.deleteToken();
       throw AuthException('Unauthorized');
    } else {
      throw AuthException('Failed to fetch user');
    }
  }

  Future<void> logout() async {
    await _tokenStorage.deleteToken();
  }

  Future<void> deleteAccount(String password) async {
    final response = await _apiClient.post(
      '/api/auth/me/delete',
      body: {'password': password},
    );

    if (response.statusCode == 204) {
      await _tokenStorage.deleteToken();
    } else {
      final errorData = _parseError(response.body);
      if (response.statusCode == 401) {
        throw AuthException(errorData ?? 'Session expired. Please log in again.');
      }
      throw AuthException(errorData ?? 'Failed to delete account');
    }
  }

  Future<bool> hasToken() async {
    final token = await _tokenStorage.getToken();
    return token != null && token.isNotEmpty;
  }

  String? _parseError(String body) {
    try {
      final data = jsonDecode(body);
      if (data['detail'] != null) {
        if (data['detail'] is String) {
          return data['detail'];
        }
        // Handle validation errors format
        if (data['detail'] is List && data['detail'].isNotEmpty) {
           return data['detail'][0]['msg']?.toString();
        }
      }
    } catch (_) {}
    return null;
  }
}
