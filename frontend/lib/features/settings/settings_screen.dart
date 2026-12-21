import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/utils/app_currency.dart';
import '../../core/widgets/app_card.dart';
import '../auth/auth_state.dart';

class SettingsScreen extends StatelessWidget {
  final AuthState? authState;

  const SettingsScreen({super.key, this.authState});

  @override
  Widget build(BuildContext context) {
    final themeState = ThemeProvider.of(context);
    final effectiveAuth = authState;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: SingleChildScrollView(
        padding: AppSpacing.paddingLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Appearance Section
            Text(
              'Appearance',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            AppSpacing.gapSm,
            AppCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(Icons.palette_outlined),
                title: const Text('Theme'),
                subtitle: Text(_getThemeModeName(themeState.themeMode)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showThemeModal(context),
              ),
            ),
            AppSpacing.gapLg,

            // Currencies Section
            Text(
              'Currencies',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            AppSpacing.gapSm,
            if (effectiveAuth != null)
              ListenableBuilder(
                listenable: effectiveAuth,
                builder: (context, _) {
                  final user = effectiveAuth.user;
                  final displayCode = user?.displayCurrency ?? AppCurrency.defaultCode;
                  final reportingCode = user?.reportingCurrency;
                  return _buildCurrencyCard(
                    context,
                    displayCode: displayCode,
                    reportingCode: reportingCode,
                    authState: effectiveAuth,
                  );
                },
              )
            else
              _buildCurrencyCard(
                context,
                displayCode: AppCurrency.defaultCode,
                reportingCode: null,
                authState: null,
              ),
            AppSpacing.gapLg,

            // Management Section
            Text(
              'Management',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            AppSpacing.gapSm,
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.payment_outlined),
                    title: const Text('Payment Methods'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      context.push('/profile/payment-methods');
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.category_outlined),
                    title: const Text('Categories'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      context.push('/profile/categories');
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.file_upload_outlined),
                    title: const Text('Import Historical Data'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      context.push('/profile/import-data');
                    },
                  ),
                ],
              ),
            ),
            AppSpacing.gapLg,

            // About Section
            Text(
              'About',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            AppSpacing.gapSm,
            AppCard(
              padding: EdgeInsets.zero,
              child: const Column(
                children: [
                  ListTile(
                    leading: Icon(Icons.info_outline),
                    title: Text('E TRACKER'),
                    subtitle: Text('Version 1.0.0+1'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrencyCard(
    BuildContext context, {
    required String displayCode,
    required String? reportingCode,
    required AuthState? authState,
  }) {
    final reportingLabel = reportingCode == null
        ? 'Same as display ($displayCode)'
        : '$reportingCode (${AppCurrency.symbolFor(reportingCode).trim()})';

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.payments_outlined),
            title: const Text('Display Currency'),
            subtitle: Text('$displayCode (${AppCurrency.symbolFor(displayCode).trim()})'),
            trailing: const Icon(Icons.chevron_right),
            onTap: authState == null
                ? null
                : () => _showCurrencyPicker(
                      context,
                      title: 'Select Display Currency',
                      selectedCode: displayCode,
                      onSelected: (code) => authState.updateCurrencyPreferences(
                        displayCurrency: code,
                      ),
                    ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.analytics_outlined),
            title: const Text('Reporting Currency'),
            subtitle: Text(reportingLabel),
            trailing: const Icon(Icons.chevron_right),
            onTap: authState == null
                ? null
                : () => _showCurrencyPicker(
                      context,
                      title: 'Select Reporting Currency',
                      selectedCode: reportingCode,
                      includeFollowDisplay: true,
                      displayCode: displayCode,
                      onSelected: (code) => authState.updateCurrencyPreferences(
                        reportingCurrency: code,
                        clearReportingCurrency: code == null,
                      ),
                    ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.currency_exchange),
            title: const Text('Exchange Rates'),
            subtitle: const Text('Sync rates or add manual fallback'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              context.push('/profile/exchange-rates');
            },
          ),
        ],
      ),
    );
  }

  void _showCurrencyPicker(
    BuildContext context, {
    required String title,
    required String? selectedCode,
    bool includeFollowDisplay = false,
    String displayCode = AppCurrency.defaultCode,
    required Future<bool> Function(String? code) onSelected,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (bottomSheetContext) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          maxChildSize: 0.9,
          builder: (context, scrollController) {
            return SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: AppSpacing.paddingMd,
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      children: [
                        if (includeFollowDisplay)
                          ListTile(
                            title: Text('Follow Display Currency ($displayCode)'),
                            trailing: selectedCode == null
                                ? Icon(Icons.check, color: Theme.of(context).colorScheme.primary)
                                : null,
                            onTap: () async {
                              Navigator.pop(bottomSheetContext);
                              final ok = await onSelected(null);
                              if (!ok && context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Failed to update reporting currency.')),
                                );
                              }
                            },
                          ),
                        ...AppCurrency.supportedCurrencies.map(
                          (option) => ListTile(
                            title: Text(option.displayLabel),
                            trailing: selectedCode == option.code
                                ? Icon(Icons.check, color: Theme.of(context).colorScheme.primary)
                                : null,
                            onTap: () async {
                              Navigator.pop(bottomSheetContext);
                              final ok = await onSelected(option.code);
                              if (!ok && context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Failed to update currency preference.')),
                                );
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  String _getThemeModeName(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'Light';
      case ThemeMode.dark:
        return 'Dark';
      case ThemeMode.system:
        return 'System';
    }
  }

  void _showThemeModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (bottomSheetContext) {
        final themeState = ThemeProvider.of(context);
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: AppSpacing.paddingMd,
                child: Text(
                  'Select Theme',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              ListTile(
                leading: const Icon(Icons.settings_system_daydream_outlined),
                title: const Text('System'),
                trailing: themeState.themeMode == ThemeMode.system
                    ? Icon(Icons.check, color: Theme.of(context).colorScheme.primary)
                    : null,
                onTap: () {
                  themeState.setThemeMode(ThemeMode.system);
                  Navigator.pop(bottomSheetContext);
                },
              ),
              ListTile(
                leading: const Icon(Icons.light_mode_outlined),
                title: const Text('Light'),
                trailing: themeState.themeMode == ThemeMode.light
                    ? Icon(Icons.check, color: Theme.of(context).colorScheme.primary)
                    : null,
                onTap: () {
                  themeState.setThemeMode(ThemeMode.light);
                  Navigator.pop(bottomSheetContext);
                },
              ),
              ListTile(
                leading: const Icon(Icons.dark_mode_outlined),
                title: const Text('Dark'),
                trailing: themeState.themeMode == ThemeMode.dark
                    ? Icon(Icons.check, color: Theme.of(context).colorScheme.primary)
                    : null,
                onTap: () {
                  themeState.setThemeMode(ThemeMode.dark);
                  Navigator.pop(bottomSheetContext);
                },
              ),
            ],
          ),
        );
      },
    );
  }
}
