import 'package:flutter/material.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/app_currency.dart';
import '../models/dashboard.dart';

class BudgetStatusCard extends StatelessWidget {
  final DashboardBudget budget;
  final String currency;

  const BudgetStatusCard({
    super.key,
    required this.budget,
    this.currency = AppCurrency.defaultCode,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: AppSpacing.paddingLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Budget Status', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Total Budget',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  AppCurrency.format(budget.totalBudget, currency: currency),
                  style: AppTypography.monoStyle(theme.textTheme.bodyMedium),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Expenses',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  AppCurrency.format(budget.totalExpenses, currency: currency),
                  style: AppTypography.monoStyle(theme.textTheme.bodyMedium),
                ),
              ],
            ),
            const Divider(height: AppSpacing.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    budget.isOverBudget ? 'Over Budget By' : 'Remaining',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: budget.isOverBudget ? theme.colorScheme.error : null,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  AppCurrency.format(budget.remaining.abs(), currency: currency),
                  style: AppTypography.monoStyle(
                    theme.textTheme.titleSmall,
                    color: budget.isOverBudget ? theme.colorScheme.error : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            LinearProgressIndicator(
              value: (budget.percentageUsed / 100.0).clamp(0.0, 1.0),
              backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              color: budget.isOverBudget ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: AppSpacing.xs),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                '${budget.percentageUsed.toStringAsFixed(1)}% Used',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
