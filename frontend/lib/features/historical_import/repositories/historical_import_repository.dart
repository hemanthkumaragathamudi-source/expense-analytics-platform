import 'dart:convert';
import '../../../core/api/api_client.dart';
import '../models/historical_import_result.dart';

class HistoricalImportException implements Exception {
  final String message;
  final int? statusCode;

  HistoricalImportException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class HistoricalImportRepository {
  final ApiClient _apiClient;

  HistoricalImportRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  Future<HistoricalImportResult> importData(Map<String, dynamic> payload) async {
    try {
      final response = await _apiClient.post(
        '/api/historical-data/import',
        body: payload,
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final Map<String, dynamic> data = jsonDecode(response.body);
        return HistoricalImportResult.fromJson(data);
      }

      String errorMessage = 'Import failed (HTTP ${response.statusCode})';
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          if (decoded['detail'] != null) {
            final detail = decoded['detail'];
            if (detail is String) {
              errorMessage = detail;
            } else if (detail is List) {
              final lines = detail.map((e) {
                if (e is Map && e['msg'] != null) {
                  final loc = e['loc'] is List ? (e['loc'] as List).join('.') : '';
                  return loc.isNotEmpty ? '$loc: ${e['msg']}' : e['msg'].toString();
                }
                return e.toString();
              }).toList();
              errorMessage = lines.join('\n');
            }
          } else if (decoded['message'] != null) {
            errorMessage = decoded['message'].toString();
          }
        }
      } catch (_) {
        if (response.body.isNotEmpty) {
          errorMessage = response.body;
        }
      }

      throw HistoricalImportException(errorMessage, statusCode: response.statusCode);
    } catch (e) {
      if (e is HistoricalImportException) {
        rethrow;
      }
      throw HistoricalImportException(
        'Unable to connect to the server: ${e.toString()}',
      );
    }
  }
}

