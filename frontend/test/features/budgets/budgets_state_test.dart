import 'package:flutter_test/flutter_test.dart';
import 'package:etracker/features/budgets/states/budgets_state.dart';
import 'package:etracker/features/budgets/repositories/budgets_repository.dart';
import 'package:etracker/features/transactions/repositories/categories_repository.dart';
import 'package:etracker/features/home/home_repository.dart';
import 'package:etracker/features/budgets/models/budget.dart';
import 'package:etracker/features/home/models/dashboard.dart';
import 'package:etracker/features/transactions/models/category.dart';

class MockBudgetsRepository extends BudgetsRepository {
  bool getBudgetsCalled = false;
  List<Budget> budgetsResult = [];
  Exception? getBudgetsError;
  Exception? createError;
  Exception? updateError;
  Exception? deleteError;

  @override
  Future<List<Budget>> getBudgets() async {
    getBudgetsCalled = true;
    if (getBudgetsError != null) throw getBudgetsError!;
    return List.from(budgetsResult);
  }

  @override
  Future<Budget> createBudget({
    required int categoryId,
    required double amount,
    required int month,
    required int year,
  }) async {
    if (createError != null) throw createError!;
    final b = Budget(id: 1, userId: 1, categoryId: categoryId, amount: amount, month: month, year: year);
    budgetsResult.add(b);
    return b;
  }

  @override
  Future<Budget> updateBudget(
    int id, {
    int? categoryId,
    double? amount,
    int? month,
    int? year,
  }) async {
    if (updateError != null) throw updateError!;
    return Budget(
      id: id,
      userId: 1,
      categoryId: categoryId ?? 1,
      amount: amount ?? 100,
      month: month ?? DateTime.now().month,
      year: year ?? DateTime.now().year,
    );
  }

  @override
  Future<void> deleteBudget(int id) async {
    if (deleteError != null) throw deleteError!;
    budgetsResult.removeWhere((b) => b.id == id);
  }
}

class MockCategoriesRepository extends CategoriesRepository {
  bool getCategoriesCalled = false;

  @override
  Future<List<Category>> getCategories() async {
    getCategoriesCalled = true;
    return [];
  }
}

class MockHomeRepository extends HomeRepository {
  bool getDashboardCalled = false;

  @override
  Future<DashboardResponse> getDashboard({required int month, required int year}) async {
    getDashboardCalled = true;
    return DashboardResponse(
      month: month,
      year: year,
      summary: DashboardSummary(income: 0, expenses: 0, balance: 0, transactionCount: 0),
      spendingByCategory: [],
      budget: DashboardBudget(totalBudget: 0, totalExpenses: 0, remaining: 0, percentageUsed: 0, isOverBudget: false),
      recentTransactions: [],
      insight: DashboardInsight(type: 'none', title: null, description: null),
    );
  }
}

void main() {
  group('BudgetsState', () {
    late BudgetsState state;
    late MockBudgetsRepository mockBudgetsRepo;
    late MockCategoriesRepository mockCategoriesRepo;
    late MockHomeRepository mockHomeRepo;

    setUp(() {
      mockBudgetsRepo = MockBudgetsRepository();
      mockCategoriesRepo = MockCategoriesRepository();
      mockHomeRepo = MockHomeRepository();

      state = BudgetsState(
        repository: mockBudgetsRepo,
        categoriesRepository: mockCategoriesRepo,
        homeRepository: mockHomeRepo,
      );
    });

    test('initial values are correct', () {
      expect(state.isLoading, false);
      expect(state.error, null);
      expect(state.budgets.isEmpty, true);
    });

    test('loadData fetches budgets, categories, and dashboard', () async {
      await state.loadData();

      expect(state.isLoading, false);
      expect(state.error, null);
      expect(mockBudgetsRepo.getBudgetsCalled, true);
      expect(mockCategoriesRepo.getCategoriesCalled, true);
      expect(mockHomeRepo.getDashboardCalled, true);
    });

    test('nextMonth and previousMonth work correctly', () async {
      final initialMonth = state.currentMonth;

      // Go back one month
      state.previousMonth();
      expect(state.currentMonth.month, initialMonth.month == 1 ? 12 : initialMonth.month - 1);

      // Go forward one month
      state.nextMonth();
      expect(state.currentMonth.month, initialMonth.month);

      // Cannot go to future month
      state.nextMonth();
      expect(state.currentMonth.month, initialMonth.month);
    });

    test('failed create followed by deleting last budget leaves load error clean for empty state', () async {
      final now = DateTime.now();
      mockBudgetsRepo.budgetsResult = [
        Budget(id: 1, userId: 1, categoryId: 1, amount: 500, month: now.month, year: now.year),
      ];
      await state.loadData();
      expect(state.budgets, hasLength(1));

      mockBudgetsRepo.createError = Exception('A budget for this category, month, and year already exists');
      expect(
        await state.addBudget(categoryId: 1, amount: 500, month: now.month, year: now.year),
        isFalse,
      );
      expect(state.mutationError, 'A budget for this category, month, and year already exists');
      expect(state.error, isNull);

      expect(await state.deleteBudget(1), isTrue);
      expect(state.budgets, isEmpty);
      expect(state.error, isNull);
      expect(state.mutationError, isNull);
    });

    test('failed edit followed by deleting last budget clears stale mutation error', () async {
      final now = DateTime.now();
      mockBudgetsRepo.budgetsResult = [
        Budget(id: 1, userId: 1, categoryId: 1, amount: 500, month: now.month, year: now.year),
      ];
      await state.loadData();

      mockBudgetsRepo.updateError = Exception('Invalid budget amount');
      expect(
        await state.editBudget(1, categoryId: 1, amount: 700, month: now.month, year: now.year),
        isFalse,
      );
      expect(state.mutationError, 'Invalid budget amount');

      expect(await state.deleteBudget(1), isTrue);
      expect(state.budgets, isEmpty);
      expect(state.error, isNull);
      expect(state.mutationError, isNull);
    });

    test('genuine loadData failure preserves clean load error', () async {
      mockBudgetsRepo.getBudgetsError = Exception('Network timeout');
      await state.loadData();

      expect(state.budgets, isEmpty);
      expect(state.error, 'Network timeout');
    });
  });
}
