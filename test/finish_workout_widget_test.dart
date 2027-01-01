import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:atomfit/app/shell.dart';
import 'package:atomfit/data/store.dart';
import 'package:atomfit/main.dart';
import 'package:atomfit/models/app_models.dart';
import 'package:atomfit/screens/home_screen.dart';
import 'package:atomfit/screens/workout_complete_screen.dart';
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
  return state;
}

LoggedSet _loggedSet(String exercise, double kg, int reps) {
  final String stamp = DateTime.now().toUtc().toIso8601String();
  return LoggedSet(
    id: 'set_1',
    userId: 'u_alex_01',
    exerciseName: exercise,
    setNo: 1,
    exerciseSetNo: 1,
    weightKg: kg,
    reps: reps,
    restS: 120,
    inputMethod: 'manual',
    loggedAtUtc: stamp,
    createdAtUtc: stamp,
    updatedAtUtc: stamp,
  );
}

WorkoutSession _priorSession({
  required String id,
  required double volume,
}) {
  return WorkoutSession(
    id: id,
    userId: 'u_alex_01',
    name: 'Push Day',
    programId: 'p_push',
    type: 'full',
    dateLabel: 'Oct 17, 10:00',
    dayOfMonth: 17,
    startedAtUtc: '2026-10-17T10:00:00.000Z',
    durationMin: 20,
    reps: 0,
    volume: volume,
    setsCount: 0,
    methods: const <String>['manual'],
    setsDetail: const <LoggedSet>[],
    createdAtUtc: '2026-10-17T10:00:00.000Z',
    updatedAtUtc: '2026-10-17T10:00:00.000Z',
  );
}

Finder _dialogFinishButton() => find.descendant(
      of: find.byType(Dialog),
      matching: find.text(AfStrings.workoutFinishConfirmAction),
    );

void _setUpPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(360 * 3, 640 * 3);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void _configureActiveWorkout(
  AppState state, {
  required List<LoggedSet> sets,
}) {
  final Program push =
      state.programs.firstWhere((Program p) => p.id == 'p_push');
  state.activeWorkout = state.activeWorkout.copyWith(
    programId: 'p_push',
    sessionName: 'Push Day',
    sessionType: 'full',
    exercises: push.exercises,
    currentExercise: 'Chest press',
    weightInput: '22.5',
    repsInput: 8,
    sets: sets,
  );
}

