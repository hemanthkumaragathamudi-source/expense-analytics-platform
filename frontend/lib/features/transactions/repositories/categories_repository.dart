import '../../../core/api/api_client.dart';
import '../../categories/repositories/categories_repository.dart' as categories_feature;
import '../models/category.dart';

class CategoriesRepository {
  final categories_feature.CategoriesRepository _sharedRepository;

  CategoriesRepository({ApiClient? apiClient})
      : _sharedRepository = categories_feature.CategoriesRepository(apiClient: apiClient);

  Future<List<Category>> getCategories() async {
    final sharedCategories = await _sharedRepository.getCategories();
    return sharedCategories
        .map(
          (c) => Category(
            id: c.id,
            name: c.name,
            type: c.type,
            userId: c.userId,
            createdAt: c.createdAt,
          ),
        )
        .toList();
  }
}
