import 'package:flutter/material.dart';
import '../../core/sync/app_data_sync.dart';
import 'home_repository.dart';
import 'models/dashboard.dart';

class HomeState extends ChangeNotifier {
  static const int _tabIndex = 0;

  final HomeRepository _repository;
  final AppDataSync _sync;

  DateTime _currentMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DashboardResponse? _dashboardData;
  bool _isLoading = false;
  String? _error;
  bool _isDisposed = false;
  int _syncedRevision = 0;

  HomeState({
    HomeRepository? repository,
    AppDataSync? dataSync,
  })  : _repository = repository ?? HomeRepository(),
        _sync = dataSync ?? AppDataSync.instance {
    _syncedRevision = _sync.homeRevision;
    _sync.addListener(_onSyncChanged);
  }

  void _onSyncChanged() {
    if (_isDisposed || _isLoading) return;
    if (_syncedRevision < _sync.homeRevision && _sync.isTabActive(_tabIndex)) {
      loadDashboard();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _sync.removeListener(_onSyncChanged);
    super.dispose();
  }

  DateTime get currentMonth => _currentMonth;
  DashboardResponse? get dashboardData => _dashboardData;
  bool get isLoading => _isLoading;
  String? get error => _error;

  bool get canGoToNextMonth {
    final now = DateTime.now();
    final realCurrentMonth = DateTime(now.year, now.month, 1);
    return _currentMonth.isBefore(realCurrentMonth);
  }

  Future<void> loadDashboard() async {
    final targetRevision = _sync.homeRevision;
    _isLoading = true;
    _error = null;
    if (!_isDisposed) notifyListeners();

    try {
      _dashboardData = await _repository.getDashboard(
        month: _currentMonth.month,
        year: _currentMonth.year,
      );
      _syncedRevision = targetRevision;
    } catch (e) {
      _error = e.toString();
      _dashboardData = null;
    } finally {
      _isLoading = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  void nextMonth() {
    if (!canGoToNextMonth) return;
    _currentMonth = DateTime(_currentMonth.year, _currentMonth.month + 1, 1);
    loadDashboard();
  }

  void previousMonth() {
    _currentMonth = DateTime(_currentMonth.year, _currentMonth.month - 1, 1);
    loadDashboard();
  }
}
