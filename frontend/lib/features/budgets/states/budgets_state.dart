import 'package:flutter/material.dart';
import '../../../core/sync/app_data_sync.dart';
import '../repositories/budgets_repository.dart';
import '../models/budget.dart';
import '../../transactions/repositories/categories_repository.dart';
import '../../transactions/models/category.dart';
import '../../home/home_repository.dart';
import '../../home/models/dashboard.dart';

class BudgetsState extends ChangeNotifier {
  static const int _tabIndex = 2;

  final BudgetsRepository _repository;
  final CategoriesRepository _categoriesRepository;
  final HomeRepository _homeRepository;
  final AppDataSync _sync;

  DateTime _currentMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);

  List<Budget> _budgets = [];
  List<Category> _categories = [];
  DashboardResponse? _dashboardData;

  bool _isLoading = false;
  String? _error;
  String? _mutationError;
  bool _isDisposed = false;
  int _syncedRevision = 0;

  BudgetsState({
    BudgetsRepository? repository,
    CategoriesRepository? categoriesRepository,
    HomeRepository? homeRepository,
    AppDataSync? dataSync,
  })  : _repository = repository ?? BudgetsRepository(),
        _categoriesRepository = categoriesRepository ?? CategoriesRepository(),
        _homeRepository = homeRepository ?? HomeRepository(),
        _sync = dataSync ?? AppDataSync.instance {
    _syncedRevision = _sync.budgetsRevision;
    _sync.addListener(_onSyncChanged);
  }

  void _onSyncChanged() {
    if (_isDisposed || _isLoading) return;
    if (_syncedRevision < _sync.budgetsRevision && _sync.isTabActive(_tabIndex)) {
      loadData();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _sync.removeListener(_onSyncChanged);
    super.dispose();
  }

  void _notifySafe() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  DateTime get currentMonth => _currentMonth;
  List<Budget> get budgets => _budgets;
  List<Category> get categories => _categories;
  DashboardResponse? get dashboardData => _dashboardData;
  bool get isLoading => _isLoading;
  String? get error => _error;
  String? get mutationError => _mutationError;

  List<Budget> get currentMonthBudgets {
    return _budgets.where((b) => b.month == _currentMonth.month && b.year == _currentMonth.year).toList();
  }

  bool get canGoToNextMonth {
    final now = DateTime.now();
    final realCurrentMonth = DateTime(now.year, now.month, 1);
    return _currentMonth.isBefore(realCurrentMonth);
  }

  String _formatError(Object error) {
    final text = error.toString().trim();
    if (text.startsWith('Exception: ')) {
      return text.substring('Exception: '.length);
    }
    return text.isEmpty ? 'Something went wrong.' : text;
  }

  void clearMutationError() {
    if (_mutationError == null) return;
    _mutationError = null;
    _notifySafe();
  }

  Future<void> loadData() async {
    final targetRevision = _sync.budgetsRevision;
    _isLoading = true;
    _error = null;
    _mutationError = null;
    _notifySafe();

    try {
      // Load all data concurrently
      final futures = await Future.wait([
        _repository.getBudgets(),
        _categoriesRepository.getCategories(),
        _homeRepository.getDashboard(month: _currentMonth.month, year: _currentMonth.year),
      ]);

      _budgets = futures[0] as List<Budget>;
      _categories = futures[1] as List<Category>;
      _dashboardData = futures[2] as DashboardResponse;
      _syncedRevision = targetRevision;
    } catch (e) {
      _error = _formatError(e);
    } finally {
      _isLoading = false;
      _notifySafe();
    }
  }

  Future<void> loadDashboard() async {
    try {
      _dashboardData = await _homeRepository.getDashboard(month: _currentMonth.month, year: _currentMonth.year);
    } catch (e) {
      // Keep existing data if dashboard fails independently
    }
  }

  void nextMonth() {
    if (!canGoToNextMonth) return;
    _currentMonth = DateTime(_currentMonth.year, _currentMonth.month + 1, 1);
    // Since budgets and categories are global lists we only need to reload dashboard for the new month summary
    _isLoading = true;
    _notifySafe();
    loadDashboard().then((_) {
      _isLoading = false;
      _notifySafe();
    });
  }

  void previousMonth() {
    _currentMonth = DateTime(_currentMonth.year, _currentMonth.month - 1, 1);
    _isLoading = true;
    _notifySafe();
    loadDashboard().then((_) {
      _isLoading = false;
      _notifySafe();
    });
  }

  Future<bool> addBudget({
    required int categoryId,
    required double amount,
    String? currency,
    required int month,
    required int year,
  }) async {
    _mutationError = null;
    try {
      final newBudget = currency != null
          ? await _repository.createBudgetWithCurrency(
              categoryId: categoryId,
              amount: amount,
              currency: currency,
              month: month,
              year: year,
            )
          : await _repository.createBudget(
              categoryId: categoryId,
              amount: amount,
              month: month,
              year: year,
            );
      _budgets.add(newBudget);
      _error = null;
      if (month == _currentMonth.month && year == _currentMonth.year) {
        await loadDashboard(); // refresh dashboard summary
      }
      _sync.notifyBudgetsChanged();
      _notifySafe();
      return true;
    } catch (e) {
      _mutationError = _formatError(e);
      _notifySafe();
      return false;
    }
  }

  Future<bool> editBudget(
    int id, {
    required int categoryId,
    required double amount,
    String? currency,
    required int month,
    required int year,
  }) async {
    _mutationError = null;
    try {
      final updatedBudget = currency != null
          ? await _repository.updateBudgetWithCurrency(
              id,
              categoryId: categoryId,
              amount: amount,
              currency: currency,
              month: month,
              year: year,
            )
          : await _repository.updateBudget(
              id,
              categoryId: categoryId,
              amount: amount,
              month: month,
              year: year,
            );
      final index = _budgets.indexWhere((b) => b.id == id);
      if (index != -1) {
        _budgets[index] = updatedBudget;
      }
      _error = null;
      if (month == _currentMonth.month && year == _currentMonth.year) {
        await loadDashboard();
      }
      _sync.notifyBudgetsChanged();
      _notifySafe();
      return true;
    } catch (e) {
      _mutationError = _formatError(e);
      _notifySafe();
      return false;
    }
  }

  Future<bool> deleteBudget(int id) async {
    _mutationError = null;
    try {
      await _repository.deleteBudget(id);
      _budgets.removeWhere((b) => b.id == id);
      _error = null;
      await loadDashboard();
      _sync.notifyBudgetsChanged();
      _notifySafe();
      return true;
    } catch (e) {
      _mutationError = _formatError(e);
      _notifySafe();
      return false;
    }
  }
}
