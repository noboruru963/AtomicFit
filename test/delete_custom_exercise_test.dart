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

void main() {
  test('deleting a custom exercise removes it everywhere', () async {
    final _MemoryStore store = _MemoryStore();
    final AppState state = await _freshState(store);

    final Exercise created = state.addExerciseToWorkoutAndProgram(
      name: 'Zercher squat',
      sets: 3,
      reps: 8,
      weightKg: 25,
      category: 'upper_legs',
    );
    expect(created.isCustom, isTrue);
    expect(state.findExercise('Zercher squat'), isNotNull);
    expect(
      state.programs.any(
        (Program p) =>
            p.exercises.any((ProgramExercise e) => e.name == 'Zercher squat'),
      ),
      isTrue,
    );
    expect(
      state.activeWorkout.exercises
          .any((ProgramExercise e) => e.name == 'Zercher squat'),
      isTrue,
    );
    expect(state.activeWorkout.currentExercise, 'Zercher squat');

    final bool deleted = state.deleteCustomExercise(created.id);

    expect(deleted, isTrue);
    expect(state.findExercise('Zercher squat'), isNull);
    expect(
      state.catalogue.any((Exercise e) => e.id == created.id),
      isFalse,
    );
    for (final Program program in state.programs) {
      expect(
        program.exercises
            .where((ProgramExercise e) => e.name == 'Zercher squat'),
        isEmpty,
      );
    }
    expect(
      state.activeWorkout.exercises
          .where((ProgramExercise e) => e.name == 'Zercher squat'),
      isEmpty,
    );
    // The active workout moves on to the next exercise in the program.
    expect(state.activeWorkout.currentExercise, isNot('Zercher squat'));
    expect(
      state.activeWorkout.exercises.any(
          (ProgramExercise e) => e.name == state.activeWorkout.currentExercise),
      isTrue,
    );
    expect(
      state.toastText,
      AfStrings.fill(
        AfStrings.discoverDeletedToast,
        <String, Object?>{'name': 'Zercher squat'},
      ),
    );

    await state.pendingWrite;
    final AppState reloaded = await _freshState(store);
    expect(reloaded.findExercise('Zercher squat'), isNull);
    for (final Program program in reloaded.programs) {
      expect(
        program.exercises
            .where((ProgramExercise e) => e.name == 'Zercher squat'),
        isEmpty,
      );
    }
  });

  test('deleting a custom exercise keeps logged history', () async {
    final AppState state = await _freshState(_MemoryStore());
    final Exercise created = state.addExerciseToWorkoutAndProgram(
      name: 'Zercher squat',
      sets: 3,
      reps: 8,
      weightKg: 25,
      category: 'upper_legs',
    );

    expect(state.logCurrentSet(), isNull);
    final WorkoutSession? finished = state.finishActiveWorkout();
    expect(finished, isNotNull);
    final int historyCount = state.history.length;

    expect(state.deleteCustomExercise(created.id), isTrue);

    expect(state.history, hasLength(historyCount));
    final WorkoutSession stored = state.history.firstWhere(
      (WorkoutSession s) => s.id == finished!.id,
    );
    expect(
      stored.setsDetail.any(
        (LoggedSet set) => set.exerciseName == 'Zercher squat',
      ),
      isTrue,
    );
  });

  test('seeded catalogue exercises cannot be deleted', () async {
    final AppState state = await _freshState(_MemoryStore());
    final Exercise seeded = state.catalogue.firstWhere(
      (Exercise e) => !e.isCustom,
    );

    final bool deleted = state.deleteCustomExercise(seeded.id);

    expect(deleted, isFalse);
    expect(state.findExercise(seeded.name), isNotNull);
    expect(state.toastText, AfStrings.discoverDeleteNotCustom);
  });

  test('deleting an unknown id does nothing', () async {
    final AppState state = await _freshState(_MemoryStore());
    final int catalogueCount = state.catalogue.length;
    final List<String> programIds =
        state.programs.map((Program p) => p.id).toList();

    expect(state.deleteCustomExercise('does-not-exist'), isFalse);
    expect(state.catalogue, hasLength(catalogueCount));
    expect(state.programs.map((Program p) => p.id), programIds);
  });
}
