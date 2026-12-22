import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/app_currency.dart';
import '../../home/models/dashboard.dart';

class CashFlowAnalyticsCard extends StatelessWidget {
  final DashboardSummary summary;
  final String currency;

  const CashFlowAnalyticsCard({
    super.key,
    required this.summary,
    this.currency = AppCurrency.defaultCode,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasIncome = summary.income > 0;
    final totalFlow = summary.income + summary.expenses;
    final incomeShare = totalFlow > 0 ? (summary.income / totalFlow).clamp(0.0, 1.0) : 0.0;
    final savingsRate = hasIncome ? (summary.balance / summary.income) * 100 : null;
    final expenseRatio = hasIncome ? (summary.expenses / summary.income) * 100 : null;
    final isSurplus = summary.balance >= 0;

    return Card(
      child: Padding(
        padding: AppSpacing.paddingLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  Text(
                    'Cash Flow Analysis',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    '${AppCurrency.formatSigned(summary.balance, isIncome: isSurplus, currency: currency)} Net',
                    style: AppTypography.monoStyle(
                      theme.textTheme.bodyMedium,
                      fontWeight: FontWeight.bold,
                      color: isSurplus
                          ? AppColors.income(context)
                          : theme.colorScheme.error,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.xs,
                children: [
                  Text(
                    'Income: ${AppCurrency.format(summary.income, currency: currency)}',
                    style: AppTypography.monoStyle(
                      theme.textTheme.bodySmall,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    'Expenses: ${AppCurrency.format(summary.expenses, currency: currency)}',
                    style: AppTypography.monoStyle(
                      theme.textTheme.bodySmall,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                minHeight: 8,
                value: totalFlow > 0 ? incomeShare : 0.0,
                backgroundColor: totalFlow > 0
                    ? theme.colorScheme.error.withValues(alpha: 0.7)
                    : theme.colorScheme.surfaceContainerHighest,
                color: theme.colorScheme.primary,
              ),
            ),
            const Divider(height: AppSpacing.xl),
            Row(
              children: [
                Expanded(
                  child: _AnalyticsKpiTile(
                    label: 'Savings Rate',
                    value: savingsRate != null ? '${savingsRate.toStringAsFixed(1)}%' : 'N/A',
                    valueColor: savingsRate != null && savingsRate < 0
                        ? theme.colorScheme.error
                        : theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _AnalyticsKpiTile(
                    label: 'Expense Ratio',
                    value: expenseRatio != null ? '${expenseRatio.toStringAsFixed(1)}%' : 'N/A',
                    valueColor: expenseRatio != null && expenseRatio > 100
                        ? theme.colorScheme.error
                        : theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _AnalyticsKpiTile(
                    label: 'Activity',
                    value: '${summary.transactionCount} tx',
                    valueColor: theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AnalyticsKpiTile extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;

  const _AnalyticsKpiTile({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            label,
            maxLines: 1,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: AppTypography.monoStyle(
              theme.textTheme.titleMedium,
              fontWeight: FontWeight.bold,
              color: valueColor,
            ),
          ),
        ),
      ],
    );
  }
}
