import 'package:flutter/material.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../models/historical_import_result.dart';

class ImportSummaryCard extends StatelessWidget {
  final HistoricalImportResult result;
  final VoidCallback onDone;
  final VoidCallback onImportAnother;

  const ImportSummaryCard({
    super.key,
    required this.result,
    required this.onDone,
    required this.onImportAnother,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Success Header Card
        AppCard(
          child: Column(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.check_circle,
                  color: Colors.green.shade600,
                  size: 48,
                ),
              ),
              AppSpacing.gapMd,
              Text(
                'Import Completed!',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              AppSpacing.gapXs,
              Text(
                'Your historical data has been successfully imported and merged into your account.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        AppSpacing.gapMd,

        // Results Breakdown
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Import Summary',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              AppSpacing.gapMd,

              _buildSummaryRow(
                context,
                title: 'Categories',
                created: result.categoriesCreated,
                skipped: result.categoriesSkipped,
                icon: Icons.category_outlined,
              ),
              const Divider(height: 20),

              _buildSummaryRow(
                context,
                title: 'Budgets',
                created: result.budgetsCreated,
                skipped: result.budgetsSkipped,
                icon: Icons.account_balance_wallet_outlined,
              ),
              const Divider(height: 20),

              _buildSummaryRow(
                context,
                title: 'Transactions',
                created: result.transactionsCreated,
                skipped: result.transactionsSkipped,
                icon: Icons.receipt_long_outlined,
              ),
              const Divider(height: 20),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Total Processed Records',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  AppSpacing.gapSm,
                  Text(
                    '${result.totalProcessed}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        AppSpacing.gapMd,

        // Informational Note on skipped items
        if (result.categoriesSkipped > 0 ||
            result.budgetsSkipped > 0 ||
            result.transactionsSkipped > 0) ...[
          Container(
            padding: AppSpacing.paddingMd,
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline,
                  size: 20,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                ),
                AppSpacing.gapSm,
                Expanded(
                  child: Text(
                    'Skipped records were recognized as existing categories, budgets, or identical duplicate transactions to preserve data integrity.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                    ),
                  ),
                ),
              ],
            ),
          ),
          AppSpacing.gapMd,
        ],

        // Backend Warnings
        if (result.warnings.isNotEmpty) ...[
          Container(
            padding: AppSpacing.paddingMd,
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Colors.amber.shade700.withValues(alpha: 0.5),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: Colors.amber.shade800,
                      size: 20,
                    ),
                    AppSpacing.gapXs,
                    Expanded(
                      child: Text(
                        'Server Warnings (${result.warnings.length})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: Colors.amber.shade900,
                        ),
                      ),
                    ),
                  ],
                ),
                AppSpacing.gapXs,
                ...result.warnings.map(
                  (warning) => Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '• $warning',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.amber.shade900,
                        height: 1.3,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          AppSpacing.gapMd,
        ],

        // Actions
        AppButton(
          text: 'Done',
          onPressed: onDone,
        ),
        AppSpacing.gapSm,
        OutlinedButton(
          onPressed: onImportAnother,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(double.infinity, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text('Import Another File'),
        ),
      ],
    );
  }

  Widget _buildSummaryRow(
    BuildContext context, {
    required String title,
    required int created,
    required int skipped,
    required IconData icon,
  }) {
    final theme = Theme.of(context);

    return Row(
      children: [
        Icon(icon, size: 22, color: theme.colorScheme.primary),
        AppSpacing.gapMd,
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          alignment: WrapAlignment.end,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.green.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '+$created created',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: Colors.green.shade800,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (skipped > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '$skipped skipped',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

