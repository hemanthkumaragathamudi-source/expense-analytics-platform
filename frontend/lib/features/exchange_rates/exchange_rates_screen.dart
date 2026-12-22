import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/sync/app_data_sync.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/app_currency.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_text_field.dart';
import 'models/exchange_rate.dart';
import 'repositories/exchange_rates_repository.dart';

class ExchangeRatesScreen extends StatefulWidget {
  final ExchangeRatesRepository? repository;
  final String defaultBaseCurrency;

  const ExchangeRatesScreen({
    super.key,
    this.repository,
    this.defaultBaseCurrency = AppCurrency.defaultCode,
  });

  @override
  State<ExchangeRatesScreen> createState() => _ExchangeRatesScreenState();
}

class _ExchangeRatesScreenState extends State<ExchangeRatesScreen> {
  late final ExchangeRatesRepository _repository;
  List<ExchangeRateRecord> _rates = [];
  bool _isLoading = true;
  bool _isSyncing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? ExchangeRatesRepository();
    _loadRates();
  }

  Future<void> _loadRates() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final loaded = await _repository.getRates();
      if (!mounted) return;
      setState(() {
        _rates = loaded;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  Future<void> _syncRates() async {
    setState(() {
      _isSyncing = true;
      _error = null;
    });
    try {
      final synced = await _repository.syncRates(
        baseCurrency: widget.defaultBaseCurrency,
      );
      AppDataSync.instance.notifyCurrencyPreferencesChanged();
      await _loadRates();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Synced ${synced.length} exchange rates')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSyncing = false;
        });
      }
    }
  }

  Future<void> _showManualRateDialog() async {
    String base = AppCurrency.normalizeCode(widget.defaultBaseCurrency) == 'USD'
        ? 'USD'
        : 'USD';
    String quote = AppCurrency.normalizeCode(widget.defaultBaseCurrency);
    if (base == quote) {
      base = 'EUR';
    }
    final rateController = TextEditingController();
    DateTime selectedDate = DateTime.now();
    String? modalError;
    bool saving = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: AppSpacing.lg,
                right: AppSpacing.lg,
                top: AppSpacing.lg,
                bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Add Manual Exchange Rate',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Manual rates apply only to your account and override cached rates on or after the chosen date.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (modalError != null) ...[
                    Text(
                      modalError!,
                      style: TextStyle(color: Theme.of(context).colorScheme.error),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: base,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'From',
                            border: OutlineInputBorder(),
                          ),
                          items: AppCurrency.supportedCurrencies
                              .map(
                                (c) => DropdownMenuItem(
                                  value: c.code,
                                  child: Text('${c.code} (${c.symbol.trim()})'),
                                ),
                              )
                              .toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setModalState(() => base = val);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: quote,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'To',
                            border: OutlineInputBorder(),
                          ),
                          items: AppCurrency.supportedCurrencies
                              .map(
                                (c) => DropdownMenuItem(
                                  value: c.code,
                                  child: Text('${c.code} (${c.symbol.trim()})'),
                                ),
                              )
                              .toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setModalState(() => quote = val);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    labelText: 'Rate (1 $base = ? $quote)',
                    controller: rateController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Effective Date'),
                    subtitle: Text(DateFormat('yyyy-MM-dd').format(selectedDate)),
                    trailing: const Icon(Icons.calendar_today),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: selectedDate,
                        firstDate: DateTime(2000),
                        lastDate: DateTime.now(),
                      );
                      if (picked != null) {
                        setModalState(() => selectedDate = picked);
                      }
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppButton(
                    text: 'Save Rate',
                    isLoading: saving,
                    onPressed: saving
                        ? null
                        : () async {
                            final parsedRate = double.tryParse(rateController.text.trim());
                            if (parsedRate == null || parsedRate <= 0) {
                              setModalState(() => modalError = 'Enter a positive exchange rate.');
                              return;
                            }
                            if (base == quote) {
                              setModalState(() => modalError = 'From and To currencies must differ.');
                              return;
                            }
                            setModalState(() {
                              saving = true;
                              modalError = null;
                            });
                            try {
                              await _repository.upsertManualRate(
                                baseCurrency: base,
                                quoteCurrency: quote,
                                rate: parsedRate,
                                rateDate: selectedDate,
                              );
                              AppDataSync.instance.notifyCurrencyPreferencesChanged();
                              if (sheetContext.mounted) {
                                Navigator.pop(sheetContext);
                              }
                              await _loadRates();
                            } catch (e) {
                              setModalState(() {
                                saving = false;
                                modalError = e.toString().replaceFirst('Exception: ', '');
                              });
                            }
                          },
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    rateController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Exchange Rates'),
        actions: [
          IconButton(
            tooltip: 'Sync ECB/Frankfurter rates',
            icon: _isSyncing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync),
            onPressed: _isSyncing ? null : _syncRates,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showManualRateDialog,
        icon: const Icon(Icons.add),
        label: const Text('Manual Rate'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadRates,
              child: ListView(
                padding: AppSpacing.paddingMd,
                children: [
                  if (_error != null) ...[
                    Card(
                      child: Padding(
                        padding: AppSpacing.paddingMd,
                        child: Text(
                          _error!,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  Card(
                    child: Padding(
                      padding: AppSpacing.paddingMd,
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              'Analytics use cached historical rates (within 14 days). Sync online rates or add a personal fallback rate here.',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (_rates.isEmpty)
                    Card(
                      child: Padding(
                        padding: AppSpacing.paddingLg,
                        child: Column(
                          children: [
                            Text(
                              'No cached exchange rates yet.',
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            AppButton(
                              text: 'Sync Latest Rates',
                              isLoading: _isSyncing,
                              onPressed: _isSyncing ? null : _syncRates,
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    ..._rates.map(
                      (rate) => Card(
                        child: ListTile(
                          title: Text(
                            '1 ${rate.baseCurrency} = ${rate.rate.toStringAsFixed(6)} ${rate.quoteCurrency}',
                            style: AppTypography.monoStyle(
                              theme.textTheme.bodyLarge,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            '${DateFormat('yyyy-MM-dd').format(rate.rateDate)} • ${rate.isManual ? 'Personal manual rate' : rate.source}',
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 80),
                ],
              ),
            ),
    );
  }
}
