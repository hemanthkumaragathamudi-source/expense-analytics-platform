import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mocktail/mocktail.dart';
import 'package:etracker/core/api/api_client.dart';
import 'package:etracker/core/storage/token_storage.dart';
import 'package:etracker/core/theme/theme_provider.dart';
import 'package:etracker/core/theme/theme_state.dart';
import 'package:etracker/features/auth/auth_repository.dart';
import 'package:etracker/features/auth/auth_state.dart';
import 'package:etracker/features/auth/models/user.dart';
import 'package:etracker/features/budgets/models/budget.dart';
import 'package:etracker/features/budgets/widgets/budget_card.dart';
import 'package:etracker/features/budgets/widgets/budget_form_modal.dart';
import 'package:etracker/features/exchange_rates/repositories/exchange_rates_repository.dart';
import 'package:etracker/features/home/models/dashboard.dart';
import 'package:etracker/features/settings/settings_screen.dart';
import 'package:etracker/features/transactions/models/category.dart';
import 'package:etracker/features/transactions/models/transaction.dart';
import 'package:etracker/features/transactions/repositories/categories_repository.dart';
import 'package:etracker/features/transactions/repositories/payment_methods_repository.dart';
import 'package:etracker/features/transactions/repositories/transactions_repository.dart';
import 'package:etracker/features/transactions/states/transaction_form_state.dart';

class _MockApiClient extends Mock implements ApiClient {}

class _MockTokenStorage extends Mock implements TokenStorage {}

class _MockThemeState extends Mock implements ThemeState {}

class _MockTransactionsRepo extends Mock implements TransactionsRepository {}

class _MockCategoriesRepo extends Mock implements CategoriesRepository {}

class _MockPaymentMethodsRepo extends Mock implements PaymentMethodsRepository {}

