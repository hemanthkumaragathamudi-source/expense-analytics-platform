import 'dart:convert';
import '../../../core/api/api_client.dart';
import '../models/category.dart';

class CategoriesRepository {
  static const String basePath = '/api/categories';

  final ApiClient _apiClient;

  CategoriesRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  String _extractError(String body, String fallback) {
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

  Future<List<Category>> getCategories() async {
    final response = await _apiClient.get('$basePath/');
    if (response.statusCode == 200) {
      final List<dynamic> data = jsonDecode(response.body);
      return data.map((json) => Category.fromJson(json)).toList();
    } else {
      throw Exception(_extractError(response.body, 'Failed to load categories'));
    }
  }

  Future<Category> createCategory(String name, String type) async {
    final response = await _apiClient.post(
      '$basePath/',
      body: {'name': name, 'type': type},
    );
    if (response.statusCode == 201) {
      return Category.fromJson(jsonDecode(response.body));
    } else {
      throw Exception(_extractError(response.body, 'Failed to create category'));
    }
  }

  Future<Category> updateCategory(int id, String name, String type) async {
    final response = await _apiClient.put(
      '$basePath/$id',
      body: {'name': name, 'type': type},
    );
    if (response.statusCode == 200) {
      return Category.fromJson(jsonDecode(response.body));
    } else {
      throw Exception(_extractError(response.body, 'Failed to update category'));
    }
  }

  Future<void> deleteCategory(int id) async {
    final response = await _apiClient.delete('$basePath/$id');
    if (response.statusCode != 204 && response.statusCode != 200) {
      throw Exception(_extractError(response.body, 'Failed to delete category'));
    }
  }
}
