import 'package:flutter/material.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/app_currency.dart';
import '../models/dashboard.dart';

class FinancialSummaryCard extends StatelessWidget {
  final DashboardSummary summary;
  final String currency;

  const FinancialSummaryCard({
    super.key,
    required this.summary,
    this.currency = AppCurrency.defaultCode,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: AppSpacing.paddingLg,
        child: Column(
          children: [
            _buildRow('Balance', summary.balance, context, isBold: true),
            const Divider(height: AppSpacing.xl),
            _buildRow('Income', summary.income, context),
            const SizedBox(height: AppSpacing.sm),
            _buildRow('Expenses', summary.expenses, context),
            const SizedBox(height: AppSpacing.sm),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Transactions',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  '${summary.transactionCount}',
                  style: AppTypography.monoStyle(theme.textTheme.bodyMedium),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(String label, double amount, BuildContext context, {bool isBold = false}) {
    final theme = Theme.of(context);
    final textStyle = isBold
        ? theme.textTheme.titleMedium
        : theme.textTheme.bodyMedium;
    final monoStyle = AppTypography.monoStyle(textStyle);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textStyle,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              AppCurrency.format(amount, currency: currency),
              style: monoStyle,
            ),
          ),
        ),
      ],
    );
  }
}
