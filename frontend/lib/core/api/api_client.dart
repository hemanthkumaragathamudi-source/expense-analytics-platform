import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../storage/token_storage.dart';

class ApiTimeoutException extends TimeoutException {
  static const String defaultMessage =
      'The server took too long to respond (it may be waking up). Please wait a moment and try again.';

  ApiTimeoutException([
    String super.message = defaultMessage,
    super.duration,
  ]);

  @override
  String toString() => message ?? defaultMessage;
}

class ApiClient {
  final http.Client _client;
  final TokenStorage _tokenStorage;
  final String baseUrl;
  final Duration timeout;
  final bool enforceHttps;

  ApiClient({
    http.Client? client,
    TokenStorage? tokenStorage,
    this.baseUrl = const String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: 'http://10.0.2.2:8000',
    ),
    this.timeout = const Duration(seconds: 65),
    bool? enforceHttps,
  })  : _client = client ?? http.Client(),
        _tokenStorage = tokenStorage ?? TokenStorage(),
        enforceHttps = enforceHttps ?? kReleaseMode {
    validateBaseUrl(baseUrl, requireHttps: this.enforceHttps);
  }

  static void validateBaseUrl(String rawUrl, {bool requireHttps = false}) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(rawUrl, 'baseUrl', 'API_BASE_URL cannot be empty.');
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw ArgumentError.value(rawUrl, 'baseUrl', 'API_BASE_URL must be a valid URL.');
    }
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') {
      throw ArgumentError.value(
        rawUrl,
        'baseUrl',
        'API_BASE_URL must use http or https.',
      );
    }
    if (requireHttps && scheme != 'https') {
      throw StateError(
        'Staging and production release builds require HTTPS API_BASE_URL (got "$rawUrl").',
      );
    }
  }

  Future<Map<String, String>> _getHeaders() async {
    final token = await _tokenStorage.getToken();
    final headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (token != null) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  Future<http.Response> _sendWithTimeout(
    Future<http.Response> Function() send,
  ) async {
    try {
      return await send().timeout(timeout);
    } on TimeoutException {
      throw ApiTimeoutException(ApiTimeoutException.defaultMessage, timeout);
    }
  }

  Future<http.Response> get(String endpoint) async {
    final headers = await _getHeaders();
    return _sendWithTimeout(
      () => _client.get(Uri.parse('$baseUrl$endpoint'), headers: headers),
    );
  }

  Future<http.Response> post(String endpoint, {Map<String, dynamic>? body}) async {
    final headers = await _getHeaders();
    return _sendWithTimeout(
      () => _client.post(
        Uri.parse('$baseUrl$endpoint'),
        headers: headers,
        body: body != null ? jsonEncode(body) : null,
      ),
    );
  }

  Future<http.Response> postForm(String endpoint, {required Map<String, String> body}) async {
    final headers = await _getHeaders();
    headers['Content-Type'] = 'application/x-www-form-urlencoded';

    return _sendWithTimeout(
      () => _client.post(
        Uri.parse('$baseUrl$endpoint'),
        headers: headers,
        body: body,
      ),
    );
  }

  Future<http.Response> put(String endpoint, {Map<String, dynamic>? body}) async {
    final headers = await _getHeaders();
    return _sendWithTimeout(
      () => _client.put(
        Uri.parse('$baseUrl$endpoint'),
        headers: headers,
        body: body != null ? jsonEncode(body) : null,
      ),
    );
  }

  Future<http.Response> patch(String endpoint, {Map<String, dynamic>? body}) async {
    final headers = await _getHeaders();
    return _sendWithTimeout(
      () => _client.patch(
        Uri.parse('$baseUrl$endpoint'),
        headers: headers,
        body: body != null ? jsonEncode(body) : null,
      ),
    );
  }

  Future<http.Response> delete(String endpoint) async {
    final headers = await _getHeaders();
    return _sendWithTimeout(
      () => _client.delete(Uri.parse('$baseUrl$endpoint'), headers: headers),
    );
  }
}
