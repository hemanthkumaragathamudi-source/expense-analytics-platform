import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:etracker/features/budgets/widgets/budget_form_modal.dart';
import 'package:etracker/features/transactions/models/category.dart';

void main() {
  final categories = [
    Category(id: 1, name: 'Food', type: 'EXPENSE', createdAt: DateTime.now()),
  ];

  Future<void> fillValidBudgetForm(WidgetTester tester) async {
    await tester.tap(find.byType(DropdownButtonFormField<int>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Food').last);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, '250');
  }

  testWidgets('BudgetFormModal validation works', (WidgetTester tester) async {
    bool onSaveCalled = false;

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: BudgetFormModal(
          categories: categories,
          currentMonth: DateTime(2024, 1),
          onSave: (categoryId, amount, month, year) async {
            onSaveCalled = true;
            return true;
          },
        ),
      ),
    ));

    // Tap save without filling anything
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    // Check for validation errors
    expect(find.text('Please select a category'), findsOneWidget); // SnackBar
    expect(find.text('Please enter an amount'), findsOneWidget); // FormField
    expect(onSaveCalled, false);

    // Close SnackBar
    ScaffoldMessenger.of(tester.element(find.byType(BudgetFormModal))).hideCurrentSnackBar();
    await tester.pumpAndSettle();

    // Select Category
    await tester.tap(find.byType(DropdownButtonFormField<int>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Food').last);
    await tester.pumpAndSettle();

    // Enter invalid amount
    await tester.enterText(find.byType(TextFormField).first, '-100');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Amount must be greater than or equal to 0'), findsOneWidget);
    expect(onSaveCalled, false);

    // Enter valid amount
    await tester.enterText(find.byType(TextFormField).first, '100');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(onSaveCalled, true);
  });

  testWidgets('BudgetFormModal closes on successful save and stays open with error on failure', (WidgetTester tester) async {
    bool shouldFail = true;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => BudgetFormModal(
                    categories: categories,
                    currentMonth: DateTime(2024, 1),
                    onSave: (categoryId, amount, month, year) async {
                      if (shouldFail) {
                        throw Exception('A budget for this category, month, and year already exists');
                      }
                      return true;
                    },
                  ),
                );
              },
              child: const Text('Open Modal'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Modal'));
    await tester.pumpAndSettle();

    await fillValidBudgetForm(tester);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    // Modal must remain open and show duplicate-budget error
    expect(find.byType(BudgetFormModal), findsOneWidget);
    expect(
      find.text('A budget for this category, month, and year already exists'),
      findsOneWidget,
    );

    // Retry succeeding save closes modal cleanly
    shouldFail = false;
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.byType(BudgetFormModal), findsNothing);
  });

  testWidgets('BudgetFormModal prevents duplicate submissions while async save is pending', (WidgetTester tester) async {
    int saveCallCount = 0;
    final completer = Completer<bool>();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BudgetFormModal(
            categories: categories,
            currentMonth: DateTime(2024, 1),
            onSave: (categoryId, amount, month, year) {
              saveCallCount++;
              return completer.future;
            },
          ),
        ),
      ),
    );

    await fillValidBudgetForm(tester);

    // First tap triggers async save
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    // Second tap while pending is ignored
    await tester.tap(find.byType(ElevatedButton));
    await tester.pump();

    expect(saveCallCount, 1);

    completer.complete(true);
    await tester.pumpAndSettle();
  });

  for (final viewport in [
    (name: '360dp', size: const Size(360, 800), dpr: 1.0),
    (name: '411dp', size: const Size(1080, 2424), dpr: 2.625),
  ]) {
    testWidgets('BudgetFormModal handles long category names without overflow at ${viewport.name}', (WidgetTester tester) async {
      tester.view.physicalSize = viewport.size;
      tester.view.devicePixelRatio = viewport.dpr;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const longName = 'QA Dining & Long Category Name Overflow QA Testing Mobile Width';
      final longCategories = [
        Category(id: 1, name: longName, type: 'EXPENSE', createdAt: DateTime(2024, 1, 1)),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BudgetFormModal(
              categories: longCategories,
              currentMonth: DateTime(2024, 1),
              onSave: (_, _, _, _) async => true,
            ),
          ),
        ),
      );

      await tester.tap(find.byType(DropdownButtonFormField<int>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(longName).last);
      await tester.pumpAndSettle();

      expect(find.text(longName), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }
}
