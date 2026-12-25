import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/app_currency.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../models/historical_import_preview.dart';

class ImportPreviewCard extends StatelessWidget {
  final HistoricalImportPreview preview;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;
  final bool isLoading;
  final String displayCurrency;
  final bool confirmMissingCurrency;
  final ValueChanged<bool>? onConfirmMissingCurrencyChanged;

  const ImportPreviewCard({
    super.key,
    required this.preview,
    required this.onConfirm,
    required this.onCancel,
    this.isLoading = false,
    this.displayCurrency = AppCurrency.defaultCode,
    this.confirmMissingCurrency = false,
    this.onConfirmMissingCurrencyChanged,
  });

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('yyyy-MM-dd');
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // File Information Header
        AppCard(
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.description_outlined,
                  color: theme.colorScheme.onPrimaryContainer,
                  size: 28,
                ),
              ),
              AppSpacing.gapMd,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      preview.fileName,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    AppSpacing.gapXs,
                    Text(
                      'Size: ${_formatFileSize(preview.fileSizeBytes)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        AppSpacing.gapMd,

        // Data Breakdown Grid
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Data to Import',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              AppSpacing.gapMd,

              // Categories Row
              _buildMetricTile(
                context,
                icon: Icons.category_outlined,
                title: 'Categories',
                count: '${preview.categoriesCount}',
                subtitle:
                    '${preview.expenseCategoriesCount} Expense, ${preview.incomeCategoriesCount} Income',
              ),
              const Divider(height: 24),

              // Budgets Row
              _buildMetricTile(
                context,
                icon: Icons.account_balance_wallet_outlined,
                title: 'Budgets',
                count: '${preview.budgetsCount}',
                subtitle: _buildBudgetSubtitle(),
              ),
              const Divider(height: 24),

              // Transactions Row
              _buildMetricTile(
                context,
                icon: Icons.receipt_long_outlined,
                title: 'Transactions',
                count: '${preview.transactionsCount}',
                subtitle: _buildTransactionsSubtitle(),
              ),

              if (preview.earliestTransactionDate != null &&
                  preview.latestTransactionDate != null) ...[
                const Divider(height: 24),
                Row(
                  children: [
                    Icon(
                      Icons.calendar_today_outlined,
                      size: 20,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                    AppSpacing.gapSm,
                    Expanded(
                      child: Text(
                        'Date Range: ${dateFormat.format(preview.earliestTransactionDate!)} to ${dateFormat.format(preview.latestTransactionDate!)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        AppSpacing.gapMd,

        // Security and Scope Notice
        Container(
          padding: AppSpacing.paddingMd,
          decoration: BoxDecoration(
            color: theme.colorScheme.primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: theme.colorScheme.primary.withValues(alpha: 0.3),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.shield_outlined,
                color: theme.colorScheme.primary,
                size: 22,
              ),
              AppSpacing.gapSm,
              Expanded(
                child: Text(
                  'Account Security Notice: Users and system payment methods are not imported. All imported categories, budgets, and transactions will belong exclusively to your authenticated account.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
        AppSpacing.gapMd,

        // Client Warnings (if any)
        if (preview.clientWarnings.isNotEmpty) ...[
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
                        'Payload Notes',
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
                ...preview.clientWarnings.map(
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

        // Missing Currency Confirmation (required when legacy records omit currency)
        if (preview.requiresCurrencyConfirmation) ...[
          Material(
            color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: theme.colorScheme.outlineVariant),
            ),
            clipBehavior: Clip.antiAlias,
            child: CheckboxListTile(
              value: confirmMissingCurrency,
              onChanged: isLoading
                  ? null
                  : (checked) => onConfirmMissingCurrencyChanged?.call(checked ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                'Assign ${preview.missingCurrencyRecordsCount} missing-currency record(s) to $displayCurrency',
                style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                'Required before import: existing files without currency are never guessed automatically.',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
          AppSpacing.gapMd,
        ],

        // Action Buttons
        AppButton(
          text: 'Confirm and Import',
          isLoading: isLoading,
          onPressed: (preview.isEmpty ||
                  (preview.requiresCurrencyConfirmation && !confirmMissingCurrency))
              ? null
              : onConfirm,
        ),
        AppSpacing.gapSm,
        OutlinedButton(
          onPressed: isLoading ? null : onCancel,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(double.infinity, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text('Cancel & Select Different File'),
        ),
      ],
    );
  }

  String _buildBudgetSubtitle() {
    if (preview.budgetTotalsByCurrency.isEmpty) {
      return 'Monthly category budget caps';
    }
    final parts = preview.budgetTotalsByCurrency.entries
        .map((e) => e.key == 'UNSPECIFIED'
            ? '${e.value.toStringAsFixed(2)} (unspecified currency)'
            : AppCurrency.format(e.value, currency: e.key))
        .toList();
    return 'Monthly caps: ${parts.join(' • ')}';
  }

  String _buildTransactionsSubtitle() {
    if (preview.expenseTotalsByCurrency.isEmpty &&
        preview.incomeTotalsByCurrency.isEmpty) {
      return '${preview.expenseTransactionsCount} Expense (${AppCurrency.format(preview.totalExpenseAmount)})\n${preview.incomeTransactionsCount} Income (${AppCurrency.format(preview.totalIncomeAmount)})';
    }

    final expenseLines = preview.expenseTotalsByCurrency.entries
        .map((e) => e.key == 'UNSPECIFIED'
            ? '${e.value.toStringAsFixed(2)} (unspecified)'
            : AppCurrency.format(e.value, currency: e.key))
        .join(', ');
    final incomeLines = preview.incomeTotalsByCurrency.entries
        .map((e) => e.key == 'UNSPECIFIED'
            ? '${e.value.toStringAsFixed(2)} (unspecified)'
            : AppCurrency.format(e.value, currency: e.key))
        .join(', ');

    final expDisplay = expenseLines.isEmpty
        ? AppCurrency.format(preview.totalExpenseAmount)
        : expenseLines;
    final incDisplay = incomeLines.isEmpty
        ? AppCurrency.format(preview.totalIncomeAmount)
        : incomeLines;
    return '${preview.expenseTransactionsCount} Expense ($expDisplay)\n${preview.incomeTransactionsCount} Income ($incDisplay)';
  }

  Widget _buildMetricTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String count,
    required String subtitle,
  }) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 24,
          color: theme.colorScheme.primary,
        ),
        AppSpacing.gapMd,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  AppSpacing.gapSm,
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      count,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              AppSpacing.gapXs,
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

