import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:etracker/core/theme/app_theme.dart';
import 'package:etracker/features/historical_import/historical_import_screen.dart';
import 'package:etracker/features/historical_import/models/historical_import_result.dart';
import 'package:etracker/features/historical_import/repositories/historical_import_repository.dart';
import 'package:etracker/features/historical_import/services/file_picker_service.dart';
import 'package:etracker/features/historical_import/services/historical_import_adapter.dart';
import 'package:etracker/features/historical_import/states/historical_import_state.dart';

class MockFilePickerService extends Mock implements FilePickerService {}
class MockHistoricalImportRepository extends Mock implements HistoricalImportRepository {}

void main() {
  group('HistoricalImportScreen', () {
    late MockFilePickerService mockPicker;
    late MockHistoricalImportRepository mockRepo;
    late HistoricalImportState state;

    final testJson = jsonEncode({
      'default_currency': 'INR',
      'categories': [
        {'name': 'Food', 'type': 'EXPENSE'},
        {'name': 'Salary', 'type': 'INCOME'},
      ],
      'budgets': [
        {'category_name': 'Food', 'amount': 250.0, 'month': 11, 'year': 2024}
      ],
      'transactions': [
        {
          'date': '2024-11-02',
          'amount': 35.50,
          'category_name': 'Food',
          'transaction_type': 'EXPENSE',
        }
      ],
    });

    final testResult = HistoricalImportResult.fromJson({
      'success': true,
      'message': 'Historical data imported successfully',
      'categories': {'processed': 2, 'created': 2, 'skipped': 0},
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

    Widget createWidgetUnderTest() {
      return MaterialApp(
        home: HistoricalImportScreen(state: state),
      );
    }

    testWidgets('renders initial view with step header and selection actions', (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(createWidgetUnderTest());

      expect(find.text('Historical Data Import'), findsOneWidget);
      expect(find.text('1. Select File'), findsOneWidget);
      expect(find.text('2. Review & Confirm'), findsOneWidget);
      expect(find.text('3. Complete'), findsOneWidget);
      expect(find.text('Import Historical Records'), findsOneWidget);
      expect(find.text('Select JSON File'), findsOneWidget);
      expect(find.text('Or paste JSON directly'), findsOneWidget);
    });

    testWidgets('picking a JSON file enters preview step and shows counts and disclaimers', (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      when(() => mockPicker.pickJsonFile()).thenAnswer(
        (_) async => PickedFileData(
          name: 'financial_data.json',
          size: testJson.length,
          content: testJson,
        ),
      );

      await tester.pumpWidget(createWidgetUnderTest());

      final pickBtn = find.text('Select JSON File');
      await tester.tap(pickBtn);
      await tester.pumpAndSettle();

      // Verify preview view
      expect(find.text('financial_data.json'), findsOneWidget);
      expect(find.text('Data to Import'), findsOneWidget);
      expect(find.text('Categories'), findsOneWidget);
      expect(find.text('2'), findsNWidgets(2)); // step number 2 + categories count 2
      expect(find.text('Budgets'), findsOneWidget);
      expect(find.text('1'), findsNWidgets(2)); // 1 budget, 1 transaction
      expect(find.text('Transactions'), findsOneWidget);
      expect(find.text('Account Security Notice: Users and system payment methods are not imported. All imported categories, budgets, and transactions will belong exclusively to your authenticated account.'), findsOneWidget);
      expect(find.text('Confirm and Import'), findsOneWidget);
    });

    testWidgets('pasting raw JSON enters preview step', (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(createWidgetUnderTest());

      // Expand the paste JSON tile
      final pasteTile = find.text('Or paste JSON directly');
      await tester.tap(pasteTile);
      await tester.pumpAndSettle();

      // Enter JSON into the text field
      final textField = find.byType(TextField);
      expect(textField, findsOneWidget);
      await tester.enterText(textField, testJson);

      // Tap Validate and Preview
      final previewBtn = find.text('Validate and Preview');
      await tester.ensureVisible(previewBtn);
      await tester.tap(previewBtn);
      await tester.pumpAndSettle();

      expect(find.text('Data to Import'), findsOneWidget);
      expect(find.text('Confirm and Import'), findsOneWidget);
    });

    testWidgets('canceling preview returns to initial view', (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      when(() => mockPicker.pickJsonFile()).thenAnswer(
        (_) async => PickedFileData(
          name: 'financial_data.json',
          size: testJson.length,
          content: testJson,
        ),
      );

      await tester.pumpWidget(createWidgetUnderTest());

      await tester.tap(find.text('Select JSON File'));
      await tester.pumpAndSettle();

      expect(find.text('Confirm and Import'), findsOneWidget);

      final cancelBtn = find.text('Cancel & Select Different File');
      await tester.ensureVisible(cancelBtn);
      await tester.tap(cancelBtn);
      await tester.pumpAndSettle();

      expect(find.text('Import Historical Records'), findsOneWidget);
      expect(find.text('Select JSON File'), findsOneWidget);
    });

    testWidgets('full import flow: validate, preview, confirm, upload, and result summary', (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      when(() => mockPicker.pickJsonFile()).thenAnswer(
        (_) async => PickedFileData(
          name: 'financial_data.json',
          size: testJson.length,
          content: testJson,
        ),
      );
      when(() => mockRepo.importData(any())).thenAnswer((_) async => testResult);

      await tester.pumpWidget(createWidgetUnderTest());

      // Select file -> goes to preview
      await tester.tap(find.text('Select JSON File'));
      await tester.pumpAndSettle();

      // Tap Confirm and Import
      final confirmBtn = find.text('Confirm and Import');
      await tester.ensureVisible(confirmBtn);
      await tester.tap(confirmBtn);
      await tester.pump(); // Start upload
      await tester.pumpAndSettle(); // Finish upload and show summary

      // Verify summary step
      expect(find.text('Import Completed!'), findsOneWidget);
      expect(find.text('Import Summary'), findsOneWidget);
      expect(find.text('+2 created'), findsOneWidget);
      expect(find.text('+1 created'), findsNWidgets(2)); // budgets & transactions
      expect(find.text('4'), findsOneWidget); // total processed
      expect(find.text('Server Warnings (1)'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
      expect(find.text('Import Another File'), findsOneWidget);

      // Tap Import Another File to reset
      final resetBtn = find.text('Import Another File');
      await tester.ensureVisible(resetBtn);
      await tester.tap(resetBtn);
      await tester.pumpAndSettle();

      expect(find.text('Import Historical Records'), findsOneWidget);
    });

    testWidgets('displays error card when import fails', (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      when(() => mockPicker.pickJsonFile()).thenAnswer(
        (_) async => PickedFileData(
          name: 'financial_data.json',
          size: testJson.length,
          content: testJson,
        ),
      );
      when(() => mockRepo.importData(any())).thenThrow(
        HistoricalImportException('Network connection failed'),
      );

      await tester.pumpWidget(createWidgetUnderTest());

      await tester.tap(find.text('Select JSON File'));
      await tester.pumpAndSettle();

      final confirmBtn = find.text('Confirm and Import');
      await tester.ensureVisible(confirmBtn);
      await tester.tap(confirmBtn);
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.text('Import Error'), findsOneWidget);
      expect(find.text('Network connection failed'), findsOneWidget);
      expect(find.text('Try Importing Again'), findsOneWidget);
      expect(find.text('Select a Different File'), findsOneWidget);
    });

    testWidgets('renders step indicator without overflow across all states at Pixel 9 width (411dp)', (tester) async {
      // Pixel 9 metrics: 1080x2424 physical pixels at 2.625 DPR (~411.4dp logical width)
      tester.view.physicalSize = const Size(1080, 2424);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      when(() => mockPicker.pickJsonFile()).thenAnswer(
        (_) async => PickedFileData(
          name: 'financial_data.json',
          size: testJson.length,
          content: testJson,
        ),
      );
      when(() => mockRepo.importData(any())).thenAnswer((_) async => testResult);

      await tester.pumpWidget(createWidgetUnderTest());

      // Step 1: selection state
      expect(find.text('1. Select File'), findsOneWidget);
      expect(find.text('2. Review & Confirm'), findsOneWidget);
      expect(find.text('3. Complete'), findsOneWidget);
      expect(find.byIcon(Icons.check), findsNothing);
      expect(tester.takeException(), isNull);

      // Step 2: preview state
      await tester.tap(find.text('Select JSON File'));
      await tester.pumpAndSettle();
      expect(find.text('Confirm and Import'), findsOneWidget);
      expect(find.byIcon(Icons.check), findsOneWidget); // step 1 completed
      expect(tester.takeException(), isNull);

      // Step 3: result state
      final confirmBtn = find.text('Confirm and Import');
      await tester.ensureVisible(confirmBtn);
      await tester.tap(confirmBtn);
      await tester.pumpAndSettle();
      expect(find.text('Import Completed!'), findsOneWidget);
      expect(find.byIcon(Icons.check), findsNWidgets(2)); // steps 1 and 2 completed
      expect(tester.takeException(), isNull);

      // Error state from malformed JSON (returns to step 1)
      final anotherBtn = find.text('Import Another File');
      await tester.ensureVisible(anotherBtn);
      await tester.tap(anotherBtn);
      await tester.pumpAndSettle();

      when(() => mockPicker.pickJsonFile()).thenAnswer(
        (_) async => const PickedFileData(
          name: 'bad.json',
          size: 44,
          content: '{\n  "categories": [\n    {"name": "BrokenJson',
        ),
      );
      await tester.tap(find.text('Select JSON File'));
      await tester.pumpAndSettle();
      expect(find.text('Import Error'), findsOneWidget);
      expect(
        find.text('Invalid JSON format: Unterminated string (line 3, character 25).'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('uses onPrimary text contrast on active step and errorContainer on error in Dark Theme', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ThemeMode.dark,
          home: HistoricalImportScreen(state: state),
        ),
      );

      // Step 1 is active in Dark Theme: number '1' must use colorScheme.onPrimary (black), not Colors.white
      final activeStepText = tester.widget<Text>(find.text('1'));
      expect(activeStepText.style?.color, AppTheme.darkTheme.colorScheme.onPrimary);
      expect(activeStepText.style?.color, isNot(Colors.white));

      // Inactive step 2 uses onSurfaceVariant
      final inactiveStepText = tester.widget<Text>(find.text('2'));
      expect(
        inactiveStepText.style?.color,
        AppTheme.darkTheme.colorScheme.onSurfaceVariant,
      );

      // Trigger error state and verify dark-theme errorContainer contrast
      when(() => mockPicker.pickJsonFile()).thenAnswer(
        (_) async => const PickedFileData(
          name: 'bad.json',
          size: 10,
          content: '{bad',
        ),
      );
      await tester.tap(find.text('Select JSON File'));
      await tester.pumpAndSettle();

      final errorText = tester.widget<Text>(
        find.textContaining('Invalid JSON format:'),
      );
      expect(errorText.style?.color, AppTheme.darkTheme.colorScheme.onErrorContainer);
      expect(tester.takeException(), isNull);
    });

    testWidgets('requires checkbox confirmation before confirming legacy JSON without currency', (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final legacyJson = jsonEncode({
        'categories': [{'name': 'Food', 'type': 'EXPENSE'}],
        'transactions': [
          {
            'date': '2024-11-02',
            'amount': 35.50,
            'category_name': 'Food',
            'transaction_type': 'EXPENSE',
          }
        ],
      });

      when(() => mockPicker.pickJsonFile()).thenAnswer(
        (_) async => PickedFileData(
          name: 'legacy.json',
          size: legacyJson.length,
          content: legacyJson,
        ),
      );
      when(() => mockRepo.importData(any())).thenAnswer((_) async => testResult);

      await tester.pumpWidget(createWidgetUnderTest());
      await tester.tap(find.text('Select JSON File'));
      await tester.pumpAndSettle();

      // Confirm button is initially disabled when missing currency is unconfirmed
      final confirmText = find.text('Confirm and Import');
      expect(confirmText, findsOneWidget);
      final confirmCheckbox = find.byType(CheckboxListTile);
      expect(confirmCheckbox, findsOneWidget);

      await tester.tap(confirmText);
      await tester.pump();
      verifyNever(() => mockRepo.importData(any()));

      await tester.ensureVisible(confirmCheckbox);
      await tester.tap(confirmCheckbox);
      await tester.pumpAndSettle();

      await tester.ensureVisible(confirmText);
      await tester.tap(confirmText);
      await tester.pumpAndSettle();

      final captured = verify(() => mockRepo.importData(captureAny())).captured.single as Map<String, dynamic>;
      expect(captured['use_display_currency_for_missing'], isTrue);
      expect(find.text('Import Completed!'), findsOneWidget);
    });
  });
}
