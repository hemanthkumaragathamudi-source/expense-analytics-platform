import 'dart:convert';
import 'package:intl/intl.dart';
import '../../../core/api/api_client.dart';
import '../models/exchange_rate.dart';

class ExchangeRatesRepository {
  final ApiClient _apiClient;

  ExchangeRatesRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  String _extractErrorDetail(String body, String fallback) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic> && decoded['detail'] != null) {
        return decoded['detail'].toString();
      }
    } catch (_) {}
    return fallback;
  }

  Future<List<ExchangeRateRecord>> getRates({
    String? baseCurrency,
    String? quoteCurrency,
  }) async {
    final params = <String, String>{};
    if (baseCurrency != null && baseCurrency.isNotEmpty) {
      params['base_currency'] = baseCurrency;
    }
    if (quoteCurrency != null && quoteCurrency.isNotEmpty) {
      params['quote_currency'] = quoteCurrency;
    }
    final query = params.isEmpty
        ? ''
        : '?${params.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&')}';
    final response = await _apiClient.get('/api/exchange-rates/$query');

    if (response.statusCode == 200) {
      final List<dynamic> decoded = jsonDecode(response.body) as List<dynamic>;
      return decoded
          .map((item) => ExchangeRateRecord.fromJson(item as Map<String, dynamic>))
          .toList();
    }
    throw Exception(
      _extractErrorDetail(
        response.body,
        'Failed to load exchange rates (${response.statusCode})',
      ),
    );
  }

  Future<List<ExchangeRateRecord>> syncRates({
    String baseCurrency = 'INR',
    List<String>? targetCurrencies,
  }) async {
    final payload = <String, dynamic>{
      'base_currency': baseCurrency,
      if (targetCurrencies != null && targetCurrencies.isNotEmpty)
        'target_currencies': targetCurrencies,
    };
    final response = await _apiClient.post(
      '/api/exchange-rates/sync',
      body: payload,
    );

    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final ratesList = decoded['rates'] as List<dynamic>? ?? const [];
      return ratesList
          .map((item) => ExchangeRateRecord.fromJson(item as Map<String, dynamic>))
          .toList();
    }
    throw Exception(
      _extractErrorDetail(
        response.body,
        'Failed to sync exchange rates (${response.statusCode})',
      ),
    );
  }

  Future<ExchangeRateRecord> upsertManualRate({
    required String baseCurrency,
    required String quoteCurrency,
    required double rate,
    required DateTime rateDate,
  }) async {
    final formattedDate = DateFormat('yyyy-MM-dd').format(rateDate);
    final response = await _apiClient.post(
      '/api/exchange-rates/manual',
      body: {
        'base_currency': baseCurrency,
        'quote_currency': quoteCurrency,
        'rate': rate,
        'rate_date': formattedDate,
      },
    );

    if (response.statusCode == 201 || response.statusCode == 200) {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      return ExchangeRateRecord.fromJson(decoded);
    }
    throw Exception(
      _extractErrorDetail(
        response.body,
        'Failed to save manual exchange rate (${response.statusCode})',
      ),
    );
  }
}
