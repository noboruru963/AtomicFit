import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:atomfit/app/shell.dart';
import 'package:atomfit/data/store.dart';
import 'package:atomfit/main.dart';
import 'package:atomfit/screens/active_workout_screen.dart';
import 'package:atomfit/screens/home_screen.dart';
import 'package:atomfit/services/notifications.dart';
import 'package:atomfit/state/app_state.dart';
import 'package:atomfit/strings.dart';
import 'package:atomfit/widgets/af_widgets.dart';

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

Future<AppState> _freshState() async {
  final AppState state = AppState(store: _MemoryStore());
  await state.load();
  state.isLoggedIn = true;
  state.personalDetailsComplete = true;
  state.settings = state.settings.copyWith(
    bellSound: false,
    hapticFeedback: false,
  );
  return state;
}

void _setUpPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(360 * 3, 640 * 3);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pumpSettings(WidgetTester tester, AppState state) async {
  await tester.pumpWidget(AtomFitApp(state: state));
  await tester.pump();
  Navigator.of(tester.element(find.byType(HomeScreen)))
      .pushNamed(AfScreen.settings);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(find.text(AfStrings.settingsSectionPreferences));
  await tester.pump();
}

Finder _openOnRestEndToggle() {
  final Finder row = find.ancestor(
    of: find.text(AfStrings.settingsOpenOnRestEndTitle),
    matching: find.byType(AfSettingRow),
  );
  return find.descendant(of: row, matching: find.byType(AfToggle));
}

void main() {
  testWidgets('Preferences explains and gates the rest-end auto-open toggle',
      (WidgetTester tester) async {
    await loadAppFonts();
    _setUpPhone(tester);

    final AppState state = await _freshState();
    await _pumpSettings(tester, state);

    expect(find.text(AfStrings.settingsOpenOnRestEndTitle), findsOneWidget);
    expect(find.text(AfStrings.settingsOpenOnRestEndDesc), findsOneWidget);
    final Finder toggle = _openOnRestEndToggle();
    expect(tester.widget<AfToggle>(toggle).value, isFalse);

    await tester.ensureVisible(toggle);
    await tester.pump();
    await tester.tap(toggle);
    await tester.pump();
    expect(
      find.text(AfStrings.settingsOpenOnRestEndExplainTitle),
      findsOneWidget,
    );
    expect(
      find.text(AfStrings.settingsOpenOnRestEndExplainBody),
      findsOneWidget,
    );

    // Cancelling the explanation leaves the preference off.
    await tester.tap(find.text(AfStrings.cancel));
    await tester.pump();
    expect(state.settings.openAppOnRestEnd, isFalse);
    expect(tester.widget<AfToggle>(toggle).value, isFalse);

    await tester.tap(toggle);
    await tester.pump();
    await tester.tap(find.text(AfStrings.settingsOpenOnRestEndContinue));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(state.settings.openAppOnRestEnd, isTrue);
    expect(tester.widget<AfToggle>(toggle).value, isTrue);
    state.dispose();
  });

  testWidgets('a cold rest-end launch lands on Active workout with feedback',
      (WidgetTester tester) async {
    await loadAppFonts();
    _setUpPhone(tester);

    final AppState state = await _freshState();
    state.startProgramWorkout('p_push', 'full');
    await tester.pumpWidget(
      AtomFitApp(state: state, openRestOverOnLaunch: true),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byType(ActiveWorkoutScreen), findsOneWidget);
    expect(state.toastText, AfStrings.timerCompleteToast);
    state.dispose();
  });

  testWidgets('a live rest-end callback routes to Active workout',
      (WidgetTester tester) async {
    await loadAppFonts();
    _setUpPhone(tester);

    final AppState state = await _freshState();
    state.startProgramWorkout('p_push', 'full');
    await tester.pumpWidget(AtomFitApp(state: state));
    await tester.pump();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(AfNotifications.instance.onRestOver, isNotNull);

    AfNotifications.instance.onRestOver!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(ActiveWorkoutScreen), findsOneWidget);
    expect(state.toastText, AfStrings.timerCompleteToast);
    state.dispose();
  });
}
