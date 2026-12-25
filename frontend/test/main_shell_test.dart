import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:etracker/core/theme/app_theme.dart';
import 'package:etracker/features/auth/auth_state.dart';
import 'package:etracker/routing/app_router.dart';
import 'package:etracker/features/auth/auth_repository.dart';
import 'package:etracker/features/auth/models/user.dart';

class ShellMockAuthRepo extends AuthRepository {
  @override
  Future<bool> hasToken() async => true;

  @override
  Future<User> getCurrentUser() async {
    return User(id: 1, username: 'testuser', email: 'test@example.com');
  }
}

void main() {
  testWidgets('Bottom navigation switches tabs', (WidgetTester tester) async {
    final authState = AuthState(authRepository: ShellMockAuthRepo());
    await authState.checkAuthentication();
    final appRouter = AppRouter(authState);

    await tester.pumpWidget(MaterialApp.router(
      routerConfig: appRouter.router,
    ));
    await tester.pump();
    await tester.pump();

    // Verify initial tab is Home with authenticated username
    expect(find.text('Hello, testuser'), findsWidgets);

    // Tap Transactions
    await tester.tap(find.text('Transactions').last);
    await tester.pump();
    await tester.pump();
    expect(find.widgetWithText(AppBar, 'Transactions'), findsOneWidget);

    // Tap Budgets
    await tester.tap(find.text('Budgets').last);
    await tester.pump();
    await tester.pump();
    expect(find.widgetWithText(AppBar, 'Budgets'), findsOneWidget);

    // Tap Analytics
    await tester.tap(find.text('Analytics').last);
    await tester.pump();
    await tester.pump();
    expect(find.widgetWithText(AppBar, 'Analytics'), findsOneWidget);

    // Tap Profile
    await tester.tap(find.text('Profile').last);
    await tester.pump();
    await tester.pump();
    expect(find.text('Settings').first, findsOneWidget); // Found in the new ProfileScreen
  });

  for (final viewport in [
    (name: '411dp (Pixel 9)', size: const Size(1080, 2424), dpr: 2.625),
    (name: '360dp (compact Android)', size: const Size(360, 800), dpr: 1.0),
  ]) {
    testWidgets('displays all five nav labels without ellipsis truncation or overflow at ${viewport.name}', (tester) async {
      tester.view.physicalSize = viewport.size;
      tester.view.devicePixelRatio = viewport.dpr;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final authState = AuthState(authRepository: ShellMockAuthRepo());
      await authState.checkAuthentication();
      final appRouter = AppRouter(authState);

      await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.dark,
        routerConfig: appRouter.router,
      ));
      await tester.pump();
      await tester.pump();

      for (final label in ['Home', 'Transactions', 'Budgets', 'Analytics', 'Profile']) {
        final labelFinder = find.text(label);
        expect(labelFinder, findsWidgets);
        final textWidget = tester.widget<Text>(labelFinder.last);
        expect(textWidget.overflow, isNot(TextOverflow.ellipsis));
        expect(textWidget.softWrap, isFalse);
        expect(textWidget.maxLines, 1);
      }

      expect(tester.takeException(), isNull);
    });
  }
}
