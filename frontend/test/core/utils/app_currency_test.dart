import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:etracker/core/theme/app_theme.dart';
import 'package:etracker/core/utils/app_currency.dart';
import 'package:etracker/features/home/models/dashboard.dart';
import 'package:etracker/features/home/widgets/insight_card.dart';

void main() {
  group('AppCurrency', () {
    test('formats INR default and multi-currency codes accurately including zero-decimal JPY', () {
      expect(AppCurrency.defaultCode, 'INR');
      expect(AppCurrency.format(0), '₹0.00');
      expect(AppCurrency.format(1234.5), '₹1,234.50');
      expect(AppCurrency.format(999999.99), '₹999,999.99');

      expect(AppCurrency.format(42.5, currency: 'USD'), r'$42.50');
      expect(AppCurrency.format(1234.5, currency: 'EUR'), '€1,234.50');
      expect(AppCurrency.format(75, currency: 'GBP'), '£75.00');
      expect(AppCurrency.format(1500, currency: 'JPY'), '¥1,500');
      expect(AppCurrency.format(-25.4, currency: 'USD'), r'-$25.40');
    });

    test('formats signed income and expense amounts consistently across currencies', () {
      expect(AppCurrency.formatSigned(1500, isIncome: true), '+₹1,500.00');
      expect(AppCurrency.formatSigned(-250.5, isIncome: false), '-₹250.50');
      expect(AppCurrency.formatSigned(100, isIncome: true, currency: 'USD'), r'+$100.00');
      expect(AppCurrency.formatSigned(800, isIncome: false, currency: 'JPY'), '-¥800');
    });

    test('preserves backend currency-coded and multi-currency insight text cleanly', () {
      expect(
        AppCurrency.normalizeDisplayText('You spent 1,500.00 USD on Food this month.'),
        'You spent 1,500.00 USD on Food this month.',
      );
      expect(
        AppCurrency.normalizeDisplayText('You have 4,000.00 INR remaining for the rest of the month.'),
        'You have 4,000.00 INR remaining for the rest of the month.',
      );
    });

    testWidgets('InsightCard displays currency-aware insight description intact', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: InsightCard(
              insight: DashboardInsight(
                type: 'largest_category',
                title: 'Top Spending: Food',
                description: 'You spent 3,000.00 USD on Food this month.',
              ),
            ),
          ),
        ),
      );

      expect(find.text('You spent 3,000.00 USD on Food this month.'), findsOneWidget);
    });
  });
}
