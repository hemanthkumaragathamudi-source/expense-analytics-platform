import 'package:flutter/material.dart';
import '../../../core/sync/app_data_sync.dart';
import '../repositories/analytics_repository.dart';
import '../../home/models/dashboard.dart';

class AnalyticsState extends ChangeNotifier {
  static const int _tabIndex = 3;

  final AnalyticsRepository _repository;
  final AppDataSync _sync;

  DateTime _currentMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DashboardResponse? _analyticsData;
  bool _isLoading = false;
  String? _error;
  bool _isDisposed = false;
  int _syncedRevision = 0;

  AnalyticsState({
    AnalyticsRepository? repository,
    AppDataSync? dataSync,
  })  : _repository = repository ?? AnalyticsRepository(),
        _sync = dataSync ?? AppDataSync.instance {
    _syncedRevision = _sync.analyticsRevision;
    _sync.addListener(_onSyncChanged);
  }

  void _onSyncChanged() {
    if (_isDisposed || _isLoading) return;
    if (_syncedRevision < _sync.analyticsRevision && _sync.isTabActive(_tabIndex)) {
      loadData();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _sync.removeListener(_onSyncChanged);
    super.dispose();
  }

  DateTime get currentMonth => _currentMonth;
  DashboardResponse? get analyticsData => _analyticsData;
  bool get isLoading => _isLoading;
  String? get error => _error;

  bool get canGoToNextMonth {
    final now = DateTime.now();
    final realCurrentMonth = DateTime(now.year, now.month, 1);
    return _currentMonth.isBefore(realCurrentMonth);
  }

  Future<void> loadData() async {
    final targetRevision = _sync.analyticsRevision;
    _isLoading = true;
    _error = null;
    if (!_isDisposed) notifyListeners();

    try {
      _analyticsData = await _repository.getAnalyticsData(
        month: _currentMonth.month,
        year: _currentMonth.year,
      );
      _syncedRevision = targetRevision;
    } catch (e) {
      _error = e.toString();
      _analyticsData = null;
    } finally {
      if (!_isDisposed) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  void nextMonth() {
    if (!canGoToNextMonth) return;
    _currentMonth = DateTime(_currentMonth.year, _currentMonth.month + 1, 1);
    loadData();
  }

  void previousMonth() {
    _currentMonth = DateTime(_currentMonth.year, _currentMonth.month - 1, 1);
    loadData();
  }
}