Future<void> _pumpRoute(
  WidgetTester tester,
  AppState state,
  String route,
) async {
  await tester.pumpWidget(AtomFitApp(state: state));
  await tester.pump();
  Navigator.of(tester.element(find.byType(HomeScreen))).pushNamed(route);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('Finish Workout asks first; Cancel keeps the workout',
      (WidgetTester tester) async {
    await loadAppFonts();
    _setUpPhone(tester);

    final AppState state = await _freshState();
    state.history = <WorkoutSession>[
      _priorSession(id: 'prior', volume: 1500),
    ];
    _configureActiveWorkout(
      state,
      sets: <LoggedSet>[_loggedSet('Chest press', 22.5, 8)],
    );
    await _pumpRoute(tester, state, AfScreen.activeWorkout);

    final Finder finishButton = find.text(AfStrings.workoutFinish);
    expect(finishButton, findsOneWidget);
    await tester.ensureVisible(finishButton);
    await tester.pump();
    await tester.tap(finishButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(AfStrings.workoutFinishConfirmTitle), findsOneWidget);
    expect(find.text(AfStrings.workoutFinishConfirmBody), findsOneWidget);
    expect(find.text(AfStrings.cancel), findsOneWidget);
    expect(_dialogFinishButton(), findsOneWidget);
    expect(state.activeWorkout.sets, hasLength(1));
    expect(state.history, hasLength(1));

    await tester.tap(find.text(AfStrings.cancel));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(AfStrings.workoutFinishConfirmTitle), findsNothing);
    expect(state.activeWorkout.sets, hasLength(1));
    expect(state.history, hasLength(1));
    expect(find.byType(WorkoutCompleteScreen), findsNothing);

    state.dispose();
  });

  testWidgets('confirming Finish saves the session and opens Workout complete',
      (WidgetTester tester) async {
    await loadAppFonts();
    _setUpPhone(tester);

    final AppState state = await _freshState();
    state.history = <WorkoutSession>[
      _priorSession(id: 'prior', volume: 1500),
    ];
    _configureActiveWorkout(
      state,
      sets: <LoggedSet>[_loggedSet('Chest press', 22.5, 8)],
    );
    await _pumpRoute(tester, state, AfScreen.activeWorkout);

    final Finder finishButton = find.text(AfStrings.workoutFinish);
    await tester.ensureVisible(finishButton);
    await tester.pump();
    await tester.tap(finishButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(_dialogFinishButton());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(WorkoutCompleteScreen), findsOneWidget);
    expect(state.history, hasLength(2));
    expect(state.history.first.type, 'full');
    expect(state.activeWorkout.sets, isEmpty);
    state.dispose();
  });

  testWidgets('Finish Workout with no sets shows the toast, not the dialog',
      (WidgetTester tester) async {
    await loadAppFonts();
    _setUpPhone(tester);

    final AppState state = await _freshState();
    _configureActiveWorkout(state, sets: const <LoggedSet>[]);
    await _pumpRoute(tester, state, AfScreen.activeWorkout);

    final Finder finishButton = find.text(AfStrings.workoutFinish);
    await tester.ensureVisible(finishButton);
    await tester.pump();
    await tester.tap(finishButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(AfStrings.workoutFinishConfirmTitle), findsNothing);
    expect(state.toastText, AfStrings.workoutFinishEmptyToast);
    expect(find.byType(WorkoutCompleteScreen), findsNothing);
    state.dispose();
  });

  testWidgets('Preferences shows the automatic micro session classifier toggle',
      (WidgetTester tester) async {
    await loadAppFonts();
    _setUpPhone(tester);

    final AppState state = await _freshState();
    await _pumpRoute(tester, state, AfScreen.settings);

    await tester.tap(find.text(AfStrings.settingsSectionPreferences));
    await tester.pump();
    expect(find.text(AfStrings.settingsAutoMicroTitle), findsOneWidget);
    expect(find.text(AfStrings.settingsAutoMicroDesc), findsOneWidget);

    final Finder row = find.ancestor(
      of: find.text(AfStrings.settingsAutoMicroTitle),
      matching: find.byType(AfSettingRow),
    );
    final Finder toggle = find.descendant(
      of: row,
      matching: find.byType(AfToggle),
    );
    expect(tester.widget<AfToggle>(toggle).value, isFalse);

    await tester.ensureVisible(toggle);
    await tester.pump();
    await tester.tap(toggle);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(state.settings.autoMicroClassifier, isTrue);
    expect(tester.widget<AfToggle>(toggle).value, isTrue);
    state.dispose();
  });

  testWidgets('finishing with the option on saves a micro session and toasts',
      (WidgetTester tester) async {
    await loadAppFonts();
    _setUpPhone(tester);

    final AppState state = await _freshState();
    state.settings = state.settings.copyWith(autoMicroClassifier: true);
    state.history = <WorkoutSession>[
      _priorSession(id: 'prior', volume: 1500),
    ];
    _configureActiveWorkout(
      state,
      sets: <LoggedSet>[_loggedSet('Chest press', 22.5, 8)],
    );
    await _pumpRoute(tester, state, AfScreen.activeWorkout);

    final Finder finishButton = find.text(AfStrings.workoutFinish);
    await tester.ensureVisible(finishButton);
    await tester.pump();
    await tester.tap(finishButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(AfStrings.workoutFinishConfirmTitle), findsOneWidget);

    await tester.tap(_dialogFinishButton());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(WorkoutCompleteScreen), findsOneWidget);
    expect(state.history.first.type, 'micro');
    expect(state.toastText, AfStrings.workoutAutoMicroToast);
    expect(state.activeWorkout.sessionType, 'full');
    state.dispose();
  });
}
