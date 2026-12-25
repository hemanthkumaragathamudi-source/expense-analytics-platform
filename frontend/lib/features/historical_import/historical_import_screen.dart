import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/app_currency.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../auth/auth_state.dart';
import 'states/historical_import_state.dart';
import 'widgets/import_preview_card.dart';
import 'widgets/import_summary_card.dart';

class HistoricalImportScreen extends StatefulWidget {
  final HistoricalImportState? state;
  final AuthState? authState;

  const HistoricalImportScreen({super.key, this.state, this.authState});

  @override
  State<HistoricalImportScreen> createState() => _HistoricalImportScreenState();
}

class _HistoricalImportScreenState extends State<HistoricalImportScreen> {
  late final HistoricalImportState _state;
  final TextEditingController _rawJsonController = TextEditingController();
  bool _isPasteExpanded = false;

  @override
  void initState() {
    super.initState();
    _state = widget.state ?? HistoricalImportState();
  }

  @override
  void dispose() {
    _rawJsonController.dispose();
    if (widget.state == null) {
      _state.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Historical Data Import'),
      ),
      body: ListenableBuilder(
        listenable: _state,
        builder: (context, _) {
          return SingleChildScrollView(
            padding: AppSpacing.paddingLg,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildStepHeader(context),
                AppSpacing.gapLg,
                _buildCurrentStepContent(context),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildStepHeader(BuildContext context) {
    final theme = Theme.of(context);
    final status = _state.status;

    int currentStep = 1;
    if (status == ImportStateStatus.previewReady ||
        status == ImportStateStatus.uploading) {
      currentStep = 2;
    } else if (status == ImportStateStatus.success) {
      currentStep = 3;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 460;
        final chevronSize = isCompact ? 16.0 : 18.0;
        final chevronColor = theme.colorScheme.onSurface.withValues(alpha: 0.3);

        Widget buildStepItem({
          required int stepNumber,
          required String label,
          required bool isActive,
          required bool isCompleted,
        }) {
          final indicator = _buildStepIndicator(
            context,
            stepNumber: stepNumber,
            label: label,
            isActive: isActive,
            isCompleted: isCompleted,
            stacked: isCompact,
          );
          return isCompact ? Expanded(child: indicator) : Flexible(child: indicator);
        }

        Widget buildChevron() {
          return Padding(
            padding: EdgeInsets.symmetric(horizontal: isCompact ? 2 : 4),
            child: Icon(
              Icons.chevron_right,
              size: chevronSize,
              color: chevronColor,
            ),
          );
        }

        return AppCard(
          padding: EdgeInsets.symmetric(
            horizontal: isCompact ? 12 : 16,
            vertical: 12,
          ),
          child: Row(
            mainAxisAlignment: isCompact
                ? MainAxisAlignment.spaceBetween
                : MainAxisAlignment.spaceAround,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              buildStepItem(
                stepNumber: 1,
                label: '1. Select File',
                isActive: currentStep == 1,
                isCompleted: currentStep > 1,
              ),
              buildChevron(),
              buildStepItem(
                stepNumber: 2,
                label: '2. Review & Confirm',
                isActive: currentStep == 2,
                isCompleted: currentStep > 2,
              ),
              buildChevron(),
              buildStepItem(
                stepNumber: 3,
                label: '3. Complete',
                isActive: currentStep == 3,
                isCompleted: false,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStepIndicator(
    BuildContext context, {
    required int stepNumber,
    required String label,
    required bool isActive,
    required bool isCompleted,
    bool stacked = false,
  }) {
    final theme = Theme.of(context);
    final successColor = AppColors.income(context);
    final onSuccessColor = AppColors.onSuccess(context);
    Color circleColor;
    Color textColor;

    if (isCompleted) {
      circleColor = successColor;
      textColor = theme.colorScheme.onSurface;
    } else if (isActive) {
      circleColor = theme.colorScheme.primary;
      textColor = theme.colorScheme.primary;
    } else {
      circleColor = theme.colorScheme.outline;
      textColor = theme.colorScheme.onSurfaceVariant;
    }

    final circle = Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: isCompleted ? successColor : (isActive ? circleColor : Colors.transparent),
        shape: BoxShape.circle,
        border: Border.all(color: circleColor, width: 2),
      ),
      child: Center(
        child: isCompleted
            ? Icon(Icons.check, size: 14, color: onSuccessColor)
            : Text(
                '$stepNumber',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: isActive ? theme.colorScheme.onPrimary : theme.colorScheme.onSurfaceVariant,
                ),
              ),
      ),
    );

    final labelStyle = theme.textTheme.bodySmall?.copyWith(
      fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
      color: textColor,
      height: 1.2,
    );

    if (stacked) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          circle,
          const SizedBox(height: 6),
          Text(
            label,
            style: labelStyle,
            textAlign: TextAlign.center,
          ),
        ],
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        circle,
        AppSpacing.gapXs,
        Flexible(
          child: Text(
            label,
            style: labelStyle,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildCurrentStepContent(BuildContext context) {
    switch (_state.status) {
      case ImportStateStatus.initial:
        return _buildInitialView(context);

      case ImportStateStatus.validating:
        return _buildLoadingView(
          context,
          title: 'Validating Data...',
          subtitle: 'Reading JSON file and analyzing schema integrity.',
        );

      case ImportStateStatus.previewReady:
        return ImportPreviewCard(
          preview: _state.preview!,
          isLoading: false,
          displayCurrency: widget.authState?.displayCurrency ?? AppCurrency.defaultCode,
          confirmMissingCurrency: _state.confirmUseDisplayCurrency,
          onConfirmMissingCurrencyChanged: (val) => _state.setConfirmUseDisplayCurrency(val),
          onConfirm: () => _state.confirmAndImport(),
          onCancel: () => _state.clearPreview(),
        );

      case ImportStateStatus.uploading:
        return _buildLoadingView(
          context,
          title: 'Importing Historical Data...',
          subtitle: 'Executing atomic transaction and verifying duplicates.',
        );

      case ImportStateStatus.success:
        return ImportSummaryCard(
          result: _state.result!,
          onDone: () => context.pop(),
          onImportAnother: () {
            _rawJsonController.clear();
            _state.reset();
          },
        );

      case ImportStateStatus.error:
        return _buildErrorView(context);
    }
  }

  Widget _buildInitialView(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Intro Hero Card
        AppCard(
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.file_upload_outlined,
                  size: 40,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
              AppSpacing.gapMd,
              Text(
                'Import Historical Records',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              AppSpacing.gapSm,
              Text(
                'Seamlessly bring past expense categories, monthly budgets, and transaction records into your account from a JSON file.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                  height: 1.4,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        AppSpacing.gapLg,

        // Primary Action: File Picker
        AppButton(
          text: 'Select JSON File',
          onPressed: () => _state.pickAndProcessFile(),
        ),
        AppSpacing.gapLg,

        // Fallback: Paste Raw JSON Option
        AppCard(
          padding: EdgeInsets.zero,
          child: Theme(
            data: theme.copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              initiallyExpanded: _isPasteExpanded,
              onExpansionChanged: (expanded) {
                setState(() => _isPasteExpanded = expanded);
              },
              leading: const Icon(Icons.code_outlined),
              title: const Text('Or paste JSON directly'),
              children: [
                Padding(
                  padding: AppSpacing.paddingMd,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _rawJsonController,
                        maxLines: 8,
                        decoration: InputDecoration(
                          hintText: 'Paste valid JSON structure here...',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          filled: true,
                          fillColor: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
                        ),
                        style: AppTypography.monoStyle(
                          theme.textTheme.bodySmall?.copyWith(fontSize: 12),
                        ),
                      ),
                      AppSpacing.gapMd,
                      AppButton(
                        text: 'Validate and Preview',
                        onPressed: () {
                          final text = _rawJsonController.text.trim();
                          if (text.isNotEmpty) {
                            _state.processRawJson(text);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLoadingView(
    BuildContext context, {
    required String title,
    required String subtitle,
  }) {
    final theme = Theme.of(context);

    return AppCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
        child: Column(
          children: [
            const CircularProgressIndicator(),
            AppSpacing.gapLg,
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            AppSpacing.gapSm,
            Text(
              subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorView(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Column(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.error_outline,
                  color: theme.colorScheme.onErrorContainer,
                  size: 36,
                ),
              ),
              AppSpacing.gapMd,
              Text(
                'Import Error',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.error,
                ),
              ),
              AppSpacing.gapSm,
              Container(
                width: double.infinity,
                padding: AppSpacing.paddingMd,
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: theme.colorScheme.error.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  _state.errorMessage ?? 'An unexpected error occurred.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onErrorContainer,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
        AppSpacing.gapLg,
        if (_state.preview != null) ...[
          AppButton(
            text: 'Try Importing Again',
            onPressed: () => _state.confirmAndImport(),
          ),
          AppSpacing.gapSm,
        ],
        OutlinedButton(
          onPressed: () => _state.reset(),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(double.infinity, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text('Select a Different File'),
        ),
      ],
    );
  }
}
