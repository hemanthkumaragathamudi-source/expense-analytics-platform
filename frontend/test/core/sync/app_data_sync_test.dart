import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:etracker/core/sync/app_data_sync.dart';
import 'package:etracker/features/analytics/repositories/analytics_repository.dart';
import 'package:etracker/features/analytics/states/analytics_state.dart';
import 'package:etracker/features/budgets/models/budget.dart';
import 'package:etracker/features/budgets/repositories/budgets_repository.dart';
import 'package:etracker/features/budgets/states/budgets_state.dart';
import 'package:etracker/features/categories/categories_state.dart';
import 'package:etracker/features/categories/models/category.dart' as cat_feature;
import 'package:etracker/features/categories/repositories/categories_repository.dart' as cat_feature_repo;
import 'package:etracker/features/historical_import/models/historical_import_result.dart';
import 'package:etracker/features/historical_import/repositories/historical_import_repository.dart';
import 'package:etracker/features/historical_import/states/historical_import_state.dart';
import 'package:etracker/features/home/home_repository.dart';
import 'package:etracker/features/home/home_state.dart';
import 'package:etracker/features/home/models/dashboard.dart';
import 'package:etracker/features/transactions/models/category.dart' as tx_cat;
import 'package:etracker/features/transactions/models/transaction.dart';
import 'package:etracker/features/transactions/repositories/categories_repository.dart' as tx_cat_repo;
import 'package:etracker/features/transactions/repositories/payment_methods_repository.dart';
import 'package:etracker/features/transactions/repositories/transactions_repository.dart';
import 'package:etracker/features/transactions/states/transaction_form_state.dart';
import 'package:etracker/features/transactions/states/transactions_state.dart';

class MockHomeRepo extends Mock implements HomeRepository {}
class MockAnalyticsRepo extends Mock implements AnalyticsRepository {}
class MockBudgetsRepo extends Mock implements BudgetsRepository {}
class MockTransactionsRepo extends Mock implements TransactionsRepository {}
class MockTxCategoriesRepo extends Mock implements tx_cat_repo.CategoriesRepository {}
class MockCatFeatureRepo extends Mock implements cat_feature_repo.CategoriesRepository {}
class MockPaymentMethodsRepo extends Mock implements PaymentMethodsRepository {}
class MockHistoricalImportRepo extends Mock implements HistoricalImportRepository {}

