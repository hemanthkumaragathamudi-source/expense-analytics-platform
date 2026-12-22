class DashboardSummary {
  final double income;
  final double expenses;
  final double balance;
  final int transactionCount;
  final int convertedTransactionCount;

  DashboardSummary({
    required this.income,
    required this.expenses,
    required this.balance,
    required this.transactionCount,
    this.convertedTransactionCount = 0,
  });

  factory DashboardSummary.fromJson(Map<String, dynamic> json) {
    final txCount = (json['transaction_count'] as num).toInt();
    return DashboardSummary(
      income: (json['income'] as num).toDouble(),
      expenses: (json['expenses'] as num).toDouble(),
      balance: (json['balance'] as num).toDouble(),
      transactionCount: txCount,
      convertedTransactionCount:
          (json['converted_transaction_count'] as num?)?.toInt() ?? txCount,
    );
  }
}

class CategorySpending {
  final int? categoryId;
  final String categoryName;
  final double amount;
  final double percentage;

  CategorySpending({
    this.categoryId,
    required this.categoryName,
    required this.amount,
    required this.percentage,
  });

  factory CategorySpending.fromJson(Map<String, dynamic> json) {
    return CategorySpending(
      categoryId: (json['category_id'] as num?)?.toInt(),
      categoryName: json['category_name'] as String,
      amount: (json['amount'] as num).toDouble(),
      percentage: (json['percentage'] as num).toDouble(),
    );
  }
}

class DashboardBudget {
  final double totalBudget;
  final double totalExpenses;
  final double remaining;
  final double percentageUsed;
  final bool isOverBudget;

  DashboardBudget({
    required this.totalBudget,
    required this.totalExpenses,
    required this.remaining,
    required this.percentageUsed,
    required this.isOverBudget,
  });

  factory DashboardBudget.fromJson(Map<String, dynamic> json) {
    return DashboardBudget(
      totalBudget: (json['total_budget'] as num).toDouble(),
      totalExpenses: (json['total_expenses'] as num).toDouble(),
      remaining: (json['remaining'] as num).toDouble(),
      percentageUsed: (json['percentage_used'] as num).toDouble(),
      isOverBudget: json['is_over_budget'] as bool,
    );
  }
}

class DashboardBudgetItem {
  final int budgetId;
  final int categoryId;
  final String categoryName;
  final String currency;
  final double originalAmount;
  final double? convertedAmount;
  final double? spentInBudgetCurrency;
  final double? convertedSpentAmount;
  final double? percentageUsed;
  final bool? isOverBudget;
  final bool conversionMissing;
  final List<String> missingRateCurrencies;

  DashboardBudgetItem({
    required this.budgetId,
    required this.categoryId,
    required this.categoryName,
    required this.currency,
    required this.originalAmount,
    this.convertedAmount,
    this.spentInBudgetCurrency,
    this.convertedSpentAmount,
    this.percentageUsed,
    this.isOverBudget,
    this.conversionMissing = false,
    this.missingRateCurrencies = const [],
  });

