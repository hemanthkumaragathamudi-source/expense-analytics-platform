import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/app_currency.dart';
import '../../home/models/dashboard.dart';

class AnalyticsSpendingBreakdown extends StatelessWidget {
  final List<CategorySpending> spending;
  final String currency;

  const AnalyticsSpendingBreakdown({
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
    final totalSpending = sortedSpending.fold<double>(0.0, (sum, item) => sum + item.amount);
    final maxCategoryAmount = sortedSpending.first.amount;

    return Card(
      child: Padding(
        padding: AppSpacing.paddingLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Spending Breakdown', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              height: 250,
              child: Stack(
                children: [
                  PieChart(
                    PieChartData(
                      sectionsSpace: 2,
                      centerSpaceRadius: 64,
                      sections: sortedSpending.asMap().entries.map((entry) {
                        final index = entry.key;
                        final data = entry.value;
                        return PieChartSectionData(
                          color: colors[index % colors.length],
                          value: data.percentage,
                          title: '',
                          radius: 30,
                        );
                      }).toList(),
                    ),
                  ),
                  Center(
                    child: SizedBox(
                      width: 112,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Total Spent',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              AppCurrency.format(totalSpending, currency: currency),
                              style: AppTypography.monoStyle(
                                theme.textTheme.titleSmall,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            const Divider(),
            const SizedBox(height: AppSpacing.sm),
            Text('Category Details', style: theme.textTheme.titleSmall),
            const SizedBox(height: AppSpacing.md),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: sortedSpending.length,
              itemBuilder: (context, index) {
                final data = sortedSpending[index];
                final segmentColor = colors[index % colors.length];
                final relativeRatio = maxCategoryAmount > 0
                    ? (data.amount / maxCategoryAmount).clamp(0.0, 1.0)
                    : 0.0;

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              color: segmentColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Text(
                              data.categoryName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                AppCurrency.format(data.amount, currency: currency),
                                style: AppTypography.monoStyle(theme.textTheme.bodyMedium),
                              ),
                              Text(
                                '${data.percentage.toStringAsFixed(1)}%',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          minHeight: 5,
                          value: relativeRatio,
                          backgroundColor: theme.colorScheme.surfaceContainerHighest,
                          color: segmentColor,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
