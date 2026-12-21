import 'package:flutter_test/flutter_test.dart';
import 'package:etracker/core/theme/app_theme.dart';
import 'package:etracker/features/analytics/analytics_screen.dart';
import 'package:etracker/features/analytics/states/analytics_state.dart';
import 'package:etracker/features/analytics/repositories/analytics_repository.dart';
import 'package:etracker/features/analytics/widgets/cash_flow_analytics_card.dart';
import 'package:etracker/features/home/models/dashboard.dart';
import 'package:etracker/features/home/widgets/budget_status_card.dart';
import 'package:etracker/core/api/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';
import 'package:etracker/features/analytics/widgets/analytics_spending_breakdown.dart';

class MockApiClient extends ApiClient {
  final http.Response response;
  MockApiClient(this.response);

  @override
  Future<http.Response> get(String path, {Map<String, String>? headers}) async {
    return response;
  }
}

class MockAnalyticsRepository extends AnalyticsRepository {
  final DashboardResponse? mockResponse;
  final Exception? mockException;

  MockAnalyticsRepository({this.mockResponse, this.mockException});

  @override
  Future<DashboardResponse> getAnalyticsData({required int month, required int year}) async {
    if (mockException != null) throw mockException!;
    if (mockResponse != null) return mockResponse!;
    throw Exception('Mock data not provided');
  }
}

