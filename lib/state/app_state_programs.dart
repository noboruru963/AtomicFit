part of 'app_state.dart';

/// Program browsing and editing actions for [AppState].
extension AppStatePrograms on AppState {
  // -------------------------------------------------------------- programs

  Program? getActiveProgram() {
    for (final Program program in programs) {
      if (program.active) return program;
    }
    return programs.isEmpty ? null : programs.first;
  }

  void setActiveProgram(String programId) {
    Program? found;
    programs = programs.map((Program p) {
      final bool isTarget = p.id == programId;
      if (isTarget) found = p;
      return p.copyWith(active: isTarget);
    }).toList();
    if (found != null) {
      activeWorkout = _workoutFor(
        found!,
        found!.type == 'Micro' ? 'micro' : 'full',
        clearSets: true,
      );
    }
    unawaited(persist());
    notifyStateChanged();
    showToast(
      'Selected "${found?.name ?? 'Program'}" as current program!',
    );
  }

  /// Loads [programId] into the draft and makes it the Current program.
  ///
  /// [mode] is `full` or `micro`; an empty string infers it from the program
  /// type. Already logged sets are kept when the same program is re-opened and
  /// cleared when the user switches program, so "start again" needs an
  /// explicit discard.
  void startProgramWorkout(String programId, String mode) {
    Program? found;
    for (final Program program in programs) {
      if (program.id == programId) {
        found = program;
        break;
      }
    }
    found ??= getActiveProgram();
    if (found == null) return;

    final Program target = found;
    final bool switching = activeWorkout.programId != target.id;
    // A rest from the previous workout must not keep ticking (or sit in the
    // notification shade) behind the new one.
    _endRest();
    programs = programs
        .map((Program p) => p.copyWith(active: p.id == target.id))
        .toList();
    activeWorkout = _workoutFor(
      target,
      mode.isEmpty ? (target.type == 'Micro' ? 'micro' : 'full') : mode,
      clearSets: switching,
    );
    unawaited(persist());
    notifyStateChanged();
    showToast(
      'Loaded ${target.name} (${activeWorkout.exercises.length} exercises)',
    );
  }

  /// Starts an empty workout: no planned exercises, so the user adds them one
  /// by one. It is stored as a micro session, because it has no program behind
  /// it and is finished as a partial workout.
  void startEmptyWorkout() {
    _endRest();
    activeWorkout = const ActiveWorkout(
      programId: 'p_empty',
      sessionName: 'Empty Workout',
      sessionType: 'micro',
      exercises: <ProgramExercise>[],
      currentExercise: '',
      weightInput: '0',
      repsInput: 10,
      inputMethod: 'manual',
      restTotalSeconds: 120,
      restSeconds: 120,
      sets: <LoggedSet>[],
    );
    unawaited(persist());
    notifyStateChanged();
    showToast('Started Empty Workout. Add an exercise to begin!');
  }

  ActiveWorkout _workoutFor(
    Program program,
    String mode, {
    required bool clearSets,
  }) {
    final List<ProgramExercise> exercises = program.exercises;
    final ProgramExercise? first = exercises.isEmpty ? null : exercises.first;
    return ActiveWorkout(
      programId: program.id,
      sessionName: program.name,
      sessionType: mode,
      exercises: exercises,
      currentExercise: first?.name ?? '',
      weightInput: (first?.weightKg ?? 0).toString(),
      repsInput: first?.reps ?? 10,
      inputMethod: activeWorkout.inputMethod,
      restTotalSeconds: activeWorkout.restTotalSeconds,
      restSeconds: activeWorkout.restTotalSeconds,
      sets: clearSets ? <LoggedSet>[] : activeWorkout.sets,
    );
  }

  void deleteProgram(String programId) {
    final Program? target =
        programs.where((Program p) => p.id == programId).firstOrNull;
    programs = programs.where((Program p) => p.id != programId).toList();
    if (programs.isEmpty) {
      startEmptyWorkout();
    } else if (!programs.any((Program p) => p.active)) {
      programs = <Program>[
        programs.first.copyWith(active: true),
        ...programs.skip(1)
      ];
      final Program next = programs.first;
      activeWorkout = _workoutFor(next, 'full', clearSets: true);
    }
    unawaited(persist());
    notifyStateChanged();
    if (target != null) {
      showToast('Deleted "${target.name}"', kind: ToastKind.info);
    }
  }

