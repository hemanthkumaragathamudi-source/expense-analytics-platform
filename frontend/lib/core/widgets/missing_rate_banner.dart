import 'package:flutter/material.dart';
import '../theme/app_spacing.dart';
import '../utils/app_currency.dart';
import '../../features/home/models/dashboard.dart';

/// Shared warning banner surfaced on Home, Budgets, and Analytics whenever
/// historical records could not be converted into the selected reporting currency.
class MissingRateBanner extends StatelessWidget {
  final DashboardResponse dashboard;
  final VoidCallback? onManageRates;

  const MissingRateBanner({
    super.key,
    required this.dashboard,
    this.onManageRates,
  });

  @override
  Widget build(BuildContext context) {
    if (!dashboard.hasMissingRates) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final currencies = dashboard.missingRateCurrencies.join(', ');
    final unconvertedParts = <String>[];
    dashboard.unconvertedTotalsByCurrency.forEach((cur, byType) {
      final exp = byType['EXPENSE'] ?? 0.0;
      final inc = byType['INCOME'] ?? 0.0;
      if (exp > 0) {
        unconvertedParts.add('${AppCurrency.format(exp, currency: cur)} spent');
      }
      if (inc > 0) {
        unconvertedParts.add('${AppCurrency.format(inc, currency: cur)} income');
      }
    });

    final countSummary = <String>[];
    if (dashboard.unconvertedTransactionCount > 0) {
      countSummary.add('${dashboard.unconvertedTransactionCount} tx');
    }
    if (dashboard.unconvertedBudgetCount > 0) {
      countSummary.add('${dashboard.unconvertedBudgetCount} budget(s)');
    }

    final details = [
      if (countSummary.isNotEmpty)
        'Excluded from ${dashboard.reportingCurrency} totals (${countSummary.join(', ')}) due to missing rate for $currencies.',
      if (unconvertedParts.isNotEmpty)
        'Unconverted amounts: ${unconvertedParts.join(' • ')}',
    ].join(' ');

    return Card(
      color: theme.colorScheme.errorContainer.withValues(alpha: 0.45),
      child: Padding(
        padding: AppSpacing.paddingMd,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.warning_amber_rounded, color: theme.colorScheme.error),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Missing exchange rates ($currencies)',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.error,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    details,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  if (onManageRates != null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: onManageRates,
                      child: const Text('Sync or add rate'),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