void main() {
  group('AnalyticsRepository', () {
    test('getAnalyticsData parses success response', () async {
      final jsonResponse = '''
      {
        "month": 10,
        "year": 2026,
        "summary": {"income": 100, "expenses": 50, "balance": 50, "transaction_count": 1},
        "spending_by_category": [],
        "budget": {"total_budget": 100, "total_expenses": 50, "remaining": 50, "percentage_used": 50.0, "is_over_budget": false},
        "recent_transactions": [],
        "insight": {"type": "none", "title": null, "description": null}
      }
      ''';
      final repository = AnalyticsRepository(apiClient: MockApiClient(http.Response(jsonResponse, 200)));
      final data = await repository.getAnalyticsData(month: 10, year: 2026);
      expect(data.month, 10);
      expect(data.summary.income, 100);
    });

    test('getAnalyticsData throws error on failure', () async {
      final repository = AnalyticsRepository(apiClient: MockApiClient(http.Response('Error', 500)));
      expect(() => repository.getAnalyticsData(month: 10, year: 2026), throwsException);
    });
  });

  group('AnalyticsState', () {
    test('initial state is correct', () {
      final state = AnalyticsState(repository: MockAnalyticsRepository());
      expect(state.isLoading, isFalse);
      expect(state.error, isNull);
      expect(state.analyticsData, isNull);
      expect(state.canGoToNextMonth, isFalse);
    });

    test('previousMonth updates currentMonth and calls loadData', () {
      final state = AnalyticsState(repository: MockAnalyticsRepository(
        mockException: Exception('error'),
      ));
      final initialMonth = state.currentMonth;
      state.previousMonth();

      expect(state.currentMonth.month, initialMonth.month == 1 ? 12 : initialMonth.month - 1);
    });

    test('nextMonth updates currentMonth if canGoToNextMonth is true', () {
      final state = AnalyticsState(repository: MockAnalyticsRepository(
        mockException: Exception('error'),
      ));

      state.previousMonth();
      expect(state.canGoToNextMonth, isTrue);

      final previousMonth = state.currentMonth;
      state.nextMonth();

      expect(state.currentMonth.isAfter(previousMonth), isTrue);
      expect(state.canGoToNextMonth, isFalse);
    });
  });

  group('Analytics Widgets', () {
    testWidgets('AnalyticsSpendingBreakdown empty state', (WidgetTester tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: AnalyticsSpendingBreakdown(spending: []),
        ),
      ));

      expect(find.text('No spending data for this month.'), findsOneWidget);
    });

    testWidgets('CashFlowAnalyticsCard computes Savings Rate, Expense Ratio, and handles zero income cleanly', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: CashFlowAnalyticsCard(
              summary: DashboardSummary(
                income: 2000,
                expenses: 500,
                balance: 1500,
                transactionCount: 10,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Cash Flow Analysis'), findsOneWidget);
      expect(find.text('+₹1,500.00 Net'), findsOneWidget);
      expect(find.text('75.0%'), findsOneWidget); // Savings rate
      expect(find.text('25.0%'), findsOneWidget); // Expense ratio
      expect(find.text('10 tx'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: CashFlowAnalyticsCard(
              summary: DashboardSummary(
                income: 0,
                expenses: 200,
                balance: -200,
                transactionCount: 2,
              ),
            ),
          ),
        ),
      );

      expect(find.text('-₹200.00 Net'), findsOneWidget);
      expect(find.text('N/A'), findsNWidgets(2));
    });

    testWidgets('AnalyticsScreen renders CashFlowAnalyticsCard and enhanced breakdown from supported data', (tester) async {
      final response = DashboardResponse(
        month: 11,
        year: 2024,
        summary: DashboardSummary(
          income: 4000,
          expenses: 1000,
          balance: 3000,
          transactionCount: 5,
        ),
        spendingByCategory: [
          CategorySpending(categoryId: 1, categoryName: 'Food', amount: 700, percentage: 70),
          CategorySpending(categoryId: 2, categoryName: 'Bills', amount: 300, percentage: 30),
        ],
        budget: DashboardBudget(
          totalBudget: 1500,
          totalExpenses: 1000,
          remaining: 500,
          percentageUsed: 66.7,
          isOverBudget: false,
        ),
        recentTransactions: [],
        insight: DashboardInsight(
          type: 'largest_category',
          title: 'Food top',
          description: 'Food was your largest spend.',
        ),
      );

      final state = AnalyticsState(
        repository: MockAnalyticsRepository(mockResponse: response),
      );
      await state.loadData();
      addTearDown(state.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ThemeMode.dark,
          home: AnalyticsScreen(analyticsState: state),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Cash Flow Analysis'), findsOneWidget);
      expect(find.text('Total Spent'), findsOneWidget);
      expect(find.text('₹1,000.00'), findsOneWidget);
      expect(find.text('Food'), findsOneWidget);
      expect(find.text('Bills'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('AnalyticsScreen surfaces MissingRateBanner and reporting currency when rates are missing', (tester) async {
      final response = DashboardResponse(
        month: 3,
        year: 2025,
        reportingCurrency: 'USD',
        displayCurrency: 'INR',
        hasMissingRates: true,
        missingRateCurrencies: const ['JPY'],
        unconvertedTransactionCount: 2,
        unconvertedBudgetCount: 1,
        unconvertedTotalsByCurrency: const {
          'JPY': {'EXPENSE': 5000.0},
        },
        summary: DashboardSummary(
          income: 2000,
          expenses: 500,
          balance: 1500,
          transactionCount: 5,
          convertedTransactionCount: 3,
        ),
        spendingByCategory: [
          CategorySpending(categoryId: 1, categoryName: 'Travel', amount: 500, percentage: 100),
        ],
        budget: DashboardBudget(
          totalBudget: 1000,
          totalExpenses: 500,
          remaining: 500,
          percentageUsed: 50.0,
          isOverBudget: false,
        ),
        recentTransactions: [],
        insight: DashboardInsight(type: 'none', title: null, description: null),
      );

      final state = AnalyticsState(
        repository: MockAnalyticsRepository(mockResponse: response),
      );
      await state.loadData();
      addTearDown(state.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: AnalyticsScreen(analyticsState: state),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Missing exchange rates (JPY)'), findsOneWidget);
      expect(find.textContaining('¥5,000 spent'), findsOneWidget);
      expect(find.text(r'+$1,500.00 Net'), findsOneWidget);
      expect(find.text(r'$500.00'), findsWidgets);

      await tester.scrollUntilVisible(
        find.byType(BudgetStatusCard),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text(r'$1,000.00'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
