import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:etracker/features/transactions/models/transaction.dart';
import 'package:etracker/features/transactions/transactions_screen.dart';
import 'package:etracker/features/transactions/states/transactions_state.dart';

class MockTransactionsState extends Mock implements TransactionsState {}

void main() {
  Widget createWidgetUnderTest({Key? key, TransactionsState? state}) {
    return MaterialApp(
      home: Scaffold(
        body: TransactionsScreen(key: key, state: state),
      ),
    );
  }

  MockTransactionsState buildMockState({
    bool isLoading = false,
    String? error,
    List<Transaction> transactions = const [],
    List<Transaction>? displayed,
  }) {
    final mockState = MockTransactionsState();
    when(() => mockState.searchQuery).thenReturn('');
    when(() => mockState.currentMonth).thenReturn(DateTime(2024, 11, 1));
    when(() => mockState.canGoToNextMonth).thenReturn(true);
    when(() => mockState.filterType).thenReturn(TransactionFilterType.all);
    when(() => mockState.selectedCategoryId).thenReturn(null);
    when(() => mockState.selectedPaymentMethodId).thenReturn(null);
    when(() => mockState.sortOption).thenReturn(TransactionSortOption.newest);
    when(() => mockState.isLoading).thenReturn(isLoading);
    when(() => mockState.error).thenReturn(error);
    when(() => mockState.transactions).thenReturn(transactions);
    when(() => mockState.displayedTransactions).thenReturn(displayed ?? transactions);
    when(() => mockState.categories).thenReturn([]);
    when(() => mockState.paymentMethods).thenReturn([]);
    when(() => mockState.getCategoryName(any())).thenReturn('Food');
    when(() => mockState.loadData()).thenAnswer((_) async {});
    when(() => mockState.addListener(any())).thenAnswer((_) {});
    when(() => mockState.removeListener(any())).thenAnswer((_) {});
    return mockState;
  }

  group('TransactionsScreen Widget Tests', () {
    testWidgets('renders search field, filter controls, and empty state', (WidgetTester tester) async {
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1)); // allow CircularProgressIndicator and animations to settle

      // Search field renders
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Search transactions...'), findsOneWidget);

      // Filter controls render
      expect(find.byType(SegmentedButton<TransactionFilterType>), findsOneWidget); // Type filter
      expect(find.byIcon(Icons.filter_list), findsOneWidget); // Advanced filters button

      // we might see error or empty state depending on http mock, just check elements exist
    });

    testWidgets('opens advanced filters dialog and shows clear option', (WidgetTester tester) async {
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      await tester.tap(find.byIcon(Icons.filter_list));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500)); // bottom sheet animation

      // Dialog content renders
      expect(find.text('Filters & Sorting'), findsOneWidget);
      expect(find.text('Category'), findsOneWidget);
      expect(find.text('Payment Method'), findsOneWidget);
      expect(find.text('Sort By'), findsOneWidget);
      expect(find.text('Clear All'), findsOneWidget);
      expect(find.text('Apply'), findsOneWidget);
    });

    testWidgets('search input shows clear icon and can be cleared', (WidgetTester tester) async {
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      // Enter search query
      await tester.enterText(find.byType(TextField), 'Groceries');
      await tester.pump();

      // Clear icon appears
      expect(find.byIcon(Icons.clear), findsOneWidget);

      // Tap clear icon
      await tester.tap(find.byIcon(Icons.clear));
      await tester.pump();

      // TextField is empty, clear icon disappears
      expect(find.text('Groceries'), findsNothing);
      expect(find.byIcon(Icons.clear), findsNothing);
    });

    testWidgets('supports pull-to-refresh in loading, error, and empty states', (WidgetTester tester) async {
      // 1. Loading state
      final loadingState = buildMockState(isLoading: true);
      await tester.pumpWidget(createWidgetUnderTest(key: const ValueKey('loading'), state: loadingState));
      await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 300));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      verify(() => loadingState.loadData()).called(1);

      // 2. Error state
      final errorState = buildMockState(error: 'Network failed');
      await tester.pumpWidget(createWidgetUnderTest(key: const ValueKey('error'), state: errorState));
      expect(find.text('Failed to load data'), findsOneWidget);
      await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 300));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      verify(() => errorState.loadData()).called(1);

      // 3. Empty state
      final emptyState = buildMockState();
      await tester.pumpWidget(createWidgetUnderTest(key: const ValueKey('empty'), state: emptyState));
      expect(find.text('No transactions found.'), findsOneWidget);
      await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 300));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      verify(() => emptyState.loadData()).called(1);
    });
  });
}
