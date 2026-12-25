import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/auth_state.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/register_screen.dart';
import '../features/shell/main_shell.dart';
import '../features/home/home_screen.dart';
import '../features/transactions/transactions_screen.dart';
import '../features/transactions/transaction_form_screen.dart';
import '../features/transactions/models/transaction.dart';
import '../features/budgets/budgets_screen.dart';
import '../features/analytics/analytics_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/exchange_rates/exchange_rates_screen.dart';
import '../features/categories/categories_screen.dart';
import '../features/payment_methods/payment_methods_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/historical_import/historical_import_screen.dart';

class AppRouter {
  final AuthState authState;

  AppRouter(this.authState);

  late final GoRouter router = GoRouter(
    initialLocation: '/',
    refreshListenable: authState,
    redirect: (context, state) {
      final status = authState.status;

      // Still loading authentication state, stay where we are (or show splash)
      if (status == AuthStatus.initial || status == AuthStatus.loading) {
        return null;
      }

      final isGoingToLogin = state.matchedLocation == '/login';
      final isGoingToRegister = state.matchedLocation == '/register';
      final isUnauthenticated = status == AuthStatus.unauthenticated;

      if (isUnauthenticated) {
        // If unauthenticated and going to register, allow it.
        // Otherwise, redirect to login.
        return isGoingToRegister ? null : '/login';
      }

      // If authenticated but trying to go to login/register, redirect to home.
      if (isGoingToLogin || isGoingToRegister) {
        return '/';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => LoginScreen(authState: authState),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) => RegisterScreen(authState: authState),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return ListenableBuilder(
            listenable: authState,
            builder: (context, _) {
              if (authState.status == AuthStatus.loading || authState.status == AuthStatus.initial) {
                return const Scaffold(body: Center(child: CircularProgressIndicator()));
              }
              return MainShell(navigationShell: navigationShell);
            },
          );
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                builder: (context, state) => HomeScreen(authState: authState),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/transactions',
                builder: (context, state) => const TransactionsScreen(),
                routes: [
                  GoRoute(
                    path: 'add',
                    builder: (context, state) => TransactionFormScreen(authState: authState),
                  ),
                  GoRoute(
                    path: ':id/edit',
                    builder: (context, state) {
                      final transaction = state.extra as Transaction?;
                      return TransactionFormScreen(
                        authState: authState,
                        transaction: transaction,
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/budgets',
                builder: (context, state) => BudgetsScreen(authState: authState),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/analytics',
                builder: (context, state) => const AnalyticsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (context, state) => ProfileScreen(authState: authState),
                routes: [
                  GoRoute(
                    path: 'categories',
                    builder: (context, state) => const CategoriesScreen(),
                  ),
                  GoRoute(
                    path: 'payment-methods',
                    builder: (context, state) => const PaymentMethodsScreen(),
                  ),
                  GoRoute(
                    path: 'settings',
                    builder: (context, state) => SettingsScreen(authState: authState),
                  ),
                  GoRoute(
                    path: 'exchange-rates',
                    builder: (context, state) => ExchangeRatesScreen(
                      defaultBaseCurrency: authState.effectiveReportingCurrency,
                    ),
                  ),
                  GoRoute(
                    path: 'import-data',
                    builder: (context, state) => HistoricalImportScreen(authState: authState),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
}
