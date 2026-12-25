import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:etracker/features/historical_import/models/historical_import_result.dart';
import 'package:etracker/features/historical_import/repositories/historical_import_repository.dart';
import 'package:etracker/features/historical_import/services/file_picker_service.dart';
import 'package:etracker/features/historical_import/services/historical_import_adapter.dart';
import 'package:etracker/features/historical_import/states/historical_import_state.dart';

class MockFilePickerService extends Mock implements FilePickerService {}
class MockHistoricalImportRepository extends Mock implements HistoricalImportRepository {}

void main() {
  group('HistoricalImportState', () {
    late MockFilePickerService mockPicker;
    late MockHistoricalImportRepository mockRepo;
    late HistoricalImportState state;

    final sampleJson = jsonEncode({
      'default_currency': 'INR',
      'categories': [{'name': 'Groceries', 'type': 'EXPENSE'}],
      'budgets': [{'category_name': 'Groceries', 'amount': 300.0, 'month': 11, 'year': 2024}],
      'transactions': [
        {
          'date': '2024-11-01',
          'amount': 50.0,
          'category_name': 'Groceries',
          'transaction_type': 'EXPENSE',
        }
      ],
    });

    final sampleResult = HistoricalImportResult.fromJson({
      'success': true,
      'message': 'Historical data imported successfully',
      'categories': {'processed': 1, 'created': 1, 'skipped': 0},
      'budgets': {'processed': 1, 'created': 1, 'skipped': 0},
      'transactions': {'processed': 1, 'created': 1, 'skipped': 0},
      'warnings': ['Payment method not found; default used.'],
    });

    setUp(() {
      mockPicker = MockFilePickerService();
      mockRepo = MockHistoricalImportRepository();
      state = HistoricalImportState(
        filePickerService: mockPicker,
        repository: mockRepo,
        adapter: const HistoricalImportAdapter(),
      );
    });

    test('initial state has correct defaults', () {
      expect(state.status, ImportStateStatus.initial);
      expect(state.preview, isNull);
      expect(state.result, isNull);
      expect(state.errorMessage, isNull);
    });

    test('pickAndProcessFile retains state when picker is cancelled', () async {
      when(() => mockPicker.pickJsonFile()).thenAnswer((_) async => null);

      await state.pickAndProcessFile();

      expect(state.status, ImportStateStatus.initial);
      expect(state.preview, isNull);
    });

    test('pickAndProcessFile validates and sets previewReady on valid file', () async {
      when(() => mockPicker.pickJsonFile()).thenAnswer(
        (_) async => PickedFileData(
          name: 'test.json',
          size: sampleJson.length,
          content: sampleJson,
        ),
      );

      await state.pickAndProcessFile();

      expect(state.status, ImportStateStatus.previewReady);
      expect(state.preview, isNotNull);
      expect(state.preview!.categoriesCount, 1);
      expect(state.preview!.budgetsCount, 1);
      expect(state.preview!.transactionsCount, 1);
      expect(state.errorMessage, isNull);
    });

    test('pickAndProcessFile sets clean error without FormatException artifact when JSON is invalid', () async {
      const malformed = '{\n  "categories": [\n    {"name": "BrokenJson';
      when(() => mockPicker.pickJsonFile()).thenAnswer(
        (_) async => PickedFileData(
          name: 'bad.json',
          size: malformed.length,
          content: malformed,
        ),
      );

      await state.pickAndProcessFile();

      expect(state.status, ImportStateStatus.error);
      expect(state.preview, isNull);
      expect(state.errorMessage, isNotNull);
      expect(state.errorMessage, startsWith('Invalid JSON format:'));
      expect(state.errorMessage, contains('(line 3, character 25)'));
      expect(state.errorMessage, isNot(contains('FormatException')));
      expect(state.errorMessage, isNot(contains('FormatUnterminated')));
    });

    test('preserves mid-string Exception wording cleanly in domain exception messages', () async {
      await state.processRawJson(sampleJson);
      when(() => mockRepo.importData(any())).thenThrow(
        HistoricalImportException('Server reported FormatException: bad payload'),
      );

      final success = await state.confirmAndImport();

      expect(success, isFalse);
      expect(state.status, ImportStateStatus.error);
      expect(state.errorMessage, 'Server reported FormatException: bad payload');
    });

    test('processRawJson processes JSON string directly', () async {
      await state.processRawJson(sampleJson);

      expect(state.status, ImportStateStatus.previewReady);
      expect(state.preview, isNotNull);
      expect(state.preview!.categoriesCount, 1);
    });

    test('confirmAndImport returns false if no preview exists', () async {
      final success = await state.confirmAndImport();
      expect(success, isFalse);
      expect(state.status, ImportStateStatus.initial);
    });

    test('confirmAndImport uploads payload and sets success result', () async {
      // First populate preview
      await state.processRawJson(sampleJson);
      expect(state.status, ImportStateStatus.previewReady);

      when(() => mockRepo.importData(any())).thenAnswer((_) async => sampleResult);

      final success = await state.confirmAndImport();

      expect(success, isTrue);
      expect(state.status, ImportStateStatus.success);
      expect(state.result, equals(sampleResult));
      expect(state.result!.categoriesCreated, 1);
      expect(state.result!.warnings, hasLength(1));
    });

    test('confirmAndImport handles repository error cleanly', () async {
      await state.processRawJson(sampleJson);

      when(() => mockRepo.importData(any())).thenThrow(
        HistoricalImportException('Database is currently locked by another operation'),
      );

      final success = await state.confirmAndImport();

      expect(success, isFalse);
      expect(state.status, ImportStateStatus.error);
      expect(state.errorMessage, contains('Database is currently locked'));
    });

    test('clearPreview and reset revert state to initial', () async {
      await state.processRawJson(sampleJson);
      expect(state.status, ImportStateStatus.previewReady);

      state.clearPreview();
      expect(state.status, ImportStateStatus.initial);
      expect(state.preview, isNull);

      await state.processRawJson(sampleJson);
      when(() => mockRepo.importData(any())).thenAnswer((_) async => sampleResult);
      await state.confirmAndImport();
      expect(state.status, ImportStateStatus.success);

      state.reset();
      expect(state.status, ImportStateStatus.initial);
      expect(state.result, isNull);
    });

    test('confirmAndImport blocks missing currency until explicitly confirmed and sets payload flag', () async {
      final legacyJson = jsonEncode({
        'categories': [{'name': 'Dining', 'type': 'EXPENSE'}],
        'transactions': [
          {
            'date': '2024-11-01',
            'amount': 25.0,
            'category_name': 'Dining',
            'transaction_type': 'EXPENSE',
          }
        ],
      });

      await state.processRawJson(legacyJson);
      expect(state.preview!.requiresCurrencyConfirmation, isTrue);

      final blocked = await state.confirmAndImport();
      expect(blocked, isFalse);
      expect(state.status, ImportStateStatus.error);
      verifyNever(() => mockRepo.importData(any()));

      await state.processRawJson(legacyJson);
      state.setConfirmUseDisplayCurrency(true);
      when(() => mockRepo.importData(any())).thenAnswer((_) async => sampleResult);

      final confirmed = await state.confirmAndImport();
      expect(confirmed, isTrue);
      final captured = verify(() => mockRepo.importData(captureAny())).captured.single as Map<String, dynamic>;
      expect(captured['use_display_currency_for_missing'], isTrue);
    });
  });
}

