import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/app_currency.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_text_field.dart';
import 'states/transaction_form_state.dart';
import '../auth/auth_state.dart';
import 'models/transaction.dart';

class TransactionFormScreen extends StatefulWidget {
  final AuthState authState;
  final Transaction? transaction;
  final TransactionFormState? formState;

  const TransactionFormScreen({
    super.key,
    required this.authState,
    this.transaction,
    this.formState,
  });

  @override
  State<TransactionFormScreen> createState() => _TransactionFormScreenState();
}

class _TransactionFormScreenState extends State<TransactionFormScreen> {
  TransactionFormState? _formState;
  final _formKey = GlobalKey<FormState>();

  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _notesController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final user = widget.authState.user;
    if (widget.formState != null) {
      _formState = widget.formState;
    } else if (user != null) {
      _formState = TransactionFormState(
        userId: user.id,
        initialTransaction: widget.transaction,
      );
      _formState!.setDefaultCurrency(
        widget.transaction?.currency ?? user.displayCurrency,
      );
      _formState!.loadData();
    }

    if (widget.transaction != null) {
      _amountController.text = widget.transaction!.amount.toString();
      _descriptionController.text = widget.transaction!.description ?? '';
      _notesController.text = widget.transaction!.notes ?? '';
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    _notesController.dispose();
    if (widget.formState == null) {
      _formState?.dispose();
    }
    super.dispose();
  }

  Future<void> _selectDate(BuildContext context) async {
    final formState = _formState;
    if (formState == null) return;

    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: formState.date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2101),
    );
    if (picked != null && picked != formState.date) {
      formState.setDate(picked);
    }
  }

  void _save() async {
    final formState = _formState;
    if (formState == null) return;

    if (_formKey.currentState!.validate()) {
      formState.setDescription(_descriptionController.text);
      formState.setNotes(_notesController.text);

      final success = await formState.save();
      if (success && mounted) {
        context.pop(true); // Return true to indicate success
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.transaction != null;
    final formState = _formState;

    if (formState == null) {
      return Scaffold(
        appBar: AppBar(
          title: Text(isEditing ? 'Edit Transaction' : 'Add Transaction'),
        ),
        body: Center(
          child: Padding(
            padding: AppSpacing.paddingLg,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.lock_outline,
                  size: 48,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Authentication required',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'User session is currently unavailable. Please sign in again.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.lg),
                AppButton(
                  text: 'Sign In Again',
                  onPressed: () => widget.authState.logout(),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextButton(
                  onPressed: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go('/transactions');
                    }
                  },
                  child: const Text('Go Back'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Edit Transaction' : 'Add Transaction'),
      ),
      body: ListenableBuilder(
        listenable: formState,
        builder: (context, _) {
          if (formState.isLoadingData) {
            return const Center(child: CircularProgressIndicator());
          }

          return SingleChildScrollView(
            padding: AppSpacing.paddingLg,
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (formState.error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: Text(
                        formState.error!,
                        style: TextStyle(color: Theme.of(context).colorScheme.error),
                      ),
                    ),

                  // Transaction Type Segmented Control
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'EXPENSE', label: Text('Expense')),
                        ButtonSegment(value: 'INCOME', label: Text('Income')),
                      ],
                      selected: {formState.transactionType},
                      onSelectionChanged: (Set<String> newSelection) {
                        formState.setTransactionType(newSelection.first);
                      },
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  AppTextField(
                    labelText: 'Amount',
                    controller: _amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    prefixText: AppCurrency.inputPrefixFor(formState.currency),
                    validator: (value) {
                      if (value == null || value.isEmpty) return 'Please enter an amount';
                      final val = double.tryParse(value);
                      if (val == null || val <= 0) return 'Please enter a valid amount greater than 0';
                      return null;
                    },
                    onChanged: (value) {
                      final val = double.tryParse(value);
                      if (val != null) formState.setAmount(val);
                    },
                  ),

                  // Currency Dropdown
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Currency',
                      filled: true,
                      fillColor: Theme.of(context).colorScheme.surface,
                    ),
                    initialValue: AppCurrency.optionFor(formState.currency)?.code ?? AppCurrency.defaultCode,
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
                    onChanged: (val) {
                      if (val != null) {
                        formState.setCurrency(val);
                      }
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),

                  // Category Dropdown
                  DropdownButtonFormField<int>(
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Category',
                      filled: true,
                      fillColor: Theme.of(context).colorScheme.surface,
                    ),
                    initialValue: formState.categoryId,
                    items: formState.categories.map((c) {
                      return DropdownMenuItem<int>(
                        value: c.id,
                        child: Text(
                          c.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: (val) => formState.setCategoryId(val),
                    validator: (value) => value == null ? 'Please select a category' : null,
                  ),
                  const SizedBox(height: AppSpacing.md),

                  // Date Picker
                  InkWell(
                    onTap: () => _selectDate(context),
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'Date',
                        filled: true,
                        fillColor: Theme.of(context).colorScheme.surface,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(DateFormat('MMM d, yyyy').format(formState.date)),
                          const Icon(Icons.calendar_today, size: 20),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),

                  AppTextField(
                    labelText: 'Description (Optional)',
                    controller: _descriptionController,
                  ),

                  // Payment Method Dropdown (Optional)
                  DropdownButtonFormField<int>(
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Payment Method (Optional)',
                      filled: true,
                      fillColor: Theme.of(context).colorScheme.surface,
                    ),
                    initialValue: formState.paymentMethodId,
                    items: [
                      const DropdownMenuItem<int>(
                        value: null,
                        child: Text('None'),
                      ),
                      ...formState.paymentMethods.map((pm) {
                        return DropdownMenuItem<int>(
                          value: pm.id,
                          child: Text(
                            pm.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }),
                    ],
                    onChanged: (val) => formState.setPaymentMethodId(val),
                  ),
                  const SizedBox(height: AppSpacing.md),

                  AppTextField(
                    labelText: 'Notes (Optional)',
                    controller: _notesController,
                    keyboardType: TextInputType.multiline,
                  ),

                  const SizedBox(height: AppSpacing.xl),
                  AppButton(
                    text: isEditing ? 'Save Changes' : 'Add Transaction',
                    onPressed: _save,
                    isLoading: formState.isSaving,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
