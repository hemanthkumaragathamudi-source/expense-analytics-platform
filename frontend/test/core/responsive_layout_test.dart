import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:etracker/core/theme/app_theme.dart';
import 'package:etracker/features/analytics/widgets/analytics_spending_breakdown.dart';
import 'package:etracker/features/analytics/widgets/cash_flow_analytics_card.dart';
import 'package:etracker/features/budgets/models/budget.dart';
import 'package:etracker/features/budgets/widgets/budget_card.dart';
import 'package:etracker/features/budgets/widgets/budget_summary_card.dart';
import 'package:etracker/features/historical_import/models/historical_import_preview.dart';
import 'package:etracker/features/historical_import/widgets/import_preview_card.dart';
import 'package:etracker/features/home/models/dashboard.dart';
import 'package:etracker/features/home/widgets/budget_status_card.dart';
import 'package:etracker/features/home/widgets/financial_summary_card.dart';
import 'package:etracker/features/home/widgets/recent_transactions_list.dart';
import 'package:etracker/features/transactions/models/category.dart';

void main() {
  final sampleSummary = DashboardSummary(
    income: 123456.78,
    expenses: 98765.43,
    balance: 24691.35,
    transactionCount: 142,
  );

  final sampleBudget = DashboardBudget(
    totalBudget: 120000.0,
    totalExpenses: 135400.0,
    remaining: -15400.0,
    percentageUsed: 112.8,
    isOverBudget: true,
  );

  final sampleSpending = [
    CategorySpending(
      categoryId: 1,
      categoryName: 'Extremely Long Expense Category Name For Overflow Check',
      amount: 65000.0,
      percentage: 65.8,
    ),
    CategorySpending(
      categoryId: 2,
      categoryName: 'Travel & International Flights',
      amount: 33765.43,
      percentage: 34.2,
    ),
  ];

  final samplePreview = HistoricalImportPreview(
    fileName: 'very_long_historical_expense_export_backup_2020_to_2025_final_copy.json',
    fileSizeBytes: 2457600,
    categoriesCount: 18,
    expenseCategoriesCount: 14,
    incomeCategoriesCount: 4,
    budgetsCount: 12,
    transactionsCount: 1245,
    expenseTransactionsCount: 1100,
    incomeTransactionsCount: 145,
    totalExpenseAmount: 145890.50,
    totalIncomeAmount: 250000.00,
    earliestTransactionDate: DateTime(2020, 1, 1),
    latestTransactionDate: DateTime(2025, 12, 31),
    clientWarnings: const [
      'Administrative section users was excluded because imports always belong exclusively to the signed-in user.',
    ],
    adaptedPayload: const {},
  );

  for (final viewport in [
    (name: '360dp', size: const Size(360, 800), dpr: 1.0),
    (name: '411dp', size: const Size(1080, 2424), dpr: 2.625),
  ]) {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('no layout overflow at ${viewport.name} in ${mode.name} theme with large values', (tester) async {
        tester.view.physicalSize = viewport.size;
        tester.view.devicePixelRatio = viewport.dpr;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: mode,
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FinancialSummaryCard(summary: sampleSummary),
                    const SizedBox(height: 16),
                    BudgetStatusCard(budget: sampleBudget),
                    const SizedBox(height: 16),
                    BudgetSummaryCard(budgetSummary: sampleBudget),
                    const SizedBox(height: 16),
                    BudgetCard(
                      budget: Budget(
                        id: 1,
                        userId: 1,
                        categoryId: 1,
                        amount: 120000.0,
                        month: 11,
                        year: 2024,
                      ),
                      category: Category(
                        id: 1,
                        name: 'Very Long Category Name That Should Wrap Cleanly Without Overflow',
                        type: 'EXPENSE',
                        createdAt: DateTime(2024, 1, 1),
                      ),
                      categorySpending: sampleSpending.first,
                      onEdit: () {},
                      onDelete: () {},
                    ),
                    const SizedBox(height: 16),
                    CashFlowAnalyticsCard(summary: sampleSummary),
                    const SizedBox(height: 16),
                    AnalyticsSpendingBreakdown(spending: sampleSpending),
                    const SizedBox(height: 16),
                    RecentTransactionsList(
                      transactions: [
                        DashboardRecentTransaction(
                          id: 1,
                          categoryId: 1,
                          categoryName: 'Very Long Category Name In Recent List',
                          description: 'Very long transaction description that must ellipsize cleanly',
                          date: DateTime(2024, 11, 15),
                          amount: 99999.99,
                          transactionType: 'EXPENSE',
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    ImportPreviewCard(
                      preview: samplePreview,
                      onConfirm: () {},
                      onCancel: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();
        expect(find.text('Cash Flow Analysis'), findsOneWidget);
        expect(find.text('Income: ₹123,456.78'), findsOneWidget);
        expect(find.text('Expenses: ₹98,765.43'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(BudgetSummaryCard),
            matching: find.text('Total Budget'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(BudgetSummaryCard),
            matching: find.text('Total Spending'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(BudgetSummaryCard),
            matching: find.text('Remaining'),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }
}
