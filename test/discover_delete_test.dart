import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:atomfit/data/store.dart';
import 'package:atomfit/main.dart';
import 'package:atomfit/models/app_models.dart';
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

Future<AppState> _signedInState() async {
  final AppState state = AppState(store: _MemoryStore());
  await state.load();
  state.isLoggedIn = true;
  state.personalDetailsComplete = true;
  return state;
}

void _usePhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(360 * 3, 640 * 3);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _openDiscover(WidgetTester tester, AppState state) async {
  await tester.pumpWidget(AtomFitApp(state: state));
  await tester.pump();
  await tester.tap(find.text('Discover'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _search(WidgetTester tester, String query) async {
  await tester.enterText(find.byType(TextField).first, query);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump();
}

void main() {
  setUp(() async {
    await loadAppFonts();
  });

  testWidgets('built-in exercises have no delete action',
      (WidgetTester tester) async {
    _usePhoneSize(tester);
    final AppState state = await _signedInState();
    await _openDiscover(tester, state);

    expect(find.byTooltip(AfStrings.discoverDeleteTooltip), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a custom exercise can be cancelled, then deleted',
      (WidgetTester tester) async {
    _usePhoneSize(tester);
    final AppState state = await _signedInState();
    final Exercise custom = state.addExerciseToWorkoutAndProgram(
      name: 'Zercher squat',
      sets: 3,
      reps: 8,
      weightKg: 25,
      category: 'other',
    );
    await _openDiscover(tester, state);
    await _search(tester, 'Zercher');

    expect(state.catalogueSearch, 'Zercher');
    expect(
      state.catalogue
          .where(state.matchesCatalogueFilters)
          .map((Exercise e) => e.name),
      <String>['Zercher squat'],
    );
    expect(find.text('Zercher squat'), findsOneWidget);
    expect(find.byTooltip(AfStrings.discoverDeleteTooltip), findsOneWidget);

    // Cancel keeps the exercise.
    await tester.tap(find.byTooltip(AfStrings.discoverDeleteTooltip));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      find.text(
        AfStrings.fill(
          AfStrings.discoverDeleteTitle,
          <String, Object?>{'name': 'Zercher squat'},
        ),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text(AfStrings.cancel));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(state.findExercise('Zercher squat'), isNotNull);

    // Confirm removes it from Discover, the catalogue and every program.
    await tester.tap(find.byTooltip(AfStrings.discoverDeleteTooltip));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text(AfStrings.delete));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();

    expect(state.findExercise('Zercher squat'), isNull);
    expect(state.catalogue.any((Exercise e) => e.id == custom.id), isFalse);
    for (final Program program in state.programs) {
      expect(
        program.exercises
            .where((ProgramExercise e) => e.name == 'Zercher squat'),
        isEmpty,
      );
    }
    expect(find.text('Zercher squat'), findsNothing);
    expect(find.byTooltip(AfStrings.discoverDeleteTooltip), findsNothing);
    expect(
      state.toastText,
      AfStrings.fill(
        AfStrings.discoverDeletedToast,
        <String, Object?>{'name': 'Zercher squat'},
      ),
    );
    expect(tester.takeException(), isNull);
    // Let the toast timer finish so no timer is left pending.
    await tester.pump(const Duration(seconds: 3));
    expect(state.toastText, isNull);
  });
}
