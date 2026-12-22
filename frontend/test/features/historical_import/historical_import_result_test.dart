import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:etracker/features/historical_import/models/historical_import_result.dart';
import 'package:etracker/features/historical_import/widgets/import_summary_card.dart';

void main() {
  group('HistoricalImportResult.fromJson', () {
    test('parses actual nested backend response with non-zero created and skipped counts', () {
      final backendJson = {
        'success': true,
        'message': 'Historical data imported successfully',
        'categories': {
          'processed': 5,
          'created': 3,
          'skipped': 2,
        },
        'budgets': {
          'processed': 4,
          'created': 1,
          'skipped': 3,
        },
        'transactions': {
          'processed': 10,
          'created': 7,
          'skipped': 3,
        },
        'warnings': [
          'Payment method "Crypto" not found; transaction recorded without payment method.',
          'Category "Miscellaneous" auto-created with default type EXPENSE.',
        ],
      };

      final result = HistoricalImportResult.fromJson(backendJson);

      expect(result.success, isTrue);
      expect(result.status, 'success');
      expect(result.message, 'Historical data imported successfully');

      // Categories counts
      expect(result.categoriesProcessed, 5);
      expect(result.categoriesCreated, 3);
      expect(result.categoriesSkipped, 2);

      // Budgets counts
      expect(result.budgetsProcessed, 4);
      expect(result.budgetsCreated, 1);
      expect(result.budgetsSkipped, 3);

      // Transactions counts
      expect(result.transactionsProcessed, 10);
      expect(result.transactionsCreated, 7);
      expect(result.transactionsSkipped, 3);

      // Total processed calculation (5 + 4 + 10 = 19)
      expect(result.totalProcessed, 19);

      // Warnings
      expect(result.warnings, hasLength(2));
      expect(result.warnings[0], contains('Crypto'));
      expect(result.warnings[1], contains('Miscellaneous'));
    });

    test('parses response with empty warnings and zero skipped counts', () {
      final backendJson = {
        'success': true,
        'message': 'Historical data imported successfully',
        'categories': {
          'processed': 2,
          'created': 2,
          'skipped': 0,
        },
        'budgets': {
          'processed': 1,
          'created': 1,
          'skipped': 0,
        },
        'transactions': {
          'processed': 3,
          'created': 3,
          'skipped': 0,
        },
        'warnings': <String>[],
      };

      final result = HistoricalImportResult.fromJson(backendJson);

      expect(result.success, isTrue);
      expect(result.categoriesCreated, 2);
      expect(result.categoriesSkipped, 0);
      expect(result.budgetsCreated, 1);
      expect(result.budgetsSkipped, 0);
      expect(result.transactionsCreated, 3);
      expect(result.transactionsSkipped, 0);
      expect(result.totalProcessed, 6); // 2 + 1 + 3
      expect(result.warnings, isEmpty);
    });

    test('handles missing or null nested sections and optional fields gracefully', () {
      final emptyJson = <String, dynamic>{};
      final result = HistoricalImportResult.fromJson(emptyJson);

      expect(result.success, isTrue);
      expect(result.message, 'Historical data imported successfully');
      expect(result.categoriesProcessed, 0);
      expect(result.categoriesCreated, 0);
      expect(result.categoriesSkipped, 0);
      expect(result.budgetsProcessed, 0);
      expect(result.budgetsCreated, 0);
      expect(result.budgetsSkipped, 0);
      expect(result.transactionsProcessed, 0);
      expect(result.transactionsCreated, 0);
      expect(result.transactionsSkipped, 0);
      expect(result.totalProcessed, 0);
      expect(result.warnings, isEmpty);
    });
  });

  group('ImportSummaryCard Widget Display', () {
    testWidgets('displays correct created, skipped, and total processed counts', (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final result = HistoricalImportResult.fromJson({
        'success': true,
        'message': 'Import completed',
        'categories': {'processed': 5, 'created': 3, 'skipped': 2},
        'budgets': {'processed': 3, 'created': 1, 'skipped': 2},
        'transactions': {'processed': 12, 'created': 8, 'skipped': 4},
        'warnings': ['Custom warning from server'],
      });

      bool donePressed = false;
      bool importAnotherPressed = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ImportSummaryCard(
                result: result,
                onDone: () => donePressed = true,
                onImportAnother: () => importAnotherPressed = true,
              ),
            ),
          ),
        ),
      );

      // Verify Header
      expect(find.text('Import Completed!'), findsOneWidget);
      expect(find.text('Import Summary'), findsOneWidget);

      // Verify Categories row (+3 created, 2 skipped)
      expect(find.text('+3 created'), findsOneWidget);
      expect(find.text('2 skipped'), findsNWidgets(2)); // Categories (2) and Budgets (2)

      // Verify Budgets row (+1 created, 2 skipped)
      expect(find.text('+1 created'), findsOneWidget);

      // Verify Transactions row (+8 created, 4 skipped)
      expect(find.text('+8 created'), findsOneWidget);
      expect(find.text('4 skipped'), findsOneWidget);

      // Verify Total Processed (5 + 3 + 12 = 20)
      expect(find.text('20'), findsOneWidget);

      // Verify Informational note on skipped items
      expect(
        find.text(
          'Skipped records were recognized as existing categories, budgets, or identical duplicate transactions to preserve data integrity.',
        ),
        findsOneWidget,
      );

      // Verify Warning Box
      expect(find.text('Server Warnings (1)'), findsOneWidget);
      expect(find.text('• Custom warning from server'), findsOneWidget);

      // Verify Actions
      await tester.tap(find.text('Done'));
      expect(donePressed, isTrue);

      await tester.tap(find.text('Import Another File'));
      expect(importAnotherPressed, isTrue);
    });
  });
}
