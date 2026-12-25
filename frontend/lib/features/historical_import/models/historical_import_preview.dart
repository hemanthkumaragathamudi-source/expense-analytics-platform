class HistoricalImportPreview {
  final String fileName;
  final int fileSizeBytes;
  final int categoriesCount;
  final int expenseCategoriesCount;
  final int incomeCategoriesCount;
  final int budgetsCount;
  final int transactionsCount;
  final int expenseTransactionsCount;
  final int incomeTransactionsCount;
  final double totalExpenseAmount;
  final double totalIncomeAmount;
  final DateTime? earliestTransactionDate;
  final DateTime? latestTransactionDate;
  final List<String> clientWarnings;
  final Map<String, dynamic> adaptedPayload;
  final String? defaultCurrency;
  final List<String> currenciesPresent;
  final int missingCurrencyRecordsCount;
  final Map<String, double> expenseTotalsByCurrency;
  final Map<String, double> incomeTotalsByCurrency;
  final Map<String, double> budgetTotalsByCurrency;

  const HistoricalImportPreview({
    required this.fileName,
    required this.fileSizeBytes,
    required this.categoriesCount,
    required this.expenseCategoriesCount,
    required this.incomeCategoriesCount,
    required this.budgetsCount,
    required this.transactionsCount,
    required this.expenseTransactionsCount,
    required this.incomeTransactionsCount,
    required this.totalExpenseAmount,
    required this.totalIncomeAmount,
    this.earliestTransactionDate,
    this.latestTransactionDate,
    required this.clientWarnings,
    required this.adaptedPayload,
    this.defaultCurrency,
    this.currenciesPresent = const [],
    this.missingCurrencyRecordsCount = 0,
    this.expenseTotalsByCurrency = const {},
    this.incomeTotalsByCurrency = const {},
    this.budgetTotalsByCurrency = const {},
  });

  bool get isEmpty =>
      categoriesCount == 0 && budgetsCount == 0 && transactionsCount == 0;

  bool get requiresCurrencyConfirmation => missingCurrencyRecordsCount > 0;

  bool get hasMixedCurrencies =>
      currenciesPresent.length > 1 ||
      (currenciesPresent.isNotEmpty && missingCurrencyRecordsCount > 0);
}

