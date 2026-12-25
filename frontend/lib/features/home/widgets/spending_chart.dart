import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/app_currency.dart';
import '../models/dashboard.dart';

class SpendingChart extends StatelessWidget {
  final List<CategorySpending> spending;
  final String currency;

  const SpendingChart({
    super.key,
    required this.spending,
    this.currency = AppCurrency.defaultCode,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (spending.isEmpty) {
      return Card(
        child: Padding(
          padding: AppSpacing.paddingLg,
          child: Center(
            child: Text(
              'No spending data for this month.',
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ),
      );
    }

    final colors = AppColors.chartPalette(theme.brightness);

    final sortedSpending = List<CategorySpending>.from(spending)
      ..sort((a, b) => b.amount.compareTo(a.amount));

    return Card(
      child: Padding(
        padding: AppSpacing.paddingLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Spending by Category', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              height: 200,
              child: Row(
                children: [
                  Expanded(
                    flex: 1,
                    child: PieChart(
                      PieChartData(
                        sectionsSpace: 2,
                        centerSpaceRadius: 40,
                        sections: sortedSpending.asMap().entries.map((entry) {
                          final index = entry.key;
                          final data = entry.value;
                          return PieChartSectionData(
                            color: colors[index % colors.length],
                            value: data.percentage,
                            title: '',
                            radius: 20,
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    flex: 1,
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: sortedSpending.length,
                      itemBuilder: (context, index) {
                        final data = sortedSpending[index];
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4.0),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 4.0),
                                child: Container(
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(
                                    color: colors[index % colors.length],
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${data.categoryName} — ${AppCurrency.format(data.amount, currency: currency)} — ${data.percentage.toStringAsFixed(2)}%',
                                  style: AppTypography.monoStyle(theme.textTheme.bodySmall),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
