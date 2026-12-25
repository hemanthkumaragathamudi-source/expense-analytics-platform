import 'package:flutter/material.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/app_currency.dart';
import '../../home/models/dashboard.dart';

class BudgetSummaryCard extends StatelessWidget {
  final DashboardBudget? budgetSummary;
  final String currency;

  const BudgetSummaryCard({
    super.key,
    this.budgetSummary,
    this.currency = AppCurrency.defaultCode,
  });

  @override
  Widget build(BuildContext context) {
    if (budgetSummary == null) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final isOverBudget = budgetSummary!.isOverBudget;

    // We only care about displaying total budget, spending, and remaining here.
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.lg),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: AppSpacing.paddingLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Monthly Summary',
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: _SummaryItem(
                    label: 'Total Budget',
                    amount: AppCurrency.format(budgetSummary!.totalBudget, currency: currency),
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _SummaryItem(
                    label: 'Total Spending',
                    amount: AppCurrency.format(budgetSummary!.totalExpenses, currency: currency),
                    color: isOverBudget ? theme.colorScheme.error : theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _SummaryItem(
                    label: 'Remaining',
                    amount: AppCurrency.format(budgetSummary!.remaining.abs(), currency: currency),
                    color: isOverBudget ? theme.colorScheme.error : theme.colorScheme.primary,
                    subLabel: isOverBudget ? 'Over' : null,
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

class _SummaryItem extends StatelessWidget {
  final String label;
  final String amount;
  final Color color;
  final String? subLabel;

  const _SummaryItem({
    required this.label,
    required this.amount,
    required this.color,
    this.subLabel,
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
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                amount,
                maxLines: 1,
                style: AppTypography.monoStyle(
                  theme.textTheme.titleMedium,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
              if (subLabel != null) ...[
                const SizedBox(width: AppSpacing.xs),
                Text(
                  subLabel!,
                  maxLines: 1,
                  style: theme.textTheme.bodySmall?.copyWith(color: color),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
