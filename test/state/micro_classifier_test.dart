import 'package:flutter_test/flutter_test.dart';

import 'package:atomfit/models/app_models.dart';
import 'package:atomfit/state/micro_classifier.dart';

const String _stamp = '2026-10-18T10:00:00.000Z';

const List<ProgramExercise> _planned = <ProgramExercise>[
  ProgramExercise(name: 'Chest press', sets: 2, reps: 8, weightKg: 20),
  ProgramExercise(name: 'Tricep raise', sets: 2, reps: 10, weightKg: 10),
];

LoggedSet _set(String exercise, double kg, int reps, {int no = 1}) {
  return LoggedSet(
    id: 'set_${exercise}_${kg}_${reps}_$no',
    userId: 'u_alex_01',
    exerciseName: exercise,
    setNo: no,
    exerciseSetNo: no,
    weightKg: kg,
    reps: reps,
    restS: 60,
    inputMethod: 'manual',
    loggedAtUtc: _stamp,
    createdAtUtc: _stamp,
    updatedAtUtc: _stamp,
  );
}

WorkoutSession _session({
  required String id,
  required String programId,
  required double volume,
  String at = _stamp,
  String type = 'full',
  List<WorkoutSession> children = const <WorkoutSession>[],
}) {
  return WorkoutSession(
    id: id,
    userId: 'u_alex_01',
    name: 'Workout',
    programId: programId,
    type: type,
    dateLabel: '',
    dayOfMonth: 1,
    startedAtUtc: at,
    durationMin: 20,
    reps: 0,
    volume: volume,
    setsCount: 0,
    methods: const <String>['manual'],
    setsDetail: const <LoggedSet>[],
    children: children,
    createdAtUtc: at,
    updatedAtUtc: at,
  );
}

bool _classify({
  bool enabled = true,
  String programId = 'p_push',
  List<ProgramExercise> planned = _planned,
  required List<LoggedSet> logged,
  required List<WorkoutSession> history,
}) {
  return shouldAutoClassifyMicro(
    enabled: enabled,
    programId: programId,
    plannedExercises: planned,
    loggedSets: logged,
    history: history,
  );
}

