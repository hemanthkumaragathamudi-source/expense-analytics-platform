import 'package:flutter/foundation.dart';

/// Lightweight domain-scoped change notifier for synchronizing cached tab state
/// across Home, Transactions, Budgets, and Analytics without extra dependencies.
class AppDataSync extends ChangeNotifier {
  static final AppDataSync instance = AppDataSync();

  int _homeRevision = 0;
  int _transactionsRevision = 0;
  int _categoriesRevision = 0;
  int _budgetsRevision = 0;
  int _analyticsRevision = 0;
  int? _activeTabIndex;

  int get homeRevision => _homeRevision;
  int get transactionsRevision => _transactionsRevision;
  int get categoriesRevision => _categoriesRevision;
  int get budgetsRevision => _budgetsRevision;
  int get analyticsRevision => _analyticsRevision;
  int? get activeTabIndex => _activeTabIndex;

  /// Sets initial active tab quietly during shell initialization without notifying.
  void initActiveTab(int index) {
    _activeTabIndex = index;
  }

  /// Updates the currently visible tab index and notifies listeners so dirty tabs
  /// can lazily refresh on activation without redundant background fetches.
  void setActiveTab(int index) {
    if (_activeTabIndex == index) return;
    _activeTabIndex = index;
    notifyListeners();
  }

  bool isTabActive(int tabIndex) =>
      _activeTabIndex == null || _activeTabIndex == tabIndex;

  void notifyTransactionsChanged({bool refreshTransactionsTab = false}) {
    _homeRevision++;
    _budgetsRevision++;
    _analyticsRevision++;
    if (refreshTransactionsTab) {
      _transactionsRevision++;
    }
    notifyListeners();
  }

  void notifyBudgetsChanged({bool refreshBudgetsTab = false}) {
    _homeRevision++;
    _analyticsRevision++;
    if (refreshBudgetsTab) {
      _budgetsRevision++;
    }
    notifyListeners();
  }

  void notifyCategoriesChanged() {
    _homeRevision++;
    _transactionsRevision++;
    _categoriesRevision++;
    _budgetsRevision++;
    _analyticsRevision++;
    notifyListeners();
  }

  void notifyHistoricalImportCompleted() {
    _homeRevision++;
    _transactionsRevision++;
    _categoriesRevision++;
    _budgetsRevision++;
    _analyticsRevision++;
    notifyListeners();
  }

  void notifyCurrencyPreferencesChanged() {
    _homeRevision++;
    _transactionsRevision++;
    _budgetsRevision++;
    _analyticsRevision++;
    notifyListeners();
  }

  void reset() {
    _homeRevision = 0;
    _transactionsRevision = 0;
    _categoriesRevision = 0;
    _budgetsRevision = 0;
    _analyticsRevision = 0;
    _activeTabIndex = null;
  }
}
