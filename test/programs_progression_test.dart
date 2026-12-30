import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:atomfit/app/shell.dart';
import 'package:atomfit/data/program_templates.dart';
import 'package:atomfit/data/store.dart';
import 'package:atomfit/main.dart';
import 'package:atomfit/models/app_models.dart';
import 'package:atomfit/screens/programs_screen.dart';
import 'package:atomfit/state/app_state.dart';
import 'package:atomfit/strings.dart';
import 'package:atomfit/theme/app_theme.dart';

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

Future<void> _openPrograms(WidgetTester tester, AppState state) async {
  await tester.pumpWidget(AtomFitApp(state: state));
  await tester.pump();
  await tester.tap(find.text('Programs'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUp(() async {
    await loadAppFonts();
  });

  testWidgets('shows the three sections and drops the old filter chips',
      (WidgetTester tester) async {
    _usePhoneSize(tester);
    final AppState state = await _signedInState();
    await _openPrograms(tester, state);

    expect(find.text(AfStrings.programsSectionMine), findsOneWidget);
    expect(find.text(AfStrings.programsSectionPreExisting), findsOneWidget);
    expect(find.text(AfStrings.programsSectionProgression), findsOneWidget);
    expect(find.text(AfStrings.programsNew), findsOneWidget);

    // The old "All / Push Pull Leg / Upper Lower / Micro / Custom" filter row
    // is gone: "All" and "Custom" no longer appear on the Programs tab.
    expect(find.text('All'), findsNothing);
    expect(find.text('Custom'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Pre-existing programs is an empty library for now',
      (WidgetTester tester) async {
    _usePhoneSize(tester);
    final AppState state = await _signedInState();
    await _openPrograms(tester, state);

    await tester.tap(find.text(AfStrings.programsSectionPreExisting));
    await tester.pump();

    expect(
      find.text(AfStrings.programsPreExistingEmptyTitle),
      findsOneWidget,
    );
    expect(find.text(AfStrings.programsPreExistingEmptyBody), findsOneWidget);
    // The bottom navigation stays on Programs: the Programs screen is shown
    // and the section tab is selected.
    expect(find.byType(ProgramsScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Pre-existing programs renders templates when data is added',
      (WidgetTester tester) async {
    _usePhoneSize(tester);
    final AppState state = await _signedInState();
    const ProgramTemplate template = ProgramTemplate(
      id: 'tpl_full_body',
      name: 'Full Body Starter',
      description: 'Three easy full-body sessions per week.',
      splitGroup: 'Full Body',
      type: 'Ready-made',
      duration: '30 min',
      frequency: '3 days/wk',
      difficulty: 'Beginner',
      exercises: <ProgramExercise>[
        ProgramExercise(name: 'Chest press', sets: 3, reps: 10, weightKg: 15),
        ProgramExercise(name: 'Squat', sets: 3, reps: 10, weightKg: 20),
      ],
    );

    await tester.pumpWidget(
      AfAppScope(
        state: state,
        child: MaterialApp(
          theme: AfTheme.light,
          routes: <String, WidgetBuilder>{
            AfScreen.programs: (BuildContext context) => const ProgramsScreen(
                  preExistingPrograms: <ProgramTemplate>[template],
                ),
          },
          initialRoute: AfScreen.programs,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text(AfStrings.programsSectionPreExisting));
    await tester.pump();

    expect(find.text('Full Body Starter'), findsOneWidget);
    expect(
      find.text('Three easy full-body sessions per week.'),
      findsOneWidget,
    );
    expect(
      find.text(
        AfStrings.fill(AfStrings.programsMeta, <String, Object?>{
          'duration': template.duration,
          'frequency': template.frequency,
          'count': template.exercises.length,
        }),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Progression charts exercises and programs from the history',
      (WidgetTester tester) async {
    _usePhoneSize(tester);
    final SemanticsHandle semantics = tester.ensureSemantics();
    final AppState state = await _signedInState();
    await _openPrograms(tester, state);

    await tester.tap(find.text(AfStrings.programsSectionProgression));
    await tester.pump();

    expect(
      find.text(AfStrings.programsProgressionByExercise),
      findsOneWidget,
    );
    expect(find.text(AfStrings.programsProgressionByProgram), findsOneWidget);
    expect(
        find.text(AfStrings.programsProgressionWindowRecent), findsOneWidget);
    expect(find.text(AfStrings.programsProgressionWindowAll), findsOneWidget);
    expect(find.textContaining('Latest:'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('Progression chart for ')),
      findsOneWidget,
    );

    // Switch to the per-program graph: the seeded Push Day has history.
    await tester.tap(find.text(AfStrings.programsProgressionByProgram));
    await tester.pump();
    expect(
      find.bySemanticsLabel(RegExp('Progression chart for Push Day')),
      findsOneWidget,
    );
    expect(find.textContaining('Latest:'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('the Progress button on a program card opens its graph',
      (WidgetTester tester) async {
    _usePhoneSize(tester);
    final SemanticsHandle semantics = tester.ensureSemantics();
    final AppState state = await _signedInState();
    await _openPrograms(tester, state);

    await tester.tap(find.text(AfStrings.programsProgress).first);
    await tester.pump();

    // The Push Day card is the first program and it has a seeded session.
    expect(
      find.bySemanticsLabel(RegExp('Progression chart for Push Day')),
      findsOneWidget,
    );
    expect(
      find.text(AfStrings.programsProgressionProgramLabel),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('Progression shows an empty state when nothing is logged',
      (WidgetTester tester) async {
    _usePhoneSize(tester);
    final AppState state = await _signedInState();
    state.history = <WorkoutSession>[];
    await _openPrograms(tester, state);

    await tester.tap(find.text(AfStrings.programsSectionProgression));
    await tester.pump();

    expect(find.text(AfStrings.programsProgressionEmpty), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
