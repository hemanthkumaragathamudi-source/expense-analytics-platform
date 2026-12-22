import 'package:flutter/foundation.dart';

class HistoricalImportResult {
  final bool success;
  final String message;
  final int categoriesProcessed;
  final int categoriesCreated;
  final int categoriesSkipped;
  final int budgetsProcessed;
  final int budgetsCreated;
  final int budgetsSkipped;
  final int transactionsProcessed;
  final int transactionsCreated;
  final int transactionsSkipped;
  final int totalProcessed;
  final List<String> warnings;

  String get status => success ? 'success' : 'error';

  const HistoricalImportResult({
    this.success = true,
    this.message = 'Historical data imported successfully',
    this.categoriesProcessed = 0,
    required this.categoriesCreated,
    required this.categoriesSkipped,
    this.budgetsProcessed = 0,
    required this.budgetsCreated,
    required this.budgetsSkipped,
    this.transactionsProcessed = 0,
    required this.transactionsCreated,
    required this.transactionsSkipped,
    required this.totalProcessed,
    required this.warnings,
  });

  factory HistoricalImportResult.fromJson(Map<String, dynamic> json) {
    // Categories summary: categories.processed, categories.created, categories.skipped
    final categoriesRaw = json['categories'];
    final categoriesMap = categoriesRaw is Map ? categoriesRaw : null;
    final categoriesProcessed = (categoriesMap?['processed'] as num?)?.toInt() ?? 0;
    final categoriesCreated = (categoriesMap?['created'] as num?)?.toInt() ?? 0;
    final categoriesSkipped = (categoriesMap?['skipped'] as num?)?.toInt() ?? 0;

    // Budgets summary: budgets.processed, budgets.created, budgets.skipped
    final budgetsRaw = json['budgets'];
    final budgetsMap = budgetsRaw is Map ? budgetsRaw : null;
    final budgetsProcessed = (budgetsMap?['processed'] as num?)?.toInt() ?? 0;
    final budgetsCreated = (budgetsMap?['created'] as num?)?.toInt() ?? 0;
    final budgetsSkipped = (budgetsMap?['skipped'] as num?)?.toInt() ?? 0;

    // Transactions summary: transactions.processed, transactions.created, transactions.skipped
    final transactionsRaw = json['transactions'];
    final transactionsMap = transactionsRaw is Map ? transactionsRaw : null;
    final transactionsProcessed = (transactionsMap?['processed'] as num?)?.toInt() ?? 0;
    final transactionsCreated = (transactionsMap?['created'] as num?)?.toInt() ?? 0;
    final transactionsSkipped = (transactionsMap?['skipped'] as num?)?.toInt() ?? 0;

    // Calculate totalProcessed by summing the three entity-level processed counts
    final totalProcessed = categoriesProcessed + budgetsProcessed + transactionsProcessed;

    final success = json['success'] is bool
        ? json['success'] as bool
        : (json['status'] == 'success' || json['success'] == null);
    final message = json['message']?.toString() ?? 'Historical data imported successfully';

    final warnings = (json['warnings'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        const [];

    return HistoricalImportResult(
      success: success,
      message: message,
      categoriesProcessed: categoriesProcessed,
      categoriesCreated: categoriesCreated,
      categoriesSkipped: categoriesSkipped,
      budgetsProcessed: budgetsProcessed,
      budgetsCreated: budgetsCreated,
      budgetsSkipped: budgetsSkipped,
      transactionsProcessed: transactionsProcessed,
      transactionsCreated: transactionsCreated,
      transactionsSkipped: transactionsSkipped,
      totalProcessed: totalProcessed,
      warnings: warnings,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HistoricalImportResult &&
          runtimeType == other.runtimeType &&
          success == other.success &&
          message == other.message &&
          categoriesProcessed == other.categoriesProcessed &&
          categoriesCreated == other.categoriesCreated &&
          categoriesSkipped == other.categoriesSkipped &&
          budgetsProcessed == other.budgetsProcessed &&
          budgetsCreated == other.budgetsCreated &&
          budgetsSkipped == other.budgetsSkipped &&
          transactionsProcessed == other.transactionsProcessed &&
          transactionsCreated == other.transactionsCreated &&
          transactionsSkipped == other.transactionsSkipped &&
          totalProcessed == other.totalProcessed &&
          listEquals(warnings, other.warnings);

  @override
  int get hashCode => Object.hash(
        success,
        message,
        categoriesProcessed,
        categoriesCreated,
        categoriesSkipped,
        budgetsProcessed,
        budgetsCreated,
        budgetsSkipped,
        transactionsProcessed,
        transactionsCreated,
        transactionsSkipped,
        totalProcessed,
        Object.hashAll(warnings),
      );
}
