import 'dart:convert';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:etracker/core/theme/app_colors.dart';
import 'package:etracker/core/theme/app_theme.dart';
import 'package:etracker/core/theme/app_typography.dart';
import 'package:etracker/features/analytics/widgets/analytics_spending_breakdown.dart';
import 'package:etracker/features/home/models/dashboard.dart';
import 'package:etracker/features/home/widgets/budget_status_card.dart';
import 'package:etracker/features/home/widgets/insight_card.dart';
import 'package:etracker/features/home/widgets/recent_transactions_list.dart';
import 'package:etracker/features/home/widgets/spending_chart.dart';
import 'package:etracker/features/transactions/models/transaction.dart';
import 'package:etracker/features/transactions/widgets/transaction_list_item.dart';

void main() {
  group('AppTheme Material 3 Monochrome Tokens', () {
    test('lightTheme defines required monochrome M3 tokens and component themes', () {
      final theme = AppTheme.lightTheme;
      final cs = theme.colorScheme;

      expect(cs.primary, AppColors.primaryLight);
      expect(cs.onPrimary, AppColors.onPrimaryLight);
      expect(cs.primaryContainer, AppColors.primaryContainerLight);
      expect(cs.onPrimaryContainer, AppColors.onPrimaryContainerLight);
      expect(cs.surfaceContainerHighest, AppColors.surfaceContainerHighestLight);
      expect(cs.outlineVariant, AppColors.borderLight);
      expect(cs.errorContainer, AppColors.errorContainerLight);
      expect(cs.onErrorContainer, AppColors.onErrorContainerLight);
      expect(theme.bottomNavigationBarTheme.backgroundColor, AppColors.surfaceLight);
      expect(theme.navigationBarTheme.indicatorColor, AppColors.primaryContainerLight);
      expect(theme.floatingActionButtonTheme.backgroundColor, AppColors.primaryLight);
      expect(theme.dialogTheme.backgroundColor, AppColors.surfaceLight);
    });

    test('darkTheme defines high-contrast monochrome M3 tokens and component themes', () {
      final theme = AppTheme.darkTheme;
      final cs = theme.colorScheme;

      expect(cs.primary, AppColors.primaryDark);
      expect(cs.onPrimary, AppColors.onPrimaryDark);
      expect(cs.primaryContainer, AppColors.primaryContainerDark);
      expect(cs.onPrimaryContainer, AppColors.onPrimaryContainerDark);
      expect(cs.surfaceContainerHighest, AppColors.surfaceContainerHighestDark);
      expect(cs.outlineVariant, AppColors.borderDark);
      expect(cs.onError, AppColors.black);
      expect(cs.errorContainer, AppColors.errorContainerDark);
      expect(cs.onErrorContainer, AppColors.onErrorContainerDark);
      expect(theme.bottomNavigationBarTheme.backgroundColor, AppColors.surfaceDark);
      expect(theme.navigationBarTheme.indicatorColor, AppColors.primaryContainerDark);
      expect(theme.floatingActionButtonTheme.backgroundColor, AppColors.primaryDark);
      expect(theme.dialogTheme.backgroundColor, AppColors.surfaceDark);

      // Verify sufficient luminance difference in dark mode pairs
      expect(
        (cs.primary.computeLuminance() - cs.onPrimary.computeLuminance()).abs(),
        greaterThan(0.7),
      );
      expect(
        (cs.onPrimaryContainer.computeLuminance() - cs.primaryContainer.computeLuminance()).abs(),
        greaterThan(0.5),
      );
      expect(
        (cs.onErrorContainer.computeLuminance() - cs.errorContainer.computeLuminance()).abs(),
        greaterThan(0.5),
      );
    });
  });

  group('Dark and Light Theme Widget Contrast', () {
    final sampleSpending = [
      CategorySpending(categoryId: 1, categoryName: 'Food', amount: 120, percentage: 60),
      CategorySpending(categoryId: 2, categoryName: 'Transit', amount: 80, percentage: 40),
    ];

    final sampleTx = Transaction(
      id: 1,
      userId: 1,
      date: DateTime(2024, 11, 15),
      categoryId: 1,
      description: 'Paycheck',
      amount: 1000.0,
      transactionType: 'INCOME',
      createdAt: DateTime(2024, 11, 15),
      updatedAt: DateTime(2024, 11, 15),
    );

    final sampleRecentTx = DashboardRecentTransaction(
      id: 1,
      categoryId: 2,
      date: DateTime(2024, 11, 15),
      categoryName: 'Salary',
      description: 'Nov salary',
      amount: 1000.0,
      transactionType: 'INCOME',
    );

    final sampleBudget = DashboardBudget(
      totalBudget: 500,
      totalExpenses: 250,
      remaining: 250,
      percentageUsed: 50,
      isOverBudget: false,
    );

    testWidgets('widgets adapt surface, chart, badge, and text colors in Dark Theme', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ThemeMode.dark,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  InsightCard(
                    insight: DashboardInsight(
                      type: 'info',
                      title: 'Tip',
                      description: 'Spending decreased this week.',
                    ),
                  ),
                  BudgetStatusCard(budget: sampleBudget),
                  SpendingChart(spending: sampleSpending),
                  AnalyticsSpendingBreakdown(spending: sampleSpending),
                  RecentTransactionsList(transactions: [sampleRecentTx]),
                  TransactionListItem(transaction: sampleTx, categoryName: 'Salary'),
                ],
              ),
            ),
          ),
        ),
      );

      // InsightCard uses dark theme surfaceContainerLow rather than light-only grey.shade100
      final insightCard = tester.widget<Card>(
        find.descendant(of: find.byType(InsightCard), matching: find.byType(Card)),
      );
      expect(insightCard.color, AppTheme.darkTheme.colorScheme.surfaceContainerLow);

      // BudgetStatusCard uses theme surfaceContainerHighest track
      final progressIndicator = tester.widget<LinearProgressIndicator>(
        find.descendant(
          of: find.byType(BudgetStatusCard),
          matching: find.byType(LinearProgressIndicator),
        ),
      );
      expect(
        progressIndicator.backgroundColor,
        AppTheme.darkTheme.colorScheme.surfaceContainerHighest,
      );

      // SpendingChart & AnalyticsSpendingBreakdown use dark-mode palette
      final spendingPie = tester.widget<PieChart>(
        find.descendant(of: find.byType(SpendingChart), matching: find.byType(PieChart)),
      );
      expect(
        spendingPie.data.sections.first.color,
        AppColors.chartPalette(Brightness.dark).first,
      );

      final analyticsPie = tester.widget<PieChart>(
        find.descendant(
          of: find.byType(AnalyticsSpendingBreakdown),
          matching: find.byType(PieChart),
        ),
      );
      expect(
        analyticsPie.data.sections.first.color,
        AppColors.chartPalette(Brightness.dark).first,
      );

      // Transaction avatars and income color adapt for dark mode
      final avatars = tester.widgetList<CircleAvatar>(find.byType(CircleAvatar)).toList();
      expect(avatars, hasLength(2));
      for (final avatar in avatars) {
        expect(avatar.backgroundColor, AppTheme.darkTheme.colorScheme.primaryContainer);
      }

      final incomeText = tester.widget<Text>(find.text('+₹1,000.00').first);
      expect(incomeText.style?.color, AppColors.successDark);
      expect(tester.takeException(), isNull);
    });
  });

  group('Bundled IBM Plex Typography & Offline Assets', () {
    test('light and dark themes apply bundled IBMPlexSans with hierarchy weights', () {
      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        expect(theme.textTheme.displayLarge?.fontFamily, AppTypography.sansFontFamily);
        expect(theme.textTheme.displayLarge?.fontWeight, FontWeight.w700);
        expect(theme.textTheme.titleLarge?.fontFamily, AppTypography.sansFontFamily);
        expect(theme.textTheme.titleLarge?.fontWeight, FontWeight.w600);
        expect(theme.textTheme.titleMedium?.fontFamily, AppTypography.sansFontFamily);
        expect(theme.textTheme.titleMedium?.fontWeight, FontWeight.w500);
        expect(theme.textTheme.bodyMedium?.fontFamily, AppTypography.sansFontFamily);
        expect(theme.textTheme.bodyMedium?.fontWeight, FontWeight.w400);
      }
    });

    test('monoStyle uses bundled IBMPlexMono with monospace fallback', () {
      final mono = AppTypography.monoStyle(
        AppTheme.darkTheme.textTheme.bodyMedium,
        fontWeight: FontWeight.w600,
        color: AppColors.successDark,
      );
      expect(mono.fontFamily, AppTypography.monoFontFamily);
      expect(mono.fontFamilyFallback, contains('monospace'));
      expect(mono.fontWeight, FontWeight.w600);
      expect(mono.color, AppColors.successDark);
    });

    testWidgets('FontManifest and SIL OFL license bundle cleanly without network', (tester) async {
      final manifestJson = await rootBundle.loadString('FontManifest.json');
      final manifest = jsonDecode(manifestJson) as List<dynamic>;
      final byFamily = {
        for (final entry in manifest.cast<Map<String, dynamic>>())
          entry['family'] as String: (entry['fonts'] as List<dynamic>)
              .cast<Map<String, dynamic>>()
              .map((f) => f['asset'] as String)
              .toList(),
      };

      expect(
        byFamily['IBMPlexSans'],
        containsAll([
          'assets/fonts/IBMPlexSans-Regular.ttf',
          'assets/fonts/IBMPlexSans-Medium.ttf',
          'assets/fonts/IBMPlexSans-SemiBold.ttf',
          'assets/fonts/IBMPlexSans-Bold.ttf',
        ]),
      );
      expect(
        byFamily['IBMPlexMono'],
        containsAll([
          'assets/fonts/IBMPlexMono-Regular.ttf',
          'assets/fonts/IBMPlexMono-Medium.ttf',
          'assets/fonts/IBMPlexMono-SemiBold.ttf',
          'assets/fonts/IBMPlexMono-Bold.ttf',
        ]),
      );

      final licenseText = await rootBundle.loadString('assets/fonts/LICENSE.txt');
      expect(licenseText, contains('SIL OPEN FONT LICENSE Version 1.1'));
      expect(licenseText, contains('IBM Corp.'));
    });

    testWidgets('widgets render in System/Light/Dark themes with zero font exceptions', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ThemeMode.system,
          home: Scaffold(
            body: Column(
              children: [
                Text(
                  'Heading',
                  style: AppTheme.lightTheme.textTheme.headlineSmall,
                ),
                Text(
                  '₹12,345.67',
                  style: AppTypography.monoStyle(AppTheme.lightTheme.textTheme.titleMedium),
                ),
              ],
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });
}