  /// Creates a program from the editor and makes it the Current program.
  ///
  /// The new program is prepended to [programs] and every other program is
  /// marked inactive (there is exactly one Current program). The draft is
  /// rebuilt from it, so the Workout tab shows the new exercises immediately.
  Program createProgram({
    required String name,
    required List<ProgramExercise> exercises,
    String type = 'Custom',
  }) {
    final String now = _now.toUtc().toIso8601String();
    final Program program = Program(
      id: 'p_custom_${DateTime.now().millisecondsSinceEpoch}',
      userId: _currentUserId,
      name: name,
      splitGroup: type,
      type: type,
      duration: _programDuration(exercises),
      frequency: '3 days/wk',
      difficulty: 'Custom',
      active: true,
      // Each exercise carries its own sets, reps and weight from the editor;
      // nothing is overwritten with one global value.
      exercises: exercises,
      createdAtUtc: now,
      updatedAtUtc: now,
    );
    programs = <Program>[
      program,
      ...programs.map((Program p) => p.copyWith(active: false))
    ];
    activeWorkout = _workoutFor(program, 'full', clearSets: true);
    unawaited(persist());
    notifyStateChanged();
    return program;
  }

  /// Saves an edit of an existing program in place.
  ///
  /// The id and creation time survive, so history and schedules that point at
  /// the program keep working. When the edited program is the active one the
  /// workout draft is refreshed, which is what makes new weights and reps show
  /// up in the workout screen straight away.
  Program updateProgram({
    required String id,
    required String name,
    required List<ProgramExercise> exercises,
  }) {
    final int index = programs.indexWhere((Program p) => p.id == id);
    if (index < 0) {
      return createProgram(name: name, exercises: exercises);
    }
    final Program before = programs[index];
    final Program updated = before.copyWith(
      name: name,
      exercises: exercises,
      duration: _programDuration(exercises),
    );
    programs = <Program>[
      for (int i = 0; i < programs.length; i++)
        if (i == index) updated else programs[i],
    ];

    if (before.active) {
      final ActiveWorkout draft = activeWorkout;
      final bool keepsExercise = exercises.any(
        (ProgramExercise e) => e.name == draft.currentExercise,
      );
      activeWorkout = draft.copyWith(
        sessionName: name,
        exercises: exercises,
        currentExercise: keepsExercise
            ? draft.currentExercise
            : (exercises.isEmpty ? '' : exercises.first.name),
        weightInput: keepsExercise || exercises.isEmpty
            ? draft.weightInput
            : _weightText(exercises.first),
        repsInput: keepsExercise || exercises.isEmpty
            ? draft.repsInput
            : exercises.first.reps,
      );
    }

    unawaited(persist());
    notifyStateChanged();
    showToast(
      AfStrings.fill(AfStrings.programsUpdatedToast, <String, Object?>{
        'name': name,
      }),
    );
    return updated;
  }

  /// Moves one exercise inside a program and saves the new order.
  ///
  /// [oldIndex] and [newIndex] come straight from `ReorderableListView`'s
  /// `onReorderItem`, which already reports the destination index after the
  /// dragged row is removed.
  ///
  /// Reordering the active program also reorders the workout draft, so the
  /// workout screen and its exercise picker follow the new order right away.
  Program? reorderProgramExercises({
    required String programId,
    required int oldIndex,
    required int newIndex,
  }) {
    final int index = programs.indexWhere((Program p) => p.id == programId);
    if (index < 0) return null;
    final Program before = programs[index];
    final List<ProgramExercise> exercises = <ProgramExercise>[
      ...before.exercises,
    ];
    if (oldIndex < 0 || oldIndex >= exercises.length) return null;
    if (newIndex == oldIndex || newIndex < 0 || newIndex >= exercises.length) {
      return null;
    }

    exercises.insert(newIndex, exercises.removeAt(oldIndex));
    final Program updated = before.copyWith(exercises: exercises);
    programs = <Program>[
      for (int i = 0; i < programs.length; i++)
        if (i == index) updated else programs[i],
    ];
    if (before.active) {
      // The draft keeps its logged sets and the selected exercise; only the
      // planned order changes.
      activeWorkout = activeWorkout.copyWith(exercises: exercises);
    }
    unawaited(persist());
    notifyStateChanged();
    showToast(AfStrings.programsReorderToast);
    return updated;
  }

  /// A rough duration from the number of planned sets (3 minutes each).
  String _programDuration(List<ProgramExercise> exercises) {
    final int sets = exercises.fold<int>(
      0,
      (int total, ProgramExercise exercise) => total + exercise.sets,
    );
    return '${(sets * 3).clamp(10, 90)} min';
  }

  String _weightText(ProgramExercise exercise) {
    final String text = exercise.weightKg.toStringAsFixed(1);
    return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
  }
}
