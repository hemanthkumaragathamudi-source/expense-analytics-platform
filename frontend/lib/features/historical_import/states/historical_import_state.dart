import 'package:flutter/foundation.dart';
import '../../../core/sync/app_data_sync.dart';
import '../models/historical_import_preview.dart';
import '../models/historical_import_result.dart';
import '../repositories/historical_import_repository.dart';
import '../services/file_picker_service.dart';
import '../services/historical_import_adapter.dart';

enum ImportStateStatus {
  initial,
  validating,
  previewReady,
  uploading,
  success,
  error,
}

class HistoricalImportState extends ChangeNotifier {
  final FilePickerService _filePickerService;
  final HistoricalImportAdapter _adapter;
  final HistoricalImportRepository _repository;
  final AppDataSync _sync;

  ImportStateStatus _status = ImportStateStatus.initial;
  ImportStateStatus get status => _status;

  HistoricalImportPreview? _preview;
  HistoricalImportPreview? get preview => _preview;

  HistoricalImportResult? _result;
  HistoricalImportResult? get result => _result;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  bool _confirmUseDisplayCurrency = false;
  bool get confirmUseDisplayCurrency => _confirmUseDisplayCurrency;

  bool _isDisposed = false;

  void setConfirmUseDisplayCurrency(bool value) {
    if (_confirmUseDisplayCurrency != value) {
      _confirmUseDisplayCurrency = value;
      if (!_isDisposed) {
        notifyListeners();
      }
    }
  }

  HistoricalImportState({
    FilePickerService? filePickerService,
    HistoricalImportAdapter? adapter,
    HistoricalImportRepository? repository,
    AppDataSync? dataSync,
  })  : _filePickerService = filePickerService ?? PlatformFilePickerService(),
        _adapter = adapter ?? const HistoricalImportAdapter(),
        _repository = repository ?? HistoricalImportRepository(),
        _sync = dataSync ?? AppDataSync.instance;

  Future<void> pickAndProcessFile() async {
    _errorMessage = null;
    try {
      final picked = await _filePickerService.pickJsonFile();
      if (picked == null) {
        // User cancelled picker, retain current status
        return;
      }

      _status = ImportStateStatus.validating;
      _preview = null;
      _result = null;
      notifyListeners();

      final previewData = _adapter.processJson(
        picked.content,
        fileName: picked.name,
        fileSizeBytes: picked.size,
      );

      _preview = previewData;
      _confirmUseDisplayCurrency = false;
      _status = ImportStateStatus.previewReady;
    } catch (e) {
      _errorMessage = _formatError(e);
      _status = ImportStateStatus.error;
    } finally {
      if (!_isDisposed) {
        notifyListeners();
      }
    }
  }

  Future<void> processRawJson(String rawJson, {String fileName = 'pasted_data.json'}) async {
    _errorMessage = null;
    _status = ImportStateStatus.validating;
    _preview = null;
    _result = null;
    notifyListeners();

    try {
      final bytes = rawJson.codeUnits.length;
      final previewData = _adapter.processJson(
        rawJson,
        fileName: fileName,
        fileSizeBytes: bytes,
      );

      _preview = previewData;
      _confirmUseDisplayCurrency = false;
      _status = ImportStateStatus.previewReady;
    } catch (e) {
      _errorMessage = _formatError(e);
      _status = ImportStateStatus.error;
    } finally {
      if (!_isDisposed) {
        notifyListeners();
      }
    }
  }

  Future<bool> confirmAndImport() async {
    if (_preview == null || _status == ImportStateStatus.uploading) {
      return false;
    }

    if (_preview!.requiresCurrencyConfirmation && !_confirmUseDisplayCurrency) {
      _errorMessage =
          'Confirm how records without currency should be assigned before importing.';
      _status = ImportStateStatus.error;
      if (!_isDisposed) {
        notifyListeners();
      }
      return false;
    }

    _status = ImportStateStatus.uploading;
    _errorMessage = null;
    notifyListeners();

    try {
      final payload = Map<String, dynamic>.from(_preview!.adaptedPayload);
      if (_confirmUseDisplayCurrency) {
        payload['use_display_currency_for_missing'] = true;
      }
      final res = await _repository.importData(payload);
      _result = res;
      _status = ImportStateStatus.success;
      if (res.success &&
          (res.categoriesCreated > 0 ||
              res.budgetsCreated > 0 ||
              res.transactionsCreated > 0)) {
        _sync.notifyHistoricalImportCompleted();
      }
      return true;
    } catch (e) {
      _errorMessage = _formatError(e);
      _status = ImportStateStatus.error;
      return false;
    } finally {
      if (!_isDisposed) {
        notifyListeners();
      }
    }
  }

  String _formatError(Object error) {
    if (error is HistoricalImportValidationException) {
      return error.message;
    }
    if (error is HistoricalImportException) {
      return error.message;
    }
    final text = error.toString();
    if (text.startsWith('Exception: ')) {
      return text.substring('Exception: '.length);
    }
    return text;
  }

  void clearPreview() {
    _status = ImportStateStatus.initial;
    _preview = null;
    _errorMessage = null;
    _confirmUseDisplayCurrency = false;
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  void reset() {
    _status = ImportStateStatus.initial;
    _preview = null;
    _result = null;
    _errorMessage = null;
    _confirmUseDisplayCurrency = false;
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}

