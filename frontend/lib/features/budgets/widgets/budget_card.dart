import 'package:flutter/material.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/app_currency.dart';
import '../models/budget.dart';
import '../../transactions/models/category.dart';
import '../../home/models/dashboard.dart';

class BudgetCard extends StatelessWidget {
  final Budget budget;
  final Category? category;
  final CategorySpending? categorySpending;
  final DashboardBudgetItem? budgetItem;
  final String reportingCurrency;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const BudgetCard({
    super.key,
    required this.budget,
    this.category,
    this.categorySpending,
    this.budgetItem,
    this.reportingCurrency = AppCurrency.defaultCode,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final categoryName = category?.name ?? 'Unknown Category';
    final budgetCurrency = budget.currency;
    final hasItem = budgetItem != null;
    final missingRates = hasItem && budgetItem!.spentInBudgetCurrency == null;
    final amountSpent = missingRates
        ? 0.0
        : (budgetItem?.spentInBudgetCurrency ?? categorySpending?.amount ?? 0.0);
    final remaining = budget.amount - amountSpent;
    final isOverBudget = !missingRates && remaining < 0;

    double progress = (!missingRates && budget.amount > 0) ? (amountSpent / budget.amount) : 0;
    if (progress > 1.0) progress = 1.0;

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.md),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: AppSpacing.paddingLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    categoryName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'edit') {
                      onEdit();
                    } else if (value == 'delete') {
                      onDelete();
                    }
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(
                      value: 'edit',
                      child: Text('Edit'),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Delete'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    'Budget: ${AppCurrency.format(budget.amount, currency: budgetCurrency)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.monoStyle(theme.textTheme.bodyMedium),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Text(
                    missingRates
                        ? 'Spent: Unavailable'
                        : 'Spent: ${AppCurrency.format(amountSpent, currency: budgetCurrency)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: AppTypography.monoStyle(
                      theme.textTheme.bodyMedium,
                      color: (isOverBudget || missingRates) ? theme.colorScheme.error : null,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            LinearProgressIndicator(
              value: progress,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
              color: isOverBudget ? theme.colorScheme.error : theme.colorScheme.primary,
            ),
            const SizedBox(height: AppSpacing.sm),
            if (budgetItem != null && budgetItem!.conversionMissing)
              Text(
                budgetItem!.missingRateCurrencies.isNotEmpty
                    ? 'Missing exchange rate for ${budgetItem!.missingRateCurrencies.join(', ')}'
                    : 'Missing exchange rate for $reportingCurrency conversion',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              )
            else ...[
              Text(
                isOverBudget
                    ? '${AppCurrency.format(remaining.abs(), currency: budgetCurrency)} Over Budget'
                    : '${AppCurrency.format(remaining, currency: budgetCurrency)} Remaining',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: isOverBudget ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (budgetItem != null &&
                  budgetCurrency != reportingCurrency &&
                  budgetItem!.convertedAmount != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '≈ ${AppCurrency.format(budgetItem!.convertedAmount!, currency: reportingCurrency)} budget'
                    '${budgetItem!.convertedSpentAmount != null ? ' • ${AppCurrency.format(budgetItem!.convertedSpentAmount!, currency: reportingCurrency)} spent' : ''}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