void main() {
  DashboardResponse emptyDashboard() => DashboardResponse(
        month: 11,
        year: 2024,
        summary: DashboardSummary(income: 0, expenses: 0, balance: 0, transactionCount: 0),
        spendingByCategory: [],
        budget: DashboardBudget(
          totalBudget: 0,
          totalExpenses: 0,
          remaining: 0,
          percentageUsed: 0,
          isOverBudget: false,
        ),
        recentTransactions: [],
        insight: DashboardInsight(type: 'none', title: null, description: null),
      );

  test('transaction, budget, category, and import mutations trigger lazy tab refreshes without duplicates', () async {
    final sync = AppDataSync();
    sync.initActiveTab(1); // User is currently on Transactions tab

    final homeRepo = MockHomeRepo();
    final budgetsHomeRepo = MockHomeRepo();
    final analyticsRepo = MockAnalyticsRepo();
    final budgetsRepo = MockBudgetsRepo();
    final txRepo = MockTransactionsRepo();
    final txCatRepo = MockTxCategoriesRepo();
    final budgetsCatRepo = MockTxCategoriesRepo();
    final catFeatureRepo = MockCatFeatureRepo();
    final pmRepo = MockPaymentMethodsRepo();
    final importRepo = MockHistoricalImportRepo();

    when(() => homeRepo.getDashboard(month: any(named: 'month'), year: any(named: 'year')))
        .thenAnswer((_) async => emptyDashboard());
    when(() => budgetsHomeRepo.getDashboard(month: any(named: 'month'), year: any(named: 'year')))
        .thenAnswer((_) async => emptyDashboard());
    when(() => analyticsRepo.getAnalyticsData(month: any(named: 'month'), year: any(named: 'year')))
        .thenAnswer((_) async => emptyDashboard());
    when(() => budgetsRepo.getBudgets()).thenAnswer((_) async => []);
    when(() => budgetsRepo.createBudget(
          categoryId: any(named: 'categoryId'),
          amount: any(named: 'amount'),
          month: any(named: 'month'),
          year: any(named: 'year'),
        )).thenAnswer(
      (_) async => Budget(id: 1, userId: 1, categoryId: 1, amount: 200, month: 11, year: 2024),
    );
    when(() => txRepo.getTransactions(
          startDate: any(named: 'startDate'),
          endDate: any(named: 'endDate'),
          transactionType: any(named: 'transactionType'),
          categoryId: any(named: 'categoryId'),
        )).thenAnswer((_) async => []);
    when(() => txRepo.createTransaction(
          userId: any(named: 'userId'),
          date: any(named: 'date'),
          categoryId: any(named: 'categoryId'),
          amount: any(named: 'amount'),
          transactionType: any(named: 'transactionType'),
          description: any(named: 'description'),
          paymentMethodId: any(named: 'paymentMethodId'),
          notes: any(named: 'notes'),
        )).thenAnswer(
      (_) async => Transaction(
        id: 1,
        userId: 1,
        date: DateTime(2024, 11, 1),
        categoryId: 1,
        amount: 25,
        transactionType: 'EXPENSE',
        createdAt: DateTime(2024, 11, 1),
        updatedAt: DateTime(2024, 11, 1),
      ),
    );
    when(() => txCatRepo.getCategories()).thenAnswer(
      (_) async => [tx_cat.Category(id: 1, name: 'Food', type: 'EXPENSE', createdAt: DateTime(2024, 1, 1))],
    );
    when(() => budgetsCatRepo.getCategories()).thenAnswer(
      (_) async => [tx_cat.Category(id: 1, name: 'Food', type: 'EXPENSE', createdAt: DateTime(2024, 1, 1))],
    );
    when(() => pmRepo.getPaymentMethods()).thenAnswer((_) async => []);
    when(() => catFeatureRepo.getCategories()).thenAnswer((_) async => []);
    when(() => catFeatureRepo.createCategory(any(), any())).thenAnswer(
      (_) async => cat_feature.Category(
        id: 2,
        name: 'Utilities',
        type: 'EXPENSE',
        createdAt: DateTime(2024, 1, 1),
      ),
    );

    final homeState = HomeState(repository: homeRepo, dataSync: sync);
    final txState = TransactionsState(
      transactionsRepository: txRepo,
      categoriesRepository: txCatRepo,
      paymentMethodsRepository: pmRepo,
      dataSync: sync,
    );
    final budgetsState = BudgetsState(
      repository: budgetsRepo,
      categoriesRepository: budgetsCatRepo,
      homeRepository: budgetsHomeRepo,
      dataSync: sync,
    );
    final analyticsState = AnalyticsState(repository: analyticsRepo, dataSync: sync);
    final categoriesState = CategoriesState(repository: catFeatureRepo, dataSync: sync);
    final importState = HistoricalImportState(repository: importRepo, dataSync: sync);

    addTearDown(() {
      homeState.dispose();
      txState.dispose();
      budgetsState.dispose();
      analyticsState.dispose();
      categoriesState.dispose();
      importState.dispose();
    });

    // Initial load for each tab
    await homeState.loadDashboard();
    await txState.loadData();
    await budgetsState.loadData();
    await analyticsState.loadData();

    clearInteractions(homeRepo);
    clearInteractions(txRepo);
    clearInteractions(txCatRepo);
    clearInteractions(budgetsRepo);
    clearInteractions(analyticsRepo);

    // 1. Create a transaction while on Transactions tab (activeTab = 1)
    final formState = TransactionFormState(
      userId: 1,
      transactionsRepository: txRepo,
      categoriesRepository: txCatRepo,
      paymentMethodsRepository: pmRepo,
      dataSync: sync,
    );
    formState.setCategoryId(1);
    formState.setAmount(25);
    expect(await formState.save(), isTrue);
    formState.dispose();

    // Inactive tabs must NOT eagerly call API before being activated
    verifyNever(() => homeRepo.getDashboard(month: any(named: 'month'), year: any(named: 'year')));
    verifyNever(() => analyticsRepo.getAnalyticsData(month: any(named: 'month'), year: any(named: 'year')));
    verifyNever(() => budgetsRepo.getBudgets());

    // Switching to Home (tab 0) triggers single lazy reload; switching back does not duplicate
    sync.setActiveTab(0);
    await Future<void>.delayed(Duration.zero);
    verify(() => homeRepo.getDashboard(month: any(named: 'month'), year: any(named: 'year'))).called(1);

    sync.setActiveTab(0);
    await Future<void>.delayed(Duration.zero);
    verifyNever(() => homeRepo.getDashboard(month: any(named: 'month'), year: any(named: 'year')));

    // Switching to Budgets (tab 2) triggers single lazy reload
    sync.setActiveTab(2);
    await Future<void>.delayed(Duration.zero);
    verify(() => budgetsRepo.getBudgets()).called(1);

    // 2. Failed budget mutation does NOT trigger sync refresh
    when(() => budgetsRepo.createBudget(
          categoryId: any(named: 'categoryId'),
          amount: any(named: 'amount'),
          month: any(named: 'month'),
          year: any(named: 'year'),
        )).thenThrow(Exception('Duplicate budget'));
    expect(await budgetsState.addBudget(categoryId: 1, amount: 100, month: 11, year: 2024), isFalse);
    sync.setActiveTab(3);
    await Future<void>.delayed(Duration.zero);
    // Analytics refreshes only from earlier transaction change, NOT an extra time
    verify(() => analyticsRepo.getAnalyticsData(month: any(named: 'month'), year: any(named: 'year'))).called(1);

    // 3. Category mutation marks Transactions + its category cache dirty
    await categoriesState.addCategory('Utilities', 'EXPENSE');
    sync.setActiveTab(1);
    await Future<void>.delayed(Duration.zero);
    verify(() => txCatRepo.getCategories()).called(1);
    verify(() => txRepo.getTransactions(
          startDate: any(named: 'startDate'),
          endDate: any(named: 'endDate'),
          transactionType: any(named: 'transactionType'),
          categoryId: any(named: 'categoryId'),
        )).called(1);

    // 4. Historical Data Import creation marks all 4 tabs dirty
    await importState.processRawJson(jsonEncode({
      'categories': [{'name': 'Travel', 'type': 'EXPENSE'}],
    }));
    when(() => importRepo.importData(any())).thenAnswer(
      (_) async => HistoricalImportResult.fromJson({
        'success': true,
        'message': 'Imported',
        'categories': {'processed': 1, 'created': 1, 'skipped': 0},
        'budgets': {'processed': 0, 'created': 0, 'skipped': 0},
        'transactions': {'processed': 0, 'created': 0, 'skipped': 0},
        'warnings': [],
      }),
    );
    expect(await importState.confirmAndImport(), isTrue);

    sync.setActiveTab(0);
    await Future<void>.delayed(Duration.zero);
    verify(() => homeRepo.getDashboard(month: any(named: 'month'), year: any(named: 'year'))).called(1);
  });

  test('sync handles refresh errors gracefully without crashing', () async {
    final sync = AppDataSync();
    final homeRepo = MockHomeRepo();
    when(() => homeRepo.getDashboard(month: any(named: 'month'), year: any(named: 'year')))
        .thenThrow(Exception('Network offline'));

    final homeState = HomeState(repository: homeRepo, dataSync: sync);
    addTearDown(homeState.dispose);

    sync.notifyTransactionsChanged();
    await Future<void>.delayed(Duration.zero);

    expect(homeState.error, contains('Network offline'));
    expect(homeState.isLoading, isFalse);
  });
}