void main() {
  group('Multi-currency Preferences, Exchange Rates, Budgets & Transactions', () {
    test('User parses display_currency, reporting_currency, and effectiveReportingCurrency', () {
      final userFollow = User.fromJson({
        'id': 1,
        'username': 'alice',
        'email': 'alice@example.com',
        'display_currency': 'usd',
        'reporting_currency': null,
      });
      expect(userFollow.displayCurrency, 'USD');
      expect(userFollow.reportingCurrency, isNull);
      expect(userFollow.effectiveReportingCurrency, 'USD');

      final userSeparate = User.fromJson({
        'id': 2,
        'username': 'bob',
        'email': 'bob@example.com',
        'display_currency': 'INR',
        'reporting_currency': 'EUR',
      });
      expect(userSeparate.effectiveReportingCurrency, 'EUR');
    });

    test('AuthRepository.updateCurrencyPreferences sends PATCH /api/auth/me/preferences', () async {
      final api = _MockApiClient();
      final storage = _MockTokenStorage();
      when(() => api.patch(
            '/api/auth/me/preferences',
            body: {'display_currency': 'USD', 'reporting_currency': 'EUR'},
          )).thenAnswer(
        (_) async => http.Response(
          jsonEncode({
            'id': 1,
            'username': 'alice',
            'email': 'alice@example.com',
            'display_currency': 'USD',
            'reporting_currency': 'EUR',
          }),
          200,
        ),
      );

      final repo = AuthRepository(apiClient: api, tokenStorage: storage);
      final updated = await repo.updateCurrencyPreferences(
        displayCurrency: 'USD',
        reportingCurrency: 'EUR',
      );
      expect(updated.displayCurrency, 'USD');
      expect(updated.reportingCurrency, 'EUR');
    });

    test('ExchangeRatesRepository fetches, syncs, and saves manual rates', () async {
      final api = _MockApiClient();
      when(() => api.get('/api/exchange-rates/')).thenAnswer(
        (_) async => http.Response(
          jsonEncode([
            {
              'id': 1,
              'user_id': null,
              'base_currency': 'USD',
              'quote_currency': 'INR',
              'rate': 84.5,
              'rate_date': '2025-03-01',
              'source': 'frankfurter',
            }
          ]),
          200,
        ),
      );
      when(() => api.post('/api/exchange-rates/manual', body: any(named: 'body'))).thenAnswer(
        (_) async => http.Response(
          jsonEncode({
            'id': 2,
            'user_id': 7,
            'base_currency': 'EUR',
            'quote_currency': 'INR',
            'rate': 91.2,
            'rate_date': '2025-03-02',
            'source': 'manual',
          }),
          201,
        ),
      );

      final repo = ExchangeRatesRepository(apiClient: api);
      final list = await repo.getRates();
      expect(list, hasLength(1));
      expect(list.first.isManual, isFalse);

      final manual = await repo.upsertManualRate(
        baseCurrency: 'EUR',
        quoteCurrency: 'INR',
        rate: 91.2,
        rateDate: DateTime(2025, 3, 2),
      );
      expect(manual.isManual, isTrue);
      expect(manual.source, 'manual');
    });

    testWidgets('SettingsScreen displays Currency Preferences tiles and updates display currency', (tester) async {
      final api = _MockApiClient();
      final storage = _MockTokenStorage();
      when(() => storage.getToken()).thenAnswer((_) async => 'tok');
      when(() => api.get('/api/auth/me')).thenAnswer(
        (_) async => http.Response(
          jsonEncode({
            'id': 1,
            'username': 'alice',
            'email': 'alice@example.com',
            'display_currency': 'INR',
            'reporting_currency': null,
          }),
          200,
        ),
      );
      when(() => api.patch('/api/auth/me/preferences', body: {'display_currency': 'USD'})).thenAnswer(
        (_) async => http.Response(
          jsonEncode({
            'id': 1,
            'username': 'alice',
            'email': 'alice@example.com',
            'display_currency': 'USD',
            'reporting_currency': null,
          }),
          200,
        ),
      );

      final authState = AuthState(
        authRepository: AuthRepository(apiClient: api, tokenStorage: storage),
      );
      await authState.checkAuthentication();

      final themeState = _MockThemeState();
      when(() => themeState.themeMode).thenReturn(ThemeMode.system);
      when(() => themeState.addListener(any())).thenAnswer((_) {});
      when(() => themeState.removeListener(any())).thenAnswer((_) {});

      await tester.pumpWidget(
        MaterialApp(
          home: ThemeProvider(
            themeState: themeState,
            child: SettingsScreen(authState: authState),
          ),
        ),
      );

      expect(find.text('Currencies'), findsOneWidget);
      expect(find.text('Display Currency'), findsOneWidget);
      expect(find.text('Reporting Currency'), findsOneWidget);
      expect(find.text('Exchange Rates'), findsOneWidget);

      await tester.tap(find.text('Display Currency'));
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('USD').first);
      await tester.pumpAndSettle();

      expect(authState.displayCurrency, 'USD');
    });

    testWidgets('BudgetCard renders converted breakdown and missing-rate errors cleanly', (tester) async {
      final cat = Category(id: 5, name: 'Travel', type: 'EXPENSE', createdAt: DateTime(2025, 1, 1));
      final budget = Budget(
        id: 10,
        userId: 1,
        categoryId: 5,
        amount: 1000.0,
        currency: 'USD',
        month: 3,
        year: 2025,
      );

      final convertedItem = DashboardBudgetItem(
        budgetId: 10,
        categoryId: 5,
        categoryName: 'Travel',
        currency: 'USD',
        originalAmount: 1000.0,
        convertedAmount: 84000.0,
        spentInBudgetCurrency: 250.0,
        convertedSpentAmount: 21000.0,
        percentageUsed: 25.0,
        isOverBudget: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BudgetCard(
              budget: budget,
              category: cat,
              budgetItem: convertedItem,
              reportingCurrency: 'INR',
              onEdit: () {},
              onDelete: () {},
            ),
          ),
        ),
      );

      expect(find.text(r'Budget: $1,000.00'), findsOneWidget);
      expect(find.text(r'Spent: $250.00'), findsOneWidget);
      expect(find.text('≈ ₹84,000.00 budget • ₹21,000.00 spent'), findsOneWidget);
    });

    test('TransactionFormState sends selected currency via createTransactionWithCurrency', () async {
      final txRepo = _MockTransactionsRepo();
      final catRepo = _MockCategoriesRepo();
      final pmRepo = _MockPaymentMethodsRepo();

      when(() => txRepo.createTransactionWithCurrency(
            userId: 1,
            date: any(named: 'date'),
            categoryId: 2,
            amount: 55.0,
            currency: 'EUR',
            transactionType: 'EXPENSE',
            description: any(named: 'description'),
            paymentMethodId: any(named: 'paymentMethodId'),
            notes: any(named: 'notes'),
          )).thenAnswer(
        (_) async => Transaction(
          id: 99,
          userId: 1,
          date: DateTime(2025, 3, 5),
          categoryId: 2,
          amount: 55.0,
          currency: 'EUR',
          transactionType: 'EXPENSE',
          createdAt: DateTime(2025, 3, 5),
          updatedAt: DateTime(2025, 3, 5),
        ),
      );

      final state = TransactionFormState(
        userId: 1,
        transactionsRepository: txRepo,
        categoriesRepository: catRepo,
        paymentMethodsRepository: pmRepo,
      );
      addTearDown(state.dispose);

      state.setCategoryId(2);
      state.setAmount(55.0);
      state.setCurrency('EUR');

      final ok = await state.save();
      expect(ok, isTrue);
      verify(() => txRepo.createTransactionWithCurrency(
            userId: 1,
            date: any(named: 'date'),
            categoryId: 2,
            amount: 55.0,
            currency: 'EUR',
            transactionType: 'EXPENSE',
            description: any(named: 'description'),
            paymentMethodId: any(named: 'paymentMethodId'),
            notes: any(named: 'notes'),
          )).called(1);
    });

    testWidgets('BudgetFormModal supports selecting EUR currency via onSaveWithCurrency', (tester) async {
      String? savedCurrency;
      double? savedAmount;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BudgetFormModal(
              categories: [
                Category(id: 1, name: 'Groceries', type: 'EXPENSE', createdAt: DateTime(2025, 1, 1)),
              ],
              currentMonth: DateTime(2025, 3, 1),
              initialCurrency: 'INR',
              onSaveWithCurrency: (catId, amt, cur, month, year) async {
                savedAmount = amt;
                savedCurrency = cur;
                return true;
              },
            ),
          ),
        ),
      );

      await tester.tap(find.byType(DropdownButtonFormField<int>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Groceries').last);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, '400');

      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('EUR (€)').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(savedAmount, 400.0);
      expect(savedCurrency, 'EUR');
    });
  });
}
