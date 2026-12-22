import 'dart:convert';
import '../../../core/utils/app_currency.dart';
import '../models/historical_import_preview.dart';

class HistoricalImportValidationException implements Exception {
  final String message;
  HistoricalImportValidationException(this.message);

  @override
  String toString() => message;
}

class HistoricalImportAdapter {
  static final RegExp _isoDateRegex = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
  static final RegExp _decimalRegex = RegExp(r'^[+]?(\d*)(?:\.(\d*))?(?:[eE]([+-]?\d+))?$');

  const HistoricalImportAdapter();

  DateTime _parseStrictIsoDate(String dateRaw, int index) {
    final match = _isoDateRegex.firstMatch(dateRaw);
    if (match == null) {
      throw HistoricalImportValidationException(
        "Transaction at index $index has invalid date '$dateRaw'. Expected YYYY-MM-DD.",
      );
    }

    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);

    if (month < 1 || month > 12 || day < 1 || day > 31) {
      throw HistoricalImportValidationException(
        "Transaction at index $index has invalid date '$dateRaw'. Month or day is out of range.",
      );
    }

    final parsed = DateTime(year, month, day);
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      throw HistoricalImportValidationException(
        "Transaction at index $index has invalid calendar date '$dateRaw'.",
      );
    }

    return parsed;
  }

  bool _roundsBelowMinimumCent(String rawText) {
    final match = _decimalRegex.firstMatch(rawText.trim());
    if (match == null) {
      return false;
    }

    final intPart = match.group(1) ?? '';
    final fracPart = match.group(2) ?? '';
    final expStr = match.group(3);
    if (intPart.isEmpty && fracPart.isEmpty) {
      return true;
    }

    final exp = expStr != null ? int.parse(expStr) : 0;
    final sig = (intPart + fracPart).replaceFirst(RegExp(r'^0+'), '');
    if (sig.isEmpty) {
      return true;
    }

    final order = (sig.length - 1) + exp - fracPart.length;
    if (order > -3) {
      return false;
    }
    if (order < -3) {
      return true;
    }

    final leadingDigit = int.parse(sig[0]);
    return leadingDigit < 5;
  }

  double _validateAmount(dynamic amountRaw, String entityLabel) {
    if (amountRaw == null || amountRaw is bool) {
      throw HistoricalImportValidationException(
        "$entityLabel has an invalid 'amount'.",
      );
    }

    final double? parsedAmount;
    final String rawRepresentation;
    if (amountRaw is num) {
      parsedAmount = amountRaw.toDouble();
      rawRepresentation = amountRaw.toString();
    } else {
      rawRepresentation = amountRaw.toString().trim();
      parsedAmount = double.tryParse(rawRepresentation);
    }

    if (parsedAmount == null || !parsedAmount.isFinite) {
      throw HistoricalImportValidationException(
        "$entityLabel has an invalid 'amount'.",
      );
    }

    if (parsedAmount <= 0.0) {
      throw HistoricalImportValidationException(
        "$entityLabel has non-positive amount $parsedAmount.",
      );
    }

    if (_roundsBelowMinimumCent(rawRepresentation)) {
      throw HistoricalImportValidationException(
        "$entityLabel amount must be at least 0.01 after rounding to two decimal places.",
      );
    }

    return parsedAmount;
  }

  String _formatJsonSyntaxError(FormatException exception, String source) {
    final rawMessage = exception.message.trim();
    final detail = rawMessage.endsWith('.')
        ? rawMessage.substring(0, rawMessage.length - 1)
        : rawMessage;
    final cleanDetail = detail.isEmpty ? 'Malformed JSON syntax' : detail;

    final offset = exception.offset;
    if (offset != null && offset >= 0 && offset <= source.length) {
      int line = 1;
      int character = 1;
      for (int i = 0; i < offset; i++) {
        final codeUnit = source.codeUnitAt(i);
        if (codeUnit == 0x0A) {
          line++;
          character = 1;
        } else if (codeUnit == 0x0D) {
          if (i + 1 < offset && source.codeUnitAt(i + 1) == 0x0A) {
            continue;
          }
          line++;
          character = 1;
        } else {
          character++;
        }
      }
      return 'Invalid JSON format: $cleanDetail (line $line, character $character).';
    }

    return 'Invalid JSON format: $cleanDetail.';
  }

  HistoricalImportPreview processJson(
    String jsonString, {
    required String fileName,
    required int fileSizeBytes,
  }) {
    final trimmed = jsonString.trim();
    if (trimmed.isEmpty) {
      throw HistoricalImportValidationException('The selected file is empty.');
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(trimmed);
    } on FormatException catch (e) {
      throw HistoricalImportValidationException(
        _formatJsonSyntaxError(e, trimmed),
      );
    } catch (_) {
      throw HistoricalImportValidationException(
        'Invalid JSON format. Please ensure the file contains valid JSON.',
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw HistoricalImportValidationException(
        'Invalid JSON structure. Root must be a JSON object containing categories, budgets, or transactions.',
      );
    }

    final root = decoded;
    final List<String> clientWarnings = [];

    // Check for administrative sections and omit them
    if (root.containsKey('users')) {
      clientWarnings.add(
        "Administrative section 'users' was detected and excluded. Data will only be imported for your authenticated account.",
      );
    }

    if (root.containsKey('payment_methods')) {
      clientWarnings.add(
        "Administrative section 'payment_methods' was detected and excluded. Transactions will map to your existing payment methods.",
      );
    }

    String? parseOptionalCurrency(Object? raw, String contextLabel) {
      if (raw == null) return null;
      final code = raw.toString().trim().toUpperCase();
      if (code.isEmpty) return null;
      if (AppCurrency.optionFor(code) == null) {
        throw HistoricalImportValidationException(
          "$contextLabel has unsupported currency '$code'.",
        );
      }
      return code;
    }

    final String? topDefaultCurrency = parseOptionalCurrency(
      root['default_currency'],
      'Top-level default_currency',
    );
    final Set<String> currenciesPresent = {};
    int missingCurrencyRecordsCount = 0;
    final Map<String, double> budgetTotalsByCurrency = {};
    final Map<String, double> expenseTotalsByCurrency = {};
    final Map<String, double> incomeTotalsByCurrency = {};

    // 1. Categories
    final List<Map<String, dynamic>> adaptedCategories = [];
    int expenseCategoriesCount = 0;
    int incomeCategoriesCount = 0;

    if (root.containsKey('categories')) {
      final categoriesRaw = root['categories'];
      if (categoriesRaw is! List) {
        throw HistoricalImportValidationException(
          "'categories' section must be a list of category objects.",
        );
      }

      for (var i = 0; i < categoriesRaw.length; i++) {
        final item = categoriesRaw[i];
        if (item is! Map<String, dynamic>) {
          throw HistoricalImportValidationException(
            "Category at index $i is not a valid JSON object.",
          );
        }

        final name = item['name']?.toString().trim();
        if (name == null || name.isEmpty) {
          throw HistoricalImportValidationException(
            "Category at index $i is missing a valid 'name'.",
          );
        }

        final rawType = item['type']?.toString().trim().toUpperCase() ?? 'EXPENSE';
        if (rawType != 'EXPENSE' && rawType != 'INCOME') {
          throw HistoricalImportValidationException(
            "Category '$name' at index $i has invalid type '$rawType'. Must be 'EXPENSE' or 'INCOME'.",
          );
        }

        if (rawType == 'EXPENSE') {
          expenseCategoriesCount++;
        } else {
          incomeCategoriesCount++;
        }

        adaptedCategories.add({
          'name': name,
          'type': rawType,
        });
      }
    }

    // 2. Budgets
    final List<Map<String, dynamic>> adaptedBudgets = [];

    if (root.containsKey('budgets')) {
      final budgetsRaw = root['budgets'];
      if (budgetsRaw is! List) {
        throw HistoricalImportValidationException(
          "'budgets' section must be a list of budget objects.",
        );
      }

      for (var i = 0; i < budgetsRaw.length; i++) {
        final item = budgetsRaw[i];
        if (item is! Map<String, dynamic>) {
          throw HistoricalImportValidationException(
            "Budget at index $i is not a valid JSON object.",
          );
        }

        final categoryName = item['category_name']?.toString().trim();
        if (categoryName == null || categoryName.isEmpty) {
          throw HistoricalImportValidationException(
            "Budget at index $i is missing 'category_name'.",
          );
        }

        final amount = _validateAmount(
          item['amount'],
          "Budget for '$categoryName' at index $i",
        );

        final monthRaw = item['month'];
        final month = monthRaw is int ? monthRaw : int.tryParse(monthRaw?.toString() ?? '');
        if (month == null || month < 1 || month > 12) {
          throw HistoricalImportValidationException(
            "Budget for '$categoryName' at index $i has an invalid 'month' ($monthRaw). Must be between 1 and 12.",
          );
        }

        final yearRaw = item['year'];
        final year = yearRaw is int ? yearRaw : int.tryParse(yearRaw?.toString() ?? '');
        if (year == null || year < 1900 || year > 9999) {
          throw HistoricalImportValidationException(
            "Budget for '$categoryName' at index $i has an invalid 'year' ($yearRaw).",
          );
        }

        final itemCurrency = parseOptionalCurrency(
          item['currency'],
          "Budget for '$categoryName' at index $i",
        );
        final effectiveCurrency = itemCurrency ?? topDefaultCurrency;
        final groupKey = effectiveCurrency ?? 'UNSPECIFIED';
        if (effectiveCurrency == null) {
          missingCurrencyRecordsCount++;
        } else {
          currenciesPresent.add(effectiveCurrency);
        }
        budgetTotalsByCurrency[groupKey] = double.parse(
          ((budgetTotalsByCurrency[groupKey] ?? 0.0) + amount).toStringAsFixed(2),
        );

        final Map<String, dynamic> adaptedBudget = {
          'category_name': categoryName,
          'amount': amount,
          'month': month,
          'year': year,
        };
        if (itemCurrency != null) {
          adaptedBudget['currency'] = itemCurrency;
        }
        adaptedBudgets.add(adaptedBudget);
      }
    }

    // 3. Transactions
    final List<Map<String, dynamic>> adaptedTransactions = [];
    int expenseTransactionsCount = 0;
    int incomeTransactionsCount = 0;
    double totalExpenseAmount = 0.0;
    double totalIncomeAmount = 0.0;
    DateTime? earliestDate;
    DateTime? latestDate;

    if (root.containsKey('transactions')) {
      final transactionsRaw = root['transactions'];
      if (transactionsRaw is! List) {
        throw HistoricalImportValidationException(
          "'transactions' section must be a list of transaction objects.",
        );
      }

      for (var i = 0; i < transactionsRaw.length; i++) {
        final item = transactionsRaw[i];
        if (item is! Map<String, dynamic>) {
          throw HistoricalImportValidationException(
            "Transaction at index $i is not a valid JSON object.",
          );
        }

        final categoryName = item['category_name']?.toString().trim();
        if (categoryName == null || categoryName.isEmpty) {
          throw HistoricalImportValidationException(
            "Transaction at index $i is missing 'category_name'.",
          );
        }

        final dateObj = item['date'];
        if (dateObj == null) {
          throw HistoricalImportValidationException(
            "Transaction at index $i is missing 'date'.",
          );
        }
        if (dateObj is! String) {
          throw HistoricalImportValidationException(
            "Transaction at index $i has invalid date '$dateObj'. Expected YYYY-MM-DD.",
          );
        }
        final dateRaw = dateObj.trim();
        if (dateRaw.isEmpty) {
          throw HistoricalImportValidationException(
            "Transaction at index $i is missing 'date'.",
          );
        }

        final parsedDate = _parseStrictIsoDate(dateRaw, i);
        final formattedDate = dateRaw;

        if (earliestDate == null || parsedDate.isBefore(earliestDate)) {
          earliestDate = parsedDate;
        }
        if (latestDate == null || parsedDate.isAfter(latestDate)) {
          latestDate = parsedDate;
        }

        final amount = _validateAmount(
          item['amount'],
          "Transaction at index $i",
        );

        final txTypeRaw = item['transaction_type']?.toString().trim().toUpperCase() ?? 'EXPENSE';
        if (txTypeRaw != 'EXPENSE' && txTypeRaw != 'INCOME') {
          throw HistoricalImportValidationException(
            "Transaction at index $i has invalid transaction_type '$txTypeRaw'. Must be 'EXPENSE' or 'INCOME'.",
          );
        }

        final itemCurrency = parseOptionalCurrency(
          item['currency'],
          "Transaction at index $i",
        );
        final effectiveCurrency = itemCurrency ?? topDefaultCurrency;
        final groupKey = effectiveCurrency ?? 'UNSPECIFIED';
        if (effectiveCurrency == null) {
          missingCurrencyRecordsCount++;
        } else {
          currenciesPresent.add(effectiveCurrency);
        }

        if (txTypeRaw == 'EXPENSE') {
          expenseTransactionsCount++;
          totalExpenseAmount += amount;
          expenseTotalsByCurrency[groupKey] = double.parse(
            ((expenseTotalsByCurrency[groupKey] ?? 0.0) + amount).toStringAsFixed(2),
          );
        } else {
          incomeTransactionsCount++;
          totalIncomeAmount += amount;
          incomeTotalsByCurrency[groupKey] = double.parse(
            ((incomeTotalsByCurrency[groupKey] ?? 0.0) + amount).toStringAsFixed(2),
          );
        }

        final paymentMethodName =
            (item['payment_method_name'] ?? item['payment_method'])?.toString().trim();
        final description = item['description']?.toString().trim();
        final notes = item['notes']?.toString().trim();

        final Map<String, dynamic> adaptedTx = {
          'date': formattedDate,
          'amount': amount,
          'transaction_type': txTypeRaw,
          'category_name': categoryName,
        };
        if (itemCurrency != null) {
          adaptedTx['currency'] = itemCurrency;
        }

        if (paymentMethodName != null && paymentMethodName.isNotEmpty) {
          adaptedTx['payment_method_name'] = paymentMethodName;
        }
        if (description != null && description.isNotEmpty) {
          adaptedTx['description'] = description;
        }
        if (notes != null && notes.isNotEmpty) {
          adaptedTx['notes'] = notes;
        }

        adaptedTransactions.add(adaptedTx);
      }
    }

    final categoriesCount = adaptedCategories.length;
    final budgetsCount = adaptedBudgets.length;
    final transactionsCount = adaptedTransactions.length;

    if (categoriesCount == 0 && budgetsCount == 0 && transactionsCount == 0) {
      clientWarnings.add(
        'The selected file contains no categories, budgets, or transactions to import.',
      );
    }

    final sortedCurrencies = currenciesPresent.toList()..sort();
    if (sortedCurrencies.length > 1 ||
        (sortedCurrencies.isNotEmpty && missingCurrencyRecordsCount > 0)) {
      clientWarnings.add(
        'Mixed currencies detected (${sortedCurrencies.join(', ')}). Preview totals are grouped per currency instead of summed.',
      );
    }
    if (missingCurrencyRecordsCount > 0) {
      clientWarnings.add(
        '$missingCurrencyRecordsCount record(s) do not specify a currency. Explicit confirmation is required to assign them to your display currency.',
      );
    }

    final Map<String, dynamic> adaptedPayload = {
      'categories': adaptedCategories,
      'budgets': adaptedBudgets,
      'transactions': adaptedTransactions,
    };
    if (topDefaultCurrency != null) {
      adaptedPayload['default_currency'] = topDefaultCurrency;
    }

    return HistoricalImportPreview(
      fileName: fileName,
      fileSizeBytes: fileSizeBytes,
      categoriesCount: categoriesCount,
      expenseCategoriesCount: expenseCategoriesCount,
      incomeCategoriesCount: incomeCategoriesCount,
      budgetsCount: budgetsCount,
      transactionsCount: transactionsCount,
      expenseTransactionsCount: expenseTransactionsCount,
      incomeTransactionsCount: incomeTransactionsCount,
      totalExpenseAmount: double.parse(totalExpenseAmount.toStringAsFixed(2)),
      totalIncomeAmount: double.parse(totalIncomeAmount.toStringAsFixed(2)),
      earliestTransactionDate: earliestDate,
      latestTransactionDate: latestDate,
      clientWarnings: clientWarnings,
      adaptedPayload: adaptedPayload,
      defaultCurrency: topDefaultCurrency,
      currenciesPresent: sortedCurrencies,
      missingCurrencyRecordsCount: missingCurrencyRecordsCount,
      expenseTotalsByCurrency: expenseTotalsByCurrency,
      incomeTotalsByCurrency: incomeTotalsByCurrency,
      budgetTotalsByCurrency: budgetTotalsByCurrency,
    );
  }
}

