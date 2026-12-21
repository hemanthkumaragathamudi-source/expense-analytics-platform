import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:etracker/features/auth/auth_repository.dart';
import 'package:etracker/features/auth/auth_state.dart';
import 'package:etracker/features/auth/models/user.dart';
import 'package:etracker/features/home/home_repository.dart';
import 'package:etracker/features/home/home_screen.dart';
import 'package:etracker/features/home/home_state.dart';
import 'package:etracker/features/home/widgets/financial_summary_card.dart';
import 'package:etracker/features/home/models/dashboard.dart';
import 'package:etracker/core/theme/app_theme.dart';

class _MockHomeRepository extends Mock implements HomeRepository {}

class _TestAuthRepository extends AuthRepository {
  final User? mockUser;
  _TestAuthRepository(this.mockUser);

  @override
  Future<bool> hasToken() async => mockUser != null;

  @override
  Future<User> getCurrentUser() async {
    if (mockUser == null) throw Exception('No user');
    return mockUser!;
  }
}

void main() {
  group('FinancialSummaryCard Widget Test', () {
    testWidgets('displays correct summary values', (WidgetTester tester) async {
      final summary = DashboardSummary(
        income: 5000.0,
        expenses: 2000.0,
        balance: 3000.0,
        transactionCount: 15,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: FinancialSummaryCard(summary: summary),
          ),
        ),
      );

      expect(find.text('Balance'), findsOneWidget);
      expect(find.text('₹3,000.00'), findsOneWidget);

      expect(find.text('Income'), findsOneWidget);
      expect(find.text('₹5,000.00'), findsOneWidget);

      expect(find.text('Expenses'), findsOneWidget);
      expect(find.text('₹2,000.00'), findsOneWidget);

      expect(find.text('Transactions'), findsOneWidget);
      expect(find.text('15'), findsOneWidget);
    });

    testWidgets('formats summary in explicit reporting currency USD', (WidgetTester tester) async {
      final summary = DashboardSummary(
        income: 1200.0,
        expenses: 400.0,
        balance: 800.0,
        transactionCount: 4,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: FinancialSummaryCard(summary: summary, currency: 'USD'),
          ),
        ),
      );

      expect(find.text(r'$800.00'), findsOneWidget);
      expect(find.text(r'$1,200.00'), findsOneWidget);
      expect(find.text(r'$400.00'), findsOneWidget);
    });
  });

  group('HomeScreen Greeting Tests', () {
    DashboardResponse buildEmptyDashboard() => DashboardResponse(
          month: 12,
          year: 2026,
          summary: DashboardSummary(income: 0, expenses: 0, balance: 0, transactionCount: 0),
          spendingByCategory: [],
          budget: DashboardBudget(
            totalBudget: 0,
            totalExpenses: 0,
            remaining: 0,
            percentageUsed: 0,
            isOverBudget: false,
          ),
          recentTransactions: [],
          insight: DashboardInsight(type: 'none', title: null, description: null),
        );

    HomeState buildMockHomeState() {
      final repo = _MockHomeRepository();
      when(() => repo.getDashboard(month: any(named: 'month'), year: any(named: 'year')))
          .thenAnswer((_) async => buildEmptyDashboard());
      return HomeState(repository: repo);
    }

    testWidgets('displays authenticated username in greeting', (WidgetTester tester) async {
      final authState = AuthState(
        authRepository: _TestAuthRepository(
          User(id: 1, username: 'johndoe', email: 'john@example.com'),
        ),
      );
      await authState.checkAuthentication();
      final homeState = buildMockHomeState();
      addTearDown(homeState.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(authState: authState, homeState: homeState),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hello, johndoe'), findsOneWidget);
    });

    testWidgets('falls back to "Hello, there" when username is empty or authState is null', (WidgetTester tester) async {
      final authStateEmpty = AuthState(
        authRepository: _TestAuthRepository(
          User(id: 1, username: '', email: 'john@example.com'),
        ),
      );
      await authStateEmpty.checkAuthentication();
      final homeState1 = buildMockHomeState();
      addTearDown(homeState1.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(authState: authStateEmpty, homeState: homeState1),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hello, there'), findsOneWidget);

      final homeState2 = buildMockHomeState();
      addTearDown(homeState2.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(homeState: homeState2),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hello, there'), findsOneWidget);
    });
  });
}