void main() {
  // 2 logged sets of "Squat" at 20 kg × 10 = 400 kg. Planned total is 4 sets.
  final List<LoggedSet> shortUnplanned = <LoggedSet>[
    _set('Squat', 20, 10, no: 1),
    _set('Squat', 20, 10, no: 2),
  ];
  final List<WorkoutSession> historyAbove = <WorkoutSession>[
    _session(id: 's1', programId: 'p_push', volume: 1000)
  ];

  group('automatic micro session classifier', () {
    test('returns true when every condition holds', () {
      expect(
        _classify(logged: shortUnplanned, history: historyAbove),
        isTrue,
      );
    });

    test('is off when the preference is off', () {
      expect(
        _classify(
          enabled: false,
          logged: shortUnplanned,
          history: historyAbove,
        ),
        isFalse,
      );
    });

    test('ignores empty workouts and workouts without a real program', () {
      expect(
        _classify(
          programId: '',
          logged: shortUnplanned,
          history: historyAbove,
        ),
        isFalse,
      );
      expect(
        _classify(
          programId: 'p_empty',
          logged: shortUnplanned,
          history: historyAbove,
        ),
        isFalse,
      );
    });

    test('requires fewer logged sets than the planned total', () {
      // Planned total is 4 sets; four logged sets is not short.
      final List<LoggedSet> enough = <LoggedSet>[
        _set('Squat', 20, 10, no: 1),
        _set('Squat', 20, 10, no: 2),
        _set('Squat', 20, 10, no: 3),
        _set('Squat', 20, 10, no: 4),
      ];
      expect(
        _classify(logged: enough, history: historyAbove),
        isFalse,
      );
    });

    test('requires exercise names that differ from the plan', () {
      // Same names (only 2 of the planned 4 sets), same volume drop.
      final List<LoggedSet> sameNames = <LoggedSet>[
        _set('Chest press', 20, 10, no: 1),
        _set('Tricep raise', 10, 10, no: 2),
      ];
      expect(
        _classify(logged: sameNames, history: historyAbove),
        isFalse,
      );
    });

    test('compares names trimmed, case-insensitive and ignoring order', () {
      final List<LoggedSet> padded = <LoggedSet>[
        _set('  chest PRESS ', 20, 10, no: 1),
        _set('TRICEP RAISE', 10, 10, no: 2),
      ];
      expect(
        _classify(logged: padded, history: historyAbove),
        isFalse,
      );
    });

    test('a missing planned exercise makes the name sets different', () {
      // Same as the first case: only "Squat" logged, so the planned chest
      // press and tricep raise are both missing.
      expect(
        _classify(logged: shortUnplanned, history: historyAbove),
        isTrue,
      );
    });

    test('an extra unplanned exercise makes the name sets different', () {
      final List<LoggedSet> extra = <LoggedSet>[
        _set('Chest press', 20, 10, no: 1),
        _set('Squat', 20, 10, no: 2),
      ];
      expect(
        _classify(logged: extra, history: historyAbove),
        isTrue,
      );
    });

    test('a renamed planned exercise makes the name sets different', () {
      final List<LoggedSet> renamed = <LoggedSet>[
        _set('Chest press', 20, 10, no: 1),
        _set('Tricep kickback', 10, 10, no: 2),
      ];
      expect(
        _classify(logged: renamed, history: historyAbove),
        isTrue,
      );
    });

    test('requires a volume drop strictly greater than 500 kg', () {
      // currentVolume = 20 × 10 × 2 = 400.
      final List<WorkoutSession> exactly500 = <WorkoutSession>[
        _session(id: 's1', programId: 'p_push', volume: 900)
      ];
      final List<WorkoutSession> over500 = <WorkoutSession>[
        _session(id: 's1', programId: 'p_push', volume: 901)
      ];

      expect(_classify(logged: shortUnplanned, history: exactly500), isFalse);
      expect(_classify(logged: shortUnplanned, history: over500), isTrue);
    });

    test('returns false without a prior session for the same program', () {
      final List<WorkoutSession> otherProgram = <WorkoutSession>[
        _session(id: 's1', programId: 'p_pull', volume: 5000),
      ];
      expect(_classify(logged: shortUnplanned, history: otherProgram), isFalse);
      expect(_classify(logged: shortUnplanned, history: const []), isFalse);
    });

    test('uses the latest prior session for the program by start time', () {
      final List<WorkoutSession> history = <WorkoutSession>[
        _session(
          id: 's_old',
          programId: 'p_push',
          volume: 3000,
          at: '2026-10-10T10:00:00.000Z',
        ),
        _session(
          id: 's_new',
          programId: 'p_push',
          volume: 900,
          at: '2026-10-17T10:00:00.000Z',
        ),
      ];
      // Newest is 900: 900 - 400 = 500, not strictly more than 500.
      expect(_classify(logged: shortUnplanned, history: history), isFalse);

      final List<WorkoutSession> newestHigh = <WorkoutSession>[
        _session(
          id: 's_old',
          programId: 'p_push',
          volume: 900,
          at: '2026-10-10T10:00:00.000Z',
        ),
        _session(
          id: 's_new',
          programId: 'p_push',
          volume: 1000,
          at: '2026-10-17T10:00:00.000Z',
        ),
      ];
      expect(_classify(logged: shortUnplanned, history: newestHigh), isTrue);
    });

    test('considers micro sessions as prior sessions', () {
      final List<WorkoutSession> history = <WorkoutSession>[
        _session(
          id: 's_micro',
          programId: 'p_push',
          volume: 1000,
          type: 'micro',
        ),
      ];
      expect(_classify(logged: shortUnplanned, history: history), isTrue);
    });

    test('skips a stitched parent and uses its children as prior sessions', () {
      final WorkoutSession earlierChild = _session(
        id: 'child_old',
        programId: 'p_push',
        volume: 700,
        at: '2026-10-16T10:00:00.000Z',
      );
      final WorkoutSession latestChild = _session(
        id: 'child_new',
        programId: 'p_push',
        volume: 1000,
        at: '2026-10-17T10:00:00.000Z',
      );
      final WorkoutSession parent = _session(
        id: 'parent',
        programId: 'p_push',
        volume: 9000,
        at: '2026-10-18T10:00:00.000Z',
        type: 'stitched',
        children: <WorkoutSession>[earlierChild, latestChild],
      );

      // Parent is skipped; the latest child is 1000 → 1000 - 400 > 500.
      expect(
        _classify(logged: shortUnplanned, history: <WorkoutSession>[parent]),
        isTrue,
      );

      // If only the parent had enough volume it cannot count.
      final WorkoutSession lowLatest = _session(
        id: 'child_new',
        programId: 'p_push',
        volume: 900,
        at: '2026-10-17T10:00:00.000Z',
      );
      final WorkoutSession parentOnlyHigh = _session(
        id: 'parent2',
        programId: 'p_push',
        volume: 9000,
        at: '2026-10-18T10:00:00.000Z',
        type: 'stitched',
        children: <WorkoutSession>[earlierChild, lowLatest],
      );
      expect(
        _classify(
          logged: shortUnplanned,
          history: <WorkoutSession>[parentOnlyHigh],
        ),
        isFalse,
      );
    });
  });
}
