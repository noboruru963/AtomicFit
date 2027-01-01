import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:atomfit/data/store.dart';
import 'package:atomfit/main.dart';
import 'package:atomfit/state/app_state.dart';
import 'package:atomfit/strings.dart';

import 'helpers/fonts.dart';

class _MemoryStore implements AtomFitStore {
  Map<String, dynamic>? data;

  @override
  Future<Map<String, dynamic>?> read() async => data;

  @override
  Future<void> write(Map<String, dynamic> document) async {
    data = document;
  }
}

void main() {
  testWidgets('shows the home screen', (WidgetTester tester) async {
    await loadAppFonts();
    final AppState state = AppState(store: _MemoryStore());
    await state.load();
    state.isLoggedIn = true;

    await tester.pumpWidget(AtomFitApp(state: state));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
    expect(find.text(AfStrings.appName), findsOneWidget);
    expect(find.text(AfStrings.homeMyPrograms), findsOneWidget);
  });

  testWidgets('opens on the login screen when nobody is signed in',
      (WidgetTester tester) async {
    await loadAppFonts();
    final AppState state = AppState(store: _MemoryStore());
    await state.load();

    await tester.pumpWidget(AtomFitApp(state: state));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
    expect(find.text(AfStrings.loginTitle), findsOneWidget);
  });

  testWidgets('unknown login offers Create account instead of auto-registering',
      (WidgetTester tester) async {
    await loadAppFonts();
    final _MemoryStore store = _MemoryStore();
    final AppState state = AppState(store: store);
    await state.load();

    await tester.pumpWidget(AtomFitApp(state: state));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final Finder fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'ghost@example.com');
    await tester.enterText(fields.at(1), 'secret123');
    final Finder loginButton = find.text(AfStrings.loginButton);
    await tester.ensureVisible(loginButton);
    await tester.tap(loginButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(AfStrings.loginAccountNotFound), findsWidgets);
    expect(find.text(AfStrings.loginNotFoundTitle), findsOneWidget);
    final Finder createInDialog = find.descendant(
      of: find.byType(Dialog),
      matching: find.text(AfStrings.loginNotFoundCreate),
    );
    expect(createInDialog, findsOneWidget);
    expect(state.isLoggedIn, isFalse);
    expect(state.accounts, hasLength(2));

    await tester.tap(createInDialog);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(AfStrings.registerTitle), findsOneWidget);
    state.dispose();
  });

  testWidgets('Forgot password explains there is no email reset',
      (WidgetTester tester) async {
    await loadAppFonts();
    final AppState state = AppState(store: _MemoryStore());
    await state.load();

    await tester.pumpWidget(AtomFitApp(state: state));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text(AfStrings.loginForgotPassword));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(AfStrings.forgotTitle), findsWidgets);
    expect(find.text(AfStrings.forgotBody), findsOneWidget);
    expect(find.text(AfStrings.forgotClose), findsOneWidget);
    expect(find.text('Send Reset Link'), findsNothing);

    await tester.tap(find.text(AfStrings.forgotClose));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(AfStrings.forgotBody), findsNothing);
    expect(state.toastText, isNull);
    state.dispose();
  });
}
