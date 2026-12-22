import 'package:flutter/material.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/app_currency.dart';
import '../../../core/widgets/app_button.dart';
import '../../transactions/models/category.dart';
import '../models/budget.dart';

class BudgetFormModal extends StatefulWidget {
  final Budget? budget;
  final List<Category> categories;
  final DateTime currentMonth;
  final String initialCurrency;
  final Future<bool> Function(int categoryId, double amount, int month, int year)? onSave;
  final Future<bool> Function(int categoryId, double amount, String currency, int month, int year)?
      onSaveWithCurrency;

  const BudgetFormModal({
    super.key,
    this.budget,
    required this.categories,
    required this.currentMonth,
    this.initialCurrency = AppCurrency.defaultCode,
    this.onSave,
    this.onSaveWithCurrency,
  }) : assert(onSave != null || onSaveWithCurrency != null);

  @override
  State<BudgetFormModal> createState() => _BudgetFormModalState();
}

class _BudgetFormModalState extends State<BudgetFormModal> {
  final _formKey = GlobalKey<FormState>();

  late int? _selectedCategoryId;
  late TextEditingController _amountController;
  late String _selectedCurrency;
  late int _selectedMonth;
  late int _selectedYear;
  bool _isSubmitting = false;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    _selectedCategoryId = widget.budget?.categoryId;
    _amountController = TextEditingController(
      text: widget.budget != null ? widget.budget!.amount.toString() : '',
    );
    _selectedCurrency = AppCurrency.normalizeCode(
      widget.budget?.currency ?? widget.initialCurrency,
    );
    _selectedMonth = widget.budget?.month ?? widget.currentMonth.month;
    _selectedYear = widget.budget?.year ?? widget.currentMonth.year;
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  String _cleanError(Object error) {
    final text = error.toString();
    if (text.startsWith('Exception: ')) {
      return text.substring('Exception: '.length);
    }
    return text;
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;

    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_selectedCategoryId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a category')),
      );
      return;
    }

    final amount = double.tryParse(_amountController.text);
    if (amount == null || amount < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid positive amount')),
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });

    try {
      final bool success;
      if (widget.onSaveWithCurrency != null) {
        success = await widget.onSaveWithCurrency!(
          _selectedCategoryId!,
          amount,
          _selectedCurrency,
          _selectedMonth,
          _selectedYear,
        );
      } else {
        success = await widget.onSave!(
          _selectedCategoryId!,
          amount,
          _selectedMonth,
          _selectedYear,
        );
      }
      if (!mounted) return;

      if (success) {
        Navigator.of(context).pop();
      } else {
        setState(() {
          _isSubmitting = false;
          _submitError = 'Failed to save budget. Please try again.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _submitError = _cleanError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Only allow selecting expense categories for budgets
    final expenseCategories = widget.categories.where((c) => c.type == 'EXPENSE').toList();

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: AppSpacing.lg,
        right: AppSpacing.lg,
        top: AppSpacing.lg,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.budget == null ? 'Create Budget' : 'Edit Budget',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.lg),

              if (_submitError != null) ...[
                Container(
                  padding: AppSpacing.paddingMd,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.error.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.error.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    _submitError!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
              ],

              DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: _selectedCategoryId,
                decoration: const InputDecoration(
                  labelText: 'Category',
                  border: OutlineInputBorder(),
                ),
                items: expenseCategories.map((cat) {
                  return DropdownMenuItem(
                    value: cat.id,
                    child: Text(
                      cat.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: _isSubmitting
                    ? null
                    : (value) {
                        setState(() {
                          _selectedCategoryId = value;
                        });
                      },
                validator: (value) {
                  if (value == null) {
                    return 'Please select a category';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),

              TextFormField(
                controller: _amountController,
                decoration: InputDecoration(
                  labelText: 'Amount',
                  border: const OutlineInputBorder(),
                  prefixText: AppCurrency.inputPrefixFor(_selectedCurrency),
                ),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Please enter an amount';
                  }
                  final amount = double.tryParse(value);
                  if (amount == null) {
                    return 'Please enter a valid number';
                  }
                  if (amount < 0) {
                    return 'Amount must be greater than or equal to 0';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),

              DropdownButtonFormField<String>(
                initialValue: AppCurrency.optionFor(_selectedCurrency)?.code ?? AppCurrency.defaultCode,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Currency',
                  border: OutlineInputBorder(),
                ),
                items: AppCurrency.supportedCurrencies.map((c) {
                  return DropdownMenuItem<String>(
                    value: c.code,
                    child: Text(
                      c.displayLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: (value) {
                  if (value != null) {
                    setState(() {
                      _selectedCurrency = value;
                    });
                  }
                },
              ),
              const SizedBox(height: AppSpacing.md),

              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: _selectedMonth,
                      decoration: const InputDecoration(
                        labelText: 'Month',
                        border: OutlineInputBorder(),
                      ),
                      items: List.generate(12, (index) {
                        return DropdownMenuItem(
                          value: index + 1,
                          child: Text((index + 1).toString()),
                        );
                      }),
                      onChanged: (value) {
                        if (value != null) {
                          setState(() {
                            _selectedMonth = value;
                          });
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: TextFormField(
                      initialValue: _selectedYear.toString(),
                      decoration: const InputDecoration(
                        labelText: 'Year',
                        border: OutlineInputBorder(),
                      ),
                      keyboardType: TextInputType.number,
                      onChanged: (value) {
                        final year = int.tryParse(value);
                        if (year != null) {
                          _selectedYear = year;
                        }
                      },
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter a year';
                        }
                        final year = int.tryParse(value);
                        if (year == null || year < 1900 || year > 2100) {
                          return 'Valid year required';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),

              AppButton(
                text: 'Save',
                isLoading: _isSubmitting,
                onPressed: _isSubmitting ? null : _submit,
              ),
              const SizedBox(height: AppSpacing.lg),
            ],
          ),
        ),
      ),
    );
  }
}
