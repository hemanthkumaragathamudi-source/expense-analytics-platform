import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:etracker/features/budgets/budgets_screen.dart';
import 'package:etracker/features/budgets/models/budget.dart';
import 'package:etracker/features/budgets/repositories/budgets_repository.dart';
import 'package:etracker/features/budgets/states/budgets_state.dart';
import 'package:etracker/features/home/home_repository.dart';
import 'package:etracker/features/home/models/dashboard.dart';
import 'package:etracker/features/transactions/models/category.dart';
import 'package:etracker/features/transactions/repositories/categories_repository.dart';

class _MockBudgetsRepository extends Mock implements BudgetsRepository {}
class _MockCategoriesRepository extends Mock implements CategoriesRepository {}
class _MockHomeRepository extends Mock implements HomeRepository {}

void main() {
  testWidgets('BudgetsScreen has Budgets title', (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: BudgetsScreen()));

    expect(find.text('Budgets'), findsOneWidget);
    // Since the initial state sets isLoading to true, it should show a loading indicator.
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('BudgetsScreen shows empty state after failed create/edit and deleting last budget', (WidgetTester tester) async {
    final now = DateTime.now();
    final budgetsRepo = _MockBudgetsRepository();
    final catRepo = _MockCategoriesRepository();
    final homeRepo = _MockHomeRepository();

    when(() => budgetsRepo.getBudgets()).thenAnswer(
      (_) async => [Budget(id: 1, userId: 1, categoryId: 1, amount: 500, month: now.month, year: now.year)],
    );
    when(() => catRepo.getCategories()).thenAnswer(
      (_) async => [Category(id: 1, name: 'Food', type: 'EXPENSE', createdAt: DateTime(2024, 1, 1))],
    );
    when(() => homeRepo.getDashboard(month: any(named: 'month'), year: any(named: 'year'))).thenAnswer(
      (_) async => DashboardResponse(
        month: now.month,
        year: now.year,
        summary: DashboardSummary(income: 0, expenses: 0, balance: 0, transactionCount: 0),
        spendingByCategory: [],
        budget: DashboardBudget(totalBudget: 0, totalExpenses: 0, remaining: 0, percentageUsed: 0, isOverBudget: false),
        recentTransactions: [],
        insight: DashboardInsight(type: 'none', title: null, description: null),
      ),
    );
    when(() => budgetsRepo.createBudget(
          categoryId: any(named: 'categoryId'),
          amount: any(named: 'amount'),
          month: any(named: 'month'),
          year: any(named: 'year'),
        )).thenThrow(Exception('Duplicate budget'));
    when(() => budgetsRepo.updateBudget(
          any(),
          categoryId: any(named: 'categoryId'),
          amount: any(named: 'amount'),
          month: any(named: 'month'),
          year: any(named: 'year'),
        )).thenThrow(Exception('Invalid update'));
    when(() => budgetsRepo.deleteBudget(1)).thenAnswer((_) async {});

    final state = BudgetsState(
      repository: budgetsRepo,
      categoriesRepository: catRepo,
      homeRepository: homeRepo,
    );
    addTearDown(state.dispose);
    await state.loadData();

    await tester.pumpWidget(MaterialApp(home: BudgetsScreen(budgetsState: state)));
    await tester.pumpAndSettle();

    expect(find.text('Food'), findsOneWidget);

    // Failed create & failed edit do not break the screen
    expect(await state.addBudget(categoryId: 1, amount: 200, month: now.month, year: now.year), isFalse);
    expect(await state.editBudget(1, categoryId: 1, amount: 300, month: now.month, year: now.year), isFalse);
    await tester.pump();

    // Delete last budget renders empty state rather than stale "Failed to load budgets"
    expect(await state.deleteBudget(1), isTrue);
    await tester.pumpAndSettle();

    expect(find.text('No budgets for this month'), findsOneWidget);
    expect(find.text('Failed to load budgets'), findsNothing);
  });
}
