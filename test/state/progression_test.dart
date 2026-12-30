import 'package:flutter_test/flutter_test.dart';

import 'package:atomfit/models/app_models.dart';
import 'package:atomfit/state/progression.dart';

const String _stamp = '2026-10-18T10:00:00.000Z';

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
  required String at,
  String name = 'Workout',
  String programId = '',
  String type = 'full',
  List<LoggedSet> sets = const <LoggedSet>[],
  List<WorkoutSession> children = const <WorkoutSession>[],
}) {
  return WorkoutSession(
    id: id,
    userId: 'u_alex_01',
    name: name,
    programId: programId,
    type: type,
    dateLabel: '',
    dayOfMonth: 1,
    startedAtUtc: at,
    durationMin: 20,
    reps: 0,
    volume: 0,
    setsCount: sets.length,
    methods: const <String>['manual'],
    setsDetail: sets,
    createdAtUtc: at,
    updatedAtUtc: at,
    children: children,
  );
}

void main() {
  group('exercise progression', () {
    test('sums weight × reps per session for that exercise only', () {
      final List<WorkoutSession> history = <WorkoutSession>[
        _session(
          id: 's2',
          at: '2026-10-20T10:00:00.000Z',
          sets: <LoggedSet>[
            _set('Squat', 50, 5, no: 1),
            _set('Squat', 50, 5, no: 2),
            _set('Bench press', 40, 5, no: 3),
          ],
        ),
        _session(
          id: 's1',
          at: '2026-10-18T10:00:00.000Z',
          sets: <LoggedSet>[
            _set('squat ', 40, 5, no: 1),
          ],
        ),
      ];

      final List<ProgressionPoint> points =
          exerciseProgression(history, 'Squat');

      expect(points, hasLength(2));
      expect(points.first.sessionId, 's1');
      expect(points.first.volumeKg, 200);
      expect(points.last.sessionId, 's2');
      expect(points.last.volumeKg, 500);
    });

    test('a bodyweight (0 kg) exercise still produces a point worth 0', () {
      final List<WorkoutSession> history = <WorkoutSession>[
        _session(
          id: 's1',
          at: '2026-10-18T10:00:00.000Z',
          sets: <LoggedSet>[_set('Pull-up', 0, 8)],
        ),
      ];

      final List<ProgressionPoint> points =
          exerciseProgression(history, 'pull-up');

      expect(points, hasLength(1));
      expect(points.single.volumeKg, 0);
    });

    test('ignores sessions that never logged the exercise', () {
      final List<WorkoutSession> history = <WorkoutSession>[
        _session(
          id: 's1',
          at: '2026-10-18T10:00:00.000Z',
          sets: <LoggedSet>[_set('Bench press', 40, 5)],
        ),
        _session(
          id: 's2',
          at: '2026-10-19T10:00:00.000Z',
          sets: <LoggedSet>[_set('Squat', 30, 5)],
        ),
      ];

      expect(exerciseProgression(history, 'Squat'), hasLength(1));
      expect(exerciseProgression(history, 'Deadlift'), isEmpty);
    });
  });

  group('program progression', () {
    test('only counts sessions linked to the program', () {
      final List<WorkoutSession> history = <WorkoutSession>[
        _session(
          id: 's1',
          at: '2026-10-18T10:00:00.000Z',
          programId: 'p_push',
          sets: <LoggedSet>[_set('Chest press', 20, 8)],
        ),
        _session(
          id: 's2',
          at: '2026-10-20T10:00:00.000Z',
          programId: 'p_push',
          sets: <LoggedSet>[
            _set('Chest press', 22.5, 8),
            _set('Tricep raise', 10, 12),
          ],
        ),
        _session(
          id: 's3',
          at: '2026-10-21T10:00:00.000Z',
          sets: <LoggedSet>[_set('Squat', 50, 5)],
        ),
      ];

      final List<ProgressionPoint> points =
          programProgression(history, 'p_push');

      expect(points.map((ProgressionPoint p) => p.sessionId), <String>[
        's1',
        's2',
      ]);
      expect(points.first.volumeKg, 160);
      expect(points.last.volumeKg, 300);
      expect(programProgression(history, ''), isEmpty);
    });

    test('orders points by start time regardless of history order', () {
      final List<WorkoutSession> history = <WorkoutSession>[
        _session(
          id: 'late',
          at: '2026-10-22T10:00:00.000Z',
          programId: 'p_push',
          sets: <LoggedSet>[_set('Chest press', 30, 8)],
        ),
        _session(
          id: 'early',
          at: '2026-10-18T10:00:00.000Z',
          programId: 'p_push',
          sets: <LoggedSet>[_set('Chest press', 20, 8)],
        ),
      ];

      expect(
        programProgression(history, 'p_push')
            .map((ProgressionPoint p) => p.sessionId),
        <String>['early', 'late'],
      );
    });
  });

  group('stitched sessions', () {
    test('skip the parent and count each child once', () {
      final WorkoutSession morning = _session(
        id: 'child_a',
        at: '2026-10-18T08:00:00.000Z',
        programId: 'p_upper',
        type: 'micro',
        sets: <LoggedSet>[_set('Chest press', 20, 10)],
      );
      final WorkoutSession evening = _session(
        id: 'child_b',
        at: '2026-10-18T18:00:00.000Z',
        programId: 'p_upper',
        type: 'micro',
        sets: <LoggedSet>[_set('Chest press', 25, 10)],
      );
      final WorkoutSession parent = _session(
        id: 'parent',
        at: '2026-10-18T08:00:00.000Z',
        type: 'stitched',
        // Even if a parent happened to carry sets, it must not add a point.
        sets: <LoggedSet>[_set('Chest press', 20, 10)],
        children: <WorkoutSession>[morning, evening],
      );
      final List<WorkoutSession> history = <WorkoutSession>[parent];

      final List<WorkoutSession> counted = countedSessions(history);
      expect(
        counted.map((WorkoutSession s) => s.id),
        <String>['child_a', 'child_b'],
      );

      final List<ProgressionPoint> exercisePoints =
          exerciseProgression(history, 'Chest press');
      expect(
        exercisePoints.map((ProgressionPoint p) => p.volumeKg),
        <double>[200, 250],
      );

      final List<ProgressionPoint> programPoints =
          programProgression(history, 'p_upper');
      expect(
        programPoints.map((ProgressionPoint p) => p.volumeKg),
        <double>[200, 250],
      );
    });

    test('stitching does not change exercise progression totals', () {
      final WorkoutSession a = _session(
        id: 'a',
        at: '2026-10-18T08:00:00.000Z',
        sets: <LoggedSet>[_set('Squat', 40, 5)],
      );
      final WorkoutSession b = _session(
        id: 'b',
        at: '2026-10-18T18:00:00.000Z',
        sets: <LoggedSet>[_set('Squat', 45, 5)],
      );
      final WorkoutSession stitched = _session(
        id: 'p',
        at: a.startedAtUtc,
        type: 'stitched',
        children: <WorkoutSession>[a, b],
      );

      final List<double> before = exerciseProgression(
        <WorkoutSession>[a, b],
        'Squat',
      ).map((ProgressionPoint p) => p.volumeKg).toList();
      final List<double> after = exerciseProgression(
        <WorkoutSession>[stitched],
        'Squat',
      ).map((ProgressionPoint p) => p.volumeKg).toList();

      expect(before, <double>[200, 225]);
      expect(after, before);
    });
  });

  group('helpers', () {
    test('loggedExerciseNames dedupes case-insensitively and sorts A–Z', () {
      final List<WorkoutSession> history = <WorkoutSession>[
        _session(
          id: 's1',
          at: '2026-10-18T10:00:00.000Z',
          sets: <LoggedSet>[
            _set('Squat', 40, 5, no: 1),
            _set('bench press', 30, 5, no: 2),
          ],
        ),
        _session(
          id: 's2',
          at: '2026-10-19T10:00:00.000Z',
          sets: <LoggedSet>[
            _set('Bench Press', 35, 5, no: 1),
            _set('Lat pulldown', 25, 10, no: 2),
          ],
        ),
      ];

      expect(loggedExerciseNames(history), <String>[
        'bench press',
        'Lat pulldown',
        'Squat',
      ]);
    });

    test('recentPoints keeps the newest points unless the limit is 0', () {
      final List<ProgressionPoint> points = <ProgressionPoint>[
        for (int i = 1; i <= 15; i++)
          ProgressionPoint(
            sessionId: 's$i',
            atUtc: '2026-10-${i.toString().padLeft(2, '0')}T10:00:00.000Z',
            volumeKg: i * 10,
          ),
      ];

      final List<ProgressionPoint> lastTwelve = recentPoints(points, 12);
      expect(lastTwelve, hasLength(12));
      expect(lastTwelve.first.sessionId, 's4');
      expect(lastTwelve.last.sessionId, 's15');
      expect(recentPoints(points, 0), hasLength(15));
      expect(recentPoints(points, 20), hasLength(15));
    });
  });
}
