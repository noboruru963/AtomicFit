import 'package:flutter_test/flutter_test.dart';

import 'package:atomfit/data/store.dart';
import 'package:atomfit/models/app_models.dart';
import 'package:atomfit/state/app_state.dart';
import 'package:atomfit/strings.dart';

class _MemoryStore implements AtomFitStore {
  Map<String, dynamic>? data;

  @override
  Future<Map<String, dynamic>?> read() async => data;

  @override
  Future<void> write(Map<String, dynamic> document) async {
    data = document;
  }
}

Future<AppState> _freshState(_MemoryStore store) async {
  final AppState state = AppState(store: store);
  await state.load();
  return state;
}

WorkoutSession _priorSession({
  required String id,
  required String programId,
  required double volume,
  String at = '2026-10-17T10:00:00.000Z',
  String type = 'full',
}) {
  return WorkoutSession(
    id: id,
    userId: 'u_alex_01',
    name: 'Prior session',
    programId: programId,
    type: type,
    dateLabel: 'Oct 17, 10:00',
    dayOfMonth: 17,
    startedAtUtc: at,
    durationMin: 20,
    reps: 0,
    volume: volume,
    setsCount: 0,
    methods: const <String>['manual'],
    setsDetail: const <LoggedSet>[],
    createdAtUtc: at,
    updatedAtUtc: at,
  );
}

void main() {
  group('automatic micro session classifier setting', () {
    test('is off by default, including for old saved settings', () async {
      expect(AppSettings.defaults('u_1').autoMicroClassifier, isFalse);
      final AppSettings old = AppSettings.fromJson(<String, dynamic>{
        'id': 'settings_u_1',
        'userId': 'u_1',
        'sensorAutoDetect': true,
        'voiceLogging': true,
        'hapticFeedback': true,
        'lockscreenWidget': true,
        'bellSound': true,
        'restNotifications': true,
      });
      expect(old.autoMicroClassifier, isFalse);
    });

    test('toggles and survives a restart', () async {
      final _MemoryStore store = _MemoryStore();
      final AppState state = await _freshState(store);
      expect(state.settings.autoMicroClassifier, isFalse);

      state.toggleDeviceSetting('autoMicroClassifier');
      expect(state.settings.autoMicroClassifier, isTrue);
      await state.pendingWrite;

      final AppState reloaded = await _freshState(store);
      expect(reloaded.settings.autoMicroClassifier, isTrue);

      reloaded.toggleDeviceSetting('autoMicroClassifier');
      expect(reloaded.settings.autoMicroClassifier, isFalse);
      await reloaded.pendingWrite;

      final AppState reopened = await _freshState(store);
      expect(reopened.settings.autoMicroClassifier, isFalse);
      state.dispose();
      reloaded.dispose();
      reopened.dispose();
    });
  });

  group('finishActiveWorkout and the classifier', () {
    test('shows the existing toast and saves nothing with no sets', () async {
      final AppState state = await _freshState(_MemoryStore());
      final int before = state.history.length;

      expect(state.finishActiveWorkout(), isNull);
      expect(state.history, hasLength(before));
      expect(state.toastText, AfStrings.workoutFinishEmptyToast);
      expect(state.toastKind, ToastKind.info);
      state.dispose();
    });

    test('saves a full session and progresses when the option is off',
        () async {
      final AppState state = await _freshState(_MemoryStore());
      state.settings = state.settings.copyWith(autoMicroClassifier: false);
      state.history = <WorkoutSession>[
        _priorSession(id: 'prior', programId: 'p_push', volume: 1500),
      ];
      state.startProgramWorkout('p_push', 'full');

      // Complete all three sets of the first exercise at the planned load:
      // 22.5 kg × 8 × 3 = 540 kg, still more than 500 kg below 1500. Because
      // the option is off, it remains a full session and earns progression.
      for (int i = 0; i < 3; i++) {
        state.updateWeightInput('22.5');
        state.updateRepsInput(8);
        state.logCurrentSet();
      }
      final WorkoutSession session = state.finishActiveWorkout()!;

      expect(session.type, 'full');
      expect(state.toastText, isNot(AfStrings.workoutAutoMicroToast));
      final ProgramExercise after = state.programs
          .firstWhere((Program p) => p.id == 'p_push')
          .exercises
          .firstWhere((ProgramExercise e) => e.name == 'Chest press');
      expect(after.reps, 9);
      state.dispose();
    });

    test('saves a micro session and skips progression when the option is on',
        () async {
      final _MemoryStore store = _MemoryStore();
      final AppState state = await _freshState(store);
      state.settings = state.settings.copyWith(autoMicroClassifier: true);
      state.history = <WorkoutSession>[
        _priorSession(id: 'prior', programId: 'p_push', volume: 1500),
      ];
      state.startProgramWorkout('p_push', 'full');
      for (int i = 0; i < 3; i++) {
        state.updateWeightInput('22.5');
        state.updateRepsInput(8);
        state.logCurrentSet();
      }

      final WorkoutSession session = state.finishActiveWorkout()!;

      expect(session.type, 'micro');
      expect(state.history.first.id, session.id);
      expect(state.history.first.type, 'micro');
      expect(state.lastCompletedWorkout?.type, 'micro');
      expect(state.toastText, AfStrings.workoutAutoMicroToast);
      expect(state.toastKind, ToastKind.info);
      // The draft keeps its full type for the next workout.
      expect(state.activeWorkout.sessionType, 'full');
      // A micro session does not move the program forward.
      final ProgramExercise after = state.programs
          .firstWhere((Program p) => p.id == 'p_push')
          .exercises
          .firstWhere((ProgramExercise e) => e.name == 'Chest press');
      expect(after.reps, 8);
      expect(after.weightKg, 22.5);

      await state.pendingWrite;
      final AppState reloaded = await _freshState(store);
      expect(reloaded.history.first.id, session.id);
      expect(reloaded.history.first.type, 'micro');
      state.dispose();
      reloaded.dispose();
    });

    test('a micro-classified session counts in History as a micro session',
        () async {
      final AppState state = await _freshState(_MemoryStore());
      state.settings = state.settings.copyWith(autoMicroClassifier: true);
      state.history = <WorkoutSession>[
        _priorSession(id: 'prior', programId: 'p_push', volume: 1500),
      ];
      state.startProgramWorkout('p_push', 'full');
      state.updateWeightInput('22.5');
      state.updateRepsInput(8);
      state.logCurrentSet();

      final WorkoutSession session = state.finishActiveWorkout()!;
      expect(session.type, 'micro');
      // Existing History filter treats it as micro.
      final List<WorkoutSession> micros =
          state.history.where((WorkoutSession s) => s.type == 'micro').toList();
      expect(micros.map((WorkoutSession s) => s.id), contains(session.id));
      state.dispose();
    });
  });
}
