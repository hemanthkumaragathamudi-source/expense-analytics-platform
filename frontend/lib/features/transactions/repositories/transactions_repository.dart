import 'dart:convert';
import '../../../core/api/api_client.dart';
import '../models/transaction.dart';
import 'package:intl/intl.dart';

class TransactionsRepository {
  final ApiClient _apiClient;

  TransactionsRepository({ApiClient? apiClient}) : _apiClient = apiClient ?? ApiClient();

  String _parseError(String body, String fallback) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic> && decoded['detail'] != null) {
        final detail = decoded['detail'];
        if (detail is String && detail.isNotEmpty) {
          return detail;
        }
        if (detail is List && detail.isNotEmpty) {
          final first = detail.first;
          if (first is Map && first['msg'] != null) {
            return first['msg'].toString();
          }
          return first.toString();
        }
      }
    } catch (_) {}
    return fallback;
  }

  Future<List<Transaction>> getTransactions({
    int? categoryId,
    String? transactionType,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final queryParams = <String, String>{};
    if (categoryId != null) queryParams['category_id'] = categoryId.toString();
    if (transactionType != null) queryParams['transaction_type'] = transactionType;
    if (startDate != null) queryParams['start_date'] = DateFormat('yyyy-MM-dd').format(startDate);
    if (endDate != null) queryParams['end_date'] = DateFormat('yyyy-MM-dd').format(endDate);

    final uri = Uri(path: '/api/transactions/', queryParameters: queryParams.isNotEmpty ? queryParams : null);
    final response = await _apiClient.get(uri.toString());

    if (response.statusCode == 200) {
      final List<dynamic> jsonList = jsonDecode(response.body);
      return jsonList.map((json) => Transaction.fromJson(json)).toList();
    } else {
      throw Exception(_parseError(response.body, 'Failed to load transactions (${response.statusCode})'));
    }
  }

  Future<Transaction> getTransaction(int id) async {
    final response = await _apiClient.get('/api/transactions/$id');

    if (response.statusCode == 200) {
      final json = jsonDecode(response.body);
      return Transaction.fromJson(json);
    } else {
      throw Exception(_parseError(response.body, 'Failed to load transaction (${response.statusCode})'));
    }
  }

  Future<Transaction> createTransaction({
    required int userId,
    required DateTime date,
    required int categoryId,
    String? description,
    required double amount,
    required String transactionType,
    int? paymentMethodId,
    String? notes,
  }) {
    return _postCreateTransaction(
      userId: userId,
      date: date,
      categoryId: categoryId,
      description: description,
      amount: amount,
      transactionType: transactionType,
      paymentMethodId: paymentMethodId,
      notes: notes,
    );
  }

  Future<Transaction> createTransactionWithCurrency({
    required int userId,
    required DateTime date,
    required int categoryId,
    String? description,
    required double amount,
    required String currency,
    required String transactionType,
    int? paymentMethodId,
    String? notes,
  }) {
    return _postCreateTransaction(
      userId: userId,
      date: date,
      categoryId: categoryId,
      description: description,
      amount: amount,
      currency: currency,
      transactionType: transactionType,
      paymentMethodId: paymentMethodId,
      notes: notes,
    );
  }

  Future<Transaction> _postCreateTransaction({
    required int userId,
    required DateTime date,
    required int categoryId,
    String? description,
    required double amount,
    String? currency,
    required String transactionType,
    int? paymentMethodId,
    String? notes,
  }) async {
    final body = {
      'user_id': userId,
      'date': DateFormat('yyyy-MM-dd').format(date),
      'category_id': categoryId,
      'amount': amount,
      'transaction_type': transactionType,
    };

    if (currency != null) body['currency'] = currency;

    if (description != null && description.isNotEmpty) body['description'] = description;
    if (paymentMethodId != null) body['payment_method_id'] = paymentMethodId;
    if (notes != null && notes.isNotEmpty) body['notes'] = notes;

    final response = await _apiClient.post('/api/transactions/', body: body);

    if (response.statusCode == 201) {
      final json = jsonDecode(response.body);
      return Transaction.fromJson(json);
    } else {
      throw Exception(_parseError(response.body, 'Failed to create transaction (${response.statusCode})'));
    }
  }

  Future<Transaction> updateTransaction(int id, {
    DateTime? date,
    int? categoryId,
    String? description,
    double? amount,
    String? transactionType,
    int? paymentMethodId,
    String? notes,
  }) {
    return _putUpdateTransaction(
      id,
      date: date,
      categoryId: categoryId,
      description: description,
      amount: amount,
      transactionType: transactionType,
      paymentMethodId: paymentMethodId,
      notes: notes,
    );
  }

  Future<Transaction> updateTransactionWithCurrency(int id, {
    DateTime? date,
    int? categoryId,
    String? description,
    double? amount,
    String? currency,
    String? transactionType,
    int? paymentMethodId,
    String? notes,
  }) {
    return _putUpdateTransaction(
      id,
      date: date,
      categoryId: categoryId,
      description: description,
      amount: amount,
      currency: currency,
      transactionType: transactionType,
      paymentMethodId: paymentMethodId,
      notes: notes,
    );
  }

  Future<Transaction> _putUpdateTransaction(int id, {
    DateTime? date,
    int? categoryId,
    String? description,
    double? amount,
    String? currency,
    String? transactionType,
    int? paymentMethodId,
    String? notes,
  }) async {
    final body = <String, dynamic>{};
    if (date != null) body['date'] = DateFormat('yyyy-MM-dd').format(date);
    if (categoryId != null) body['category_id'] = categoryId;
    if (description != null) body['description'] = description;
    if (amount != null) body['amount'] = amount;
    if (currency != null) body['currency'] = currency;
    if (transactionType != null) body['transaction_type'] = transactionType;
    if (paymentMethodId != null) body['payment_method_id'] = paymentMethodId;
    if (notes != null) body['notes'] = notes;

    final response = await _apiClient.put('/api/transactions/$id', body: body);

    if (response.statusCode == 200) {
      final json = jsonDecode(response.body);
      return Transaction.fromJson(json);
    } else {
      throw Exception(_parseError(response.body, 'Failed to update transaction (${response.statusCode})'));
    }
  }

  Future<void> deleteTransaction(int id) async {
    final response = await _apiClient.delete('/api/transactions/$id');

    if (response.statusCode != 204) {
      throw Exception(_parseError(response.body, 'Failed to delete transaction (${response.statusCode})'));
    }
  }
}
