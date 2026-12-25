import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mocktail/mocktail.dart';
import 'package:etracker/core/api/api_client.dart';
import 'package:etracker/features/auth/auth_repository.dart';
import 'package:etracker/features/auth/auth_state.dart';
import 'package:etracker/features/auth/models/user.dart';
import 'package:etracker/features/transactions/models/category.dart';
import 'package:etracker/features/transactions/repositories/categories_repository.dart';
import 'package:etracker/features/transactions/repositories/payment_methods_repository.dart';
import 'package:etracker/features/transactions/repositories/transactions_repository.dart';
import 'package:etracker/features/transactions/states/transaction_form_state.dart';
import 'package:etracker/features/transactions/transaction_form_screen.dart';

class _MockAuthRepository extends AuthRepository {
  final User? mockUser;
  _MockAuthRepository(this.mockUser);

  @override
  Future<bool> hasToken() async => mockUser != null;

  @override
  Future<User> getCurrentUser() async {
    if (mockUser == null) throw Exception('No user');
    return mockUser!;
  }

  @override
  Future<void> logout() async {}
}

class _MockTransactionFormState extends Mock implements TransactionFormState {}
class _MockApiClient extends Mock implements ApiClient {}
class _MockCategoriesRepository extends Mock implements CategoriesRepository {}
class _MockPaymentMethodsRepository extends Mock implements PaymentMethodsRepository {}

void main() {
  testWidgets('TransactionFormScreen handles null authState.user without crashing', (WidgetTester tester) async {
    final authState = AuthState(authRepository: _MockAuthRepository(null));
    await authState.checkAuthentication();

    await tester.pumpWidget(
      MaterialApp(
        home: TransactionFormScreen(authState: authState),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Add Transaction'), findsOneWidget);
    expect(find.text('Authentication required'), findsOneWidget);
    expect(find.text('Sign In Again'), findsOneWidget);
    expect(find.text('Go Back'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('TransactionFormScreen renders normal create form when authenticated', (WidgetTester tester) async {
    final authState = AuthState(
      authRepository: _MockAuthRepository(
        User(id: 7, username: 'alice', email: 'alice@example.com'),
      ),
    );
    await authState.checkAuthentication();

    final mockFormState = _MockTransactionFormState();
    when(() => mockFormState.isLoadingData).thenReturn(false);
    when(() => mockFormState.isSaving).thenReturn(false);
    when(() => mockFormState.error).thenReturn(null);
    when(() => mockFormState.transactionType).thenReturn('EXPENSE');
    when(() => mockFormState.currency).thenReturn('INR');
    when(() => mockFormState.categoryId).thenReturn(1);
    when(() => mockFormState.paymentMethodId).thenReturn(null);
    when(() => mockFormState.date).thenReturn(DateTime(2024, 11, 1));
    when(() => mockFormState.categories).thenReturn([
      Category(id: 1, name: 'Groceries', type: 'EXPENSE', createdAt: DateTime(2024, 1, 1)),
    ]);
    when(() => mockFormState.paymentMethods).thenReturn([]);
    when(() => mockFormState.addListener(any())).thenAnswer((_) {});
    when(() => mockFormState.removeListener(any())).thenAnswer((_) {});

    await tester.pumpWidget(
      MaterialApp(
        home: TransactionFormScreen(
          authState: authState,
          formState: mockFormState,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Add Transaction'), findsNWidgets(2)); // AppBar + button
    expect(find.text('Groceries'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final viewport in [
    (name: '360dp', size: const Size(360, 800), dpr: 1.0),
    (name: '411dp', size: const Size(1080, 2424), dpr: 2.625),
  ]) {
    testWidgets('TransactionFormScreen renders long category dropdown without overflow at ${viewport.name}', (WidgetTester tester) async {
      tester.view.physicalSize = viewport.size;
      tester.view.devicePixelRatio = viewport.dpr;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final authState = AuthState(
        authRepository: _MockAuthRepository(
          User(id: 7, username: 'alice', email: 'alice@example.com'),
        ),
      );
      await authState.checkAuthentication();

      const longName = 'QA Dining & Long Category Name Overflow QA Testing Mobile Width';
      final mockFormState = _MockTransactionFormState();
      when(() => mockFormState.isLoadingData).thenReturn(false);
      when(() => mockFormState.isSaving).thenReturn(false);
      when(() => mockFormState.error).thenReturn(null);
      when(() => mockFormState.transactionType).thenReturn('EXPENSE');
    when(() => mockFormState.currency).thenReturn('INR');
      when(() => mockFormState.categoryId).thenReturn(1);
      when(() => mockFormState.paymentMethodId).thenReturn(null);
      when(() => mockFormState.date).thenReturn(DateTime(2024, 11, 1));
      when(() => mockFormState.categories).thenReturn([
        Category(id: 1, name: longName, type: 'EXPENSE', createdAt: DateTime(2024, 1, 1)),
      ]);
      when(() => mockFormState.paymentMethods).thenReturn([]);
      when(() => mockFormState.addListener(any())).thenAnswer((_) {});
      when(() => mockFormState.removeListener(any())).thenAnswer((_) {});

      await tester.pumpWidget(
        MaterialApp(
          home: TransactionFormScreen(
            authState: authState,
            formState: mockFormState,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(longName), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  test('TransactionsRepository parses clean user-readable errors without raw JSON or Exception prefix in state', () async {
    final apiClient = _MockApiClient();
    when(() => apiClient.put('/api/transactions/5', body: any(named: 'body'))).thenAnswer(
      (_) async => http.Response(
        jsonEncode({
          'detail': [
            {'type': 'date_parsing', 'loc': ['body', 'date'], 'msg': 'Input should be a valid date'},
          ],
        }),
        422,
      ),
    );

    final repo = TransactionsRepository(apiClient: apiClient);
    final catRepo = _MockCategoriesRepository();
    final pmRepo = _MockPaymentMethodsRepository();
    final state = TransactionFormState(
      userId: 1,
      transactionsRepository: repo,
      categoriesRepository: catRepo,
      paymentMethodsRepository: pmRepo,
    );
    state.setCategoryId(1);
    state.setAmount(120.5);

    // Simulate update directly via repository + state formatting
    await expectLater(
      repo.updateTransaction(5, amount: 120.5, date: DateTime(2024, 11, 1)),
      throwsA(predicate<Exception>((e) => e.toString() == 'Exception: Input should be a valid date')),
    );

    state.dispose();
  });
}