  factory DashboardBudgetItem.fromJson(Map<String, dynamic> json) {
    return DashboardBudgetItem(
      budgetId: (json['budget_id'] as num).toInt(),
      categoryId: (json['category_id'] as num).toInt(),
      categoryName: json['category_name'] as String,
      currency: (json['currency'] as String? ?? 'INR').toUpperCase(),
      originalAmount: (json['original_amount'] as num).toDouble(),
      convertedAmount: (json['converted_amount'] as num?)?.toDouble(),
      spentInBudgetCurrency: (json['spent_in_budget_currency'] as num?)?.toDouble(),
      convertedSpentAmount: (json['converted_spent_amount'] as num?)?.toDouble(),
      percentageUsed: (json['percentage_used'] as num?)?.toDouble(),
      isOverBudget: json['is_over_budget'] as bool?,
      conversionMissing: json['conversion_missing'] as bool? ?? false,
      missingRateCurrencies: (json['missing_rate_currencies'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }
}

class DashboardRecentTransaction {
  final int id;
  final int categoryId;
  final String categoryName;
  final String? description;
  final DateTime date;
  final double amount;
  final String currency;
  final double? convertedAmount;
  final String reportingCurrency;
  final bool conversionMissing;
  final String transactionType;

  DashboardRecentTransaction({
    required this.id,
    required this.categoryId,
    required this.categoryName,
    this.description,
    required this.date,
    required this.amount,
    this.currency = 'INR',
    this.convertedAmount,
    this.reportingCurrency = 'INR',
    this.conversionMissing = false,
    required this.transactionType,
  });

  factory DashboardRecentTransaction.fromJson(Map<String, dynamic> json) {
    final txCur = (json['currency'] as String? ?? 'INR').toUpperCase();
    final repCur = (json['reporting_currency'] as String? ?? txCur).toUpperCase();
    return DashboardRecentTransaction(
      id: (json['id'] as num).toInt(),
      categoryId: (json['category_id'] as num).toInt(),
      categoryName: json['category_name'] as String,
      description: json['description'] as String?,
      date: DateTime.parse(json['date'] as String),
      amount: (json['amount'] as num).toDouble(),
      currency: txCur,
      convertedAmount: (json['converted_amount'] as num?)?.toDouble(),
      reportingCurrency: repCur,
      conversionMissing: json['conversion_missing'] as bool? ?? false,
      transactionType: json['transaction_type'] as String,
    );
  }
}

class DashboardInsight {
  final String type;
  final String? title;
  final String? description;

  DashboardInsight({
    required this.type,
    this.title,
    this.description,
  });

  factory DashboardInsight.fromJson(Map<String, dynamic> json) {
    return DashboardInsight(
      type: json['type'] as String,
      title: json['title'] as String?,
      description: json['description'] as String?,
    );
  }
}

class DashboardResponse {
  final int month;
  final int year;
  final String reportingCurrency;
  final String displayCurrency;
  final bool hasMissingRates;
  final List<String> missingRateCurrencies;
  final int unconvertedTransactionCount;
  final int unconvertedBudgetCount;
  final Map<String, Map<String, double>> unconvertedTotalsByCurrency;
  final DashboardSummary summary;
  final List<CategorySpending> spendingByCategory;
  final DashboardBudget budget;
  final List<DashboardBudgetItem> budgetBreakdown;
  final List<DashboardRecentTransaction> recentTransactions;
  final DashboardInsight insight;

  DashboardResponse({
    required this.month,
    required this.year,
    this.reportingCurrency = 'INR',
    this.displayCurrency = 'INR',
    this.hasMissingRates = false,
    this.missingRateCurrencies = const [],
    this.unconvertedTransactionCount = 0,
    this.unconvertedBudgetCount = 0,
    this.unconvertedTotalsByCurrency = const {},
    required this.summary,
    required this.spendingByCategory,
    required this.budget,
    this.budgetBreakdown = const [],
    required this.recentTransactions,
    required this.insight,
  });

  factory DashboardResponse.fromJson(Map<String, dynamic> json) {
    final rawUnconvertedTotals =
        json['unconverted_totals_by_currency'] as Map<String, dynamic>? ?? const {};
    final parsedUnconverted = <String, Map<String, double>>{};
    rawUnconvertedTotals.forEach((currency, entry) {
      if (entry is Map) {
        final inner = <String, double>{};
        entry.forEach((k, v) {
          if (v is num) {
            inner[k.toString()] = v.toDouble();
          }
        });
        parsedUnconverted[currency.toString().toUpperCase()] = inner;
      }
    });

    return DashboardResponse(
      month: (json['month'] as num).toInt(),
      year: (json['year'] as num).toInt(),
      reportingCurrency: (json['reporting_currency'] as String? ?? 'INR').toUpperCase(),
      displayCurrency: (json['display_currency'] as String? ?? 'INR').toUpperCase(),
      hasMissingRates: json['has_missing_rates'] as bool? ?? false,
      missingRateCurrencies: (json['missing_rate_currencies'] as List<dynamic>?)
              ?.map((e) => e.toString().toUpperCase())
              .toList() ??
          const [],
      unconvertedTransactionCount:
          (json['unconverted_transaction_count'] as num?)?.toInt() ?? 0,
      unconvertedBudgetCount:
          (json['unconverted_budget_count'] as num?)?.toInt() ?? 0,
      unconvertedTotalsByCurrency: parsedUnconverted,
      summary: DashboardSummary.fromJson(json['summary'] as Map<String, dynamic>),
      spendingByCategory: (json['spending_by_category'] as List)
          .map((e) => CategorySpending.fromJson(e as Map<String, dynamic>))
          .toList(),
      budget: DashboardBudget.fromJson(json['budget'] as Map<String, dynamic>),
      budgetBreakdown: (json['budget_breakdown'] as List<dynamic>?)
              ?.map((e) => DashboardBudgetItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      recentTransactions: (json['recent_transactions'] as List)
          .map((e) => DashboardRecentTransaction.fromJson(e as Map<String, dynamic>))
          .toList(),
      insight: DashboardInsight.fromJson(json['insight'] as Map<String, dynamic>),
    );
  }
}
