import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/api/api_client.dart';
import '../../core/sync/app_data_sync.dart';
import 'auth_repository.dart';
import 'models/user.dart';

enum AuthStatus {
  initial,
  unauthenticated,
  authenticated,
  loading,
}

class AuthState extends ChangeNotifier {
  final AuthRepository _authRepository;

  AuthStatus _status = AuthStatus.initial;
  User? _user;
  String? _errorMessage;
  bool _isDeletingAccount = false;

  AuthState({AuthRepository? authRepository})
      : _authRepository = authRepository ?? AuthRepository();

  AuthStatus get status => _status;
  User? get user => _user;
  String? get errorMessage => _errorMessage;
  bool get isDeletingAccount => _isDeletingAccount;
  String get displayCurrency => _user?.displayCurrency ?? 'INR';
  String get effectiveReportingCurrency => _user?.effectiveReportingCurrency ?? displayCurrency;

  Future<bool> updateCurrencyPreferences({
    String? displayCurrency,
    String? reportingCurrency,
    bool clearReportingCurrency = false,
  }) async {
    try {
      final updatedUser = await _authRepository.updateCurrencyPreferences(
        displayCurrency: displayCurrency,
        reportingCurrency: reportingCurrency,
        clearReportingCurrency: clearReportingCurrency,
      );
      _user = updatedUser;
      _errorMessage = null;
      AppDataSync.instance.notifyCurrencyPreferencesChanged();
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = _formatError(e);
      notifyListeners();
      return false;
    }
  }

  Future<void> checkAuthentication() async {
    _status = AuthStatus.loading;
    notifyListeners();

    try {
      final hasToken = await _authRepository.hasToken();
      if (!hasToken) {
        _status = AuthStatus.unauthenticated;
        notifyListeners();
        return;
      }

      _user = await _authRepository.getCurrentUser();
      _status = AuthStatus.authenticated;
    } catch (e) {
      _status = AuthStatus.unauthenticated;
    }

    notifyListeners();
  }

  String _formatError(Object error) {
    if (error is AuthException) {
      return error.message;
    }
    if (error is TimeoutException) {
      final msg = error.message?.trim();
      if (msg != null &&
          msg.isNotEmpty &&
          !msg.contains('Future not completed')) {
        return msg;
      }
      return ApiTimeoutException.defaultMessage;
    }
    final text = error.toString().trim();
    if (text.startsWith('Exception: ')) {
      return text.substring('Exception: '.length);
    }
    if (text.isEmpty) {
      return 'An unexpected authentication error occurred.';
    }
    return text;
  }

  Future<bool> login(String username, String password) async {
    if (_status == AuthStatus.loading) return false;

    _status = AuthStatus.loading;
    _errorMessage = null;
    notifyListeners();

    try {
      await _authRepository.login(username.trim(), password);
      _user = await _authRepository.getCurrentUser();
      _status = AuthStatus.authenticated;
      notifyListeners();
      return true;
    } catch (e) {
      _status = AuthStatus.unauthenticated;
      _errorMessage = _formatError(e);
      notifyListeners();
      return false;
    }
  }

  Future<bool> register(String username, String email, String password) async {
    if (_status == AuthStatus.loading) return false;

    _status = AuthStatus.loading;
    _errorMessage = null;
    notifyListeners();

    try {
      await _authRepository.register(username.trim(), email.trim(), password);
      // Auto-login after successful registration
      await _authRepository.login(username.trim(), password);
      _user = await _authRepository.getCurrentUser();
      _status = AuthStatus.authenticated;
      notifyListeners();
      return true;
    } on TimeoutException catch (e) {
      _status = AuthStatus.unauthenticated;
      _errorMessage =
          '${_formatError(e)} If your account was already created, try logging in.';
      notifyListeners();
      return false;
    } catch (e) {
      _status = AuthStatus.unauthenticated;
      _errorMessage = _formatError(e);
      notifyListeners();
      return false;
    }
  }

  Future<void> logout() async {
    _status = AuthStatus.loading;
    notifyListeners();

    await _authRepository.logout();
    AppDataSync.instance.reset();
    _user = null;
    _errorMessage = null;
    _status = AuthStatus.unauthenticated;
    notifyListeners();
  }

  Future<String?> deleteAccount(String password) async {
    if (_isDeletingAccount) return null;

    _isDeletingAccount = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _authRepository.deleteAccount(password);
      AppDataSync.instance.reset();
      _user = null;
      _errorMessage = null;
      _isDeletingAccount = false;
      _status = AuthStatus.unauthenticated;
      notifyListeners();
      return null;
    } catch (e) {
      _isDeletingAccount = false;
      notifyListeners();
      return _formatError(e);
    }
  }

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    notifyListeners();
  }
}
