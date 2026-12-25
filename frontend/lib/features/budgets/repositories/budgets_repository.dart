import 'dart:convert';
import '../../../core/api/api_client.dart';
import '../models/budget.dart';

class BudgetsRepository {
  final ApiClient _apiClient;

  BudgetsRepository({ApiClient? apiClient}) : _apiClient = apiClient ?? ApiClient();

  Future<List<Budget>> getBudgets() async {
    final response = await _apiClient.get('/api/budgets/');

    if (response.statusCode == 200) {
      final List<dynamic> jsonList = jsonDecode(response.body);
      return jsonList.map((json) => Budget.fromJson(json)).toList();
    } else {
      throw Exception('Failed to load budgets: ${response.statusCode}');
    }
  }

  String _parseError(String body, String fallback) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic> && decoded['detail'] != null) {
        final detail = decoded['detail'];
        if (detail is String && detail.isNotEmpty) {
          return detail;
        }
        if (detail is List && detail.isNotEmpty) {
          return detail.first['msg']?.toString() ?? fallback;
        }
      }
    } catch (_) {}
    return fallback;
  }

  Future<Budget> createBudget({
    required int categoryId,
    required double amount,
    required int month,
    required int year,
  }) {
    return _postCreateBudget(
      categoryId: categoryId,
      amount: amount,
      month: month,
      year: year,
    );
  }

  Future<Budget> createBudgetWithCurrency({
    required int categoryId,
    required double amount,
    required String currency,
    required int month,
    required int year,
  }) {
    return _postCreateBudget(
      categoryId: categoryId,
      amount: amount,
      currency: currency,
      month: month,
      year: year,
    );
  }

  Future<Budget> _postCreateBudget({
    required int categoryId,
    required double amount,
    String? currency,
    required int month,
    required int year,
  }) async {
    final body = <String, dynamic>{
      'category_id': categoryId,
      'amount': amount,
      'month': month,
      'year': year,
    };
    if (currency != null) {
      body['currency'] = currency;
    }
    final response = await _apiClient.post('/api/budgets/', body: body);

    if (response.statusCode == 201) {
      return Budget.fromJson(jsonDecode(response.body));
    } else {
      throw Exception(_parseError(response.body, 'Failed to create budget: ${response.statusCode}'));
    }
  }

  Future<Budget> updateBudget(
    int id, {
    int? categoryId,
    double? amount,
    int? month,
    int? year,
  }) {
    return _putUpdateBudget(
      id,
      categoryId: categoryId,
      amount: amount,
      month: month,
      year: year,
    );
  }

  Future<Budget> updateBudgetWithCurrency(
    int id, {
    int? categoryId,
    double? amount,
    String? currency,
    int? month,
    int? year,
  }) {
    return _putUpdateBudget(
      id,
      categoryId: categoryId,
      amount: amount,
      currency: currency,
      month: month,
      year: year,
    );
  }

  Future<Budget> _putUpdateBudget(
    int id, {
    int? categoryId,
    double? amount,
    String? currency,
    int? month,
    int? year,
  }) async {
    final body = <String, dynamic>{};
    if (categoryId != null) body['category_id'] = categoryId;
    if (amount != null) body['amount'] = amount;
    if (currency != null) body['currency'] = currency;
    if (month != null) body['month'] = month;
    if (year != null) body['year'] = year;

    final response = await _apiClient.put('/api/budgets/$id', body: body);

    if (response.statusCode == 200) {
      return Budget.fromJson(jsonDecode(response.body));
    } else {
      throw Exception(_parseError(response.body, 'Failed to update budget: ${response.statusCode}'));
    }
  }

  Future<void> deleteBudget(int id) async {
    final response = await _apiClient.delete('/api/budgets/$id');

    if (response.statusCode != 204) {
      throw Exception(_parseError(response.body, 'Failed to delete budget: ${response.statusCode}'));
    }
  }
}
