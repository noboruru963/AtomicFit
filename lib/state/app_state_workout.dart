part of 'app_state.dart';

/// Active-workout, set-logging, and session-finishing actions for [AppState].
extension AppStateWorkout on AppState {
  // -------------------------------------------------------------- workout

  ProgramExercise? get currentTarget {
    final String name = activeWorkout.currentExercise.toLowerCase();
    for (final ProgramExercise exercise in activeWorkout.exercises) {
      if (exercise.name.toLowerCase() == name) return exercise;
    }
    return null;
  }

  int loggedCountFor(String exerciseName) {
    final String key = exerciseName.toLowerCase();
    return activeWorkout.sets
        .where((LoggedSet s) => s.exerciseName.toLowerCase() == key)
        .length;
  }

  double get activeVolume {
    double total = 0;
    for (final LoggedSet set in activeWorkout.sets) {
      total += set.weightKg * set.reps;
    }
    return double.parse(total.toStringAsFixed(1));
  }

  void changeActiveExercise(String name) {
    final ProgramExercise? target = activeWorkout.exercises
        .where(
            (ProgramExercise e) => e.name.toLowerCase() == name.toLowerCase())
        .firstOrNull;
    activeWorkout = activeWorkout.copyWith(
      currentExercise: name,
      weightInput: (target?.weightKg ?? 0).toString(),
      repsInput: target?.reps ?? 0,
    );
    unawaited(persist());
    notifyStateChanged();
  }

  void stepActiveExercise(int delta) {
    final List<ProgramExercise> exercises = activeWorkout.exercises;
    if (exercises.isEmpty) return;
    int index = exercises.indexWhere(
      (ProgramExercise e) =>
          e.name.toLowerCase() == activeWorkout.currentExercise.toLowerCase(),
    );
    if (index < 0) index = 0;
    final int next = (index + delta).clamp(0, exercises.length - 1);
    changeActiveExercise(exercises[next].name);
  }

  /// Renames the exercise currently selected in the draft workout.
  ///
  /// The name changes for this workout only: the program and the exercise
  /// catalogue keep their own names, because an improvised swap (the machine
  /// was taken) is not a program edit. Sets already logged under the old name
  /// in this session move with it, so History and the copy-as-text output
  /// still show one exercise.
  ///
  /// Returns an error message for the dialog, or `null` when the name was
  /// accepted (including the no-op case of an unchanged name).
  String? renameActiveExercise(String raw) {
    final String previous = activeWorkout.currentExercise;
    if (previous.isEmpty) return AfStrings.workoutRenameNoExercise;
    final String name = raw.trim();
    if (name.isEmpty) return AfStrings.workoutRenameEmpty;
    if (name.length > AppState.maxExerciseNameLength) {
      return AfStrings.fill(
        AfStrings.workoutRenameTooLong,
        <String, Object?>{'max': AppState.maxExerciseNameLength},
      );
    }
    if (name.toLowerCase() == previous.toLowerCase()) return null;

    final String key = name.toLowerCase();
    final bool duplicate = activeWorkout.exercises.any(
      (ProgramExercise e) =>
          e.name.toLowerCase() == key &&
          e.name.toLowerCase() != previous.toLowerCase(),
    );
    if (duplicate) return AfStrings.workoutRenameDuplicate;

    final String oldKey = previous.toLowerCase();
    activeWorkout = activeWorkout.copyWith(
      exercises: activeWorkout.exercises
          .map((ProgramExercise e) =>
              e.name.toLowerCase() == oldKey ? e.copyWith(name: name) : e)
          .toList(growable: false),
      currentExercise: name,
      sets: activeWorkout.sets
          .map((LoggedSet s) => s.exerciseName.toLowerCase() == oldKey
              ? s.withExerciseName(name)
              : s)
          .toList(growable: false),
    );
    // The ongoing rest notification names the exercise; keep it in step.
    _syncRestNotification();
    unawaited(persist());
    notifyStateChanged();
    return null;
  }

  void updateWeightInput(String value) {
    activeWorkout = activeWorkout.copyWith(weightInput: value);
    notifyStateChanged();
  }

  void updateRepsInput(int value) {
    activeWorkout = activeWorkout.copyWith(repsInput: value < 0 ? 0 : value);
    notifyStateChanged();
  }

  void incrementRepCounter(int delta) {
    final int next = (activeWorkout.repsInput + delta) < 0
        ? 0
        : activeWorkout.repsInput + delta;
    activeWorkout = activeWorkout.copyWith(repsInput: next);
    notifyStateChanged();
  }

  /// Validates the current weight. Returns an error message, or `null` when
  /// the value is acceptable.
  String? validateWeight(String raw) {
    final String value = raw.trim();
    if (value.isEmpty) {
      return 'Please enter a valid weight in kg (0 or greater).';
    }
    if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(value)) {
      return 'Weight (kg) must be a valid non-negative number.';
    }
    final double parsed = double.parse(value);
    if (parsed < 0 || parsed > 1000) {
      return 'Weight (kg) must be between 0 and 1000.';
    }
    return null;
  }

  /// The single write path for sets (manual, sensor, voice and lockscreen all
  /// funnel through here). Returns an error message when the set was rejected.
  ///
  /// [inputMethod] records how the set was produced; it defaults to `manual`
  /// because the screen buttons are the normal path now that the channel
  /// selector is gone.
  ///
  /// The set lands in the draft (`activeWorkout.sets`) — it only becomes part
  /// of a history record in [finishActiveWorkout]. That is why discarding a
  /// workout loses its sets, and why a micro session is just a finish with
  /// fewer sets. A successful save also resets the rest timer.
  String? logCurrentSet({String inputMethod = 'manual'}) {
    if (activeWorkout.currentExercise.isEmpty) {
      return 'Please add or select an exercise first.';
    }
    final String? error = validateWeight(activeWorkout.weightInput);
    if (error != null) return error;

    final double weight = double.parse(activeWorkout.weightInput.trim());
    final int reps = activeWorkout.repsInput;
    final int exerciseSetNo = loggedCountFor(activeWorkout.currentExercise) + 1;
    final String now = DateTime.now().toUtc().toIso8601String();
    final LoggedSet set = LoggedSet(
      id: 'ws_${DateTime.now().millisecondsSinceEpoch}_'
          '${DateTime.now().microsecondsSinceEpoch % 1000}',
      userId: _currentUserId,
      exerciseName: activeWorkout.currentExercise,
      setNo: activeWorkout.sets.length + 1,
      exerciseSetNo: exerciseSetNo,
      weightKg: weight,
      reps: reps,
      restS: activeWorkout.restTotalSeconds,
      inputMethod: inputMethod,
      loggedAtUtc: now,
      createdAtUtc: now,
      updatedAtUtc: now,
    );

    activeWorkout = activeWorkout.copyWith(
      sets: <LoggedSet>[...activeWorkout.sets, set],
      restSeconds: activeWorkout.restTotalSeconds,
    );
    restRunning = false;
    restCompleted = false;
    restEndTime = null;
    _ticker?.cancel();
    // The previous rest's notification must not outlive the set that ends it.
    _syncRestNotification();
    unawaited(persist());
    notifyStateChanged();
    showToast(
      'Logged Set #${set.setNo} for ${set.exerciseName} '
      '(${_trimWeight(set.weightKg)} kg × ${set.reps} reps)',
    );
    return null;
  }

  void removeLoggedSet(String setId) {
    removeLoggedSets(<String>[setId]);
  }

  /// Removes several logged sets at once, for deleting a whole exercise group.
  void removeLoggedSets(Iterable<String> setIds) {
    final Set<String> removing = setIds.toSet();
    if (removing.isEmpty) return;
    final List<LoggedSet> remaining = activeWorkout.sets
        .where((LoggedSet s) => !removing.contains(s.id))
        .toList();
    activeWorkout = activeWorkout.copyWith(sets: remaining);
    unawaited(persist());
    notifyStateChanged();
  }

  /// Applies one voice-log line through the fixed instruction table
  /// ([parseVoiceCommand]). Returns what happened so the screen can react:
  /// a saved set opens the rest timer, an unknown or rejected line does not.
  VoiceCommandResult applyVoiceCommand(String text) {
    final VoiceCommand? command = parseVoiceCommand(text);
    if (command == null) {
      return const VoiceCommandResult(VoiceOutcome.unknown);
    }
    _rememberVoiceCommand(text);
    switch (command.action) {
      case VoiceAction.addReps:
        return _shiftReps(command.reps);
      case VoiceAction.subtractReps:
        return _shiftReps(-command.reps);
      case VoiceAction.setReps:
        final int next = command.reps.clamp(0, kVoiceMaxReps);
        updateRepsInput(next);
        showToast(
          AfStrings.fill(
            AfStrings.voiceRepsSetToast,
            <String, Object?>{'reps': next},
          ),
        );
        return const VoiceCommandResult(VoiceOutcome.adjusted);
      case VoiceAction.finishSet:
        // Goes through the single Save-Set path, so the same validation and
        // the same idempotent write apply as manual logging.
        final String? error = logCurrentSet(inputMethod: 'voice');
        if (error != null) {
          return VoiceCommandResult(VoiceOutcome.rejected, error: error);
        }
        return const VoiceCommandResult(VoiceOutcome.saved);
    }
  }

  /// Keeps the newest three recognised commands on the draft, newest first.
  ///
  /// Only lines the instruction table understood are stored, so a misheard
  /// "hello there" never becomes a suggestion.
  void _rememberVoiceCommand(String text) {
    final String command = text.trim();
    if (command.isEmpty) return;
    final List<String> history = <String>[
      command,
      ...activeWorkout.voiceHistory.where(
        (String previous) => previous.toLowerCase() != command.toLowerCase(),
      ),
    ].take(3).toList(growable: false);
    activeWorkout = activeWorkout.copyWith(voiceHistory: history);
  }

  /// Applies a relative rep change, clamped to 0..[kVoiceMaxReps].
  VoiceCommandResult _shiftReps(int delta) {
    final int before = activeWorkout.repsInput;
    final int next = (before + delta).clamp(0, kVoiceMaxReps);
    final int applied = next - before;
    if (applied == 0) {
      if (delta != 0) {
        showToast(
          delta > 0 ? AfStrings.voiceRepsAtMax : AfStrings.voiceRepsAtZero,
          kind: ToastKind.info,
        );
      }
      return const VoiceCommandResult(VoiceOutcome.adjusted);
    }
    updateRepsInput(next);
    showToast(
      AfStrings.fill(
        applied > 0 ? AfStrings.voiceAddedToast : AfStrings.voiceRemovedToast,
        <String, Object?>{'count': applied.abs(), 'reps': next},
      ),
    );
    return const VoiceCommandResult(VoiceOutcome.adjusted);
  }

  /// Simulated auto-count: bumps the rep counter while the simulation runs.
  void toggleSensorSimulation() {
    sensorSimActive = !sensorSimActive;
    _sensorTicker?.cancel();
    if (sensorSimActive) {
      _sensorTicker = Timer.periodic(const Duration(milliseconds: 1100), (_) {
        incrementRepCounter(1);
      });
    }
    notifyStateChanged();
  }

  /// Finishes the workout and stores the session in history.
  ///
  /// Side effects, in order: the session is prepended to [history], the
  /// summary the complete screen reads is set, progression may bump the
  /// program, and the draft's sets are cleared (the program and inputs stay,
  /// so the next workout starts where this one ended). Returns `null` and
  /// shows a toast when no set was logged.
  ///
  /// The note is not written here: the complete screen calls
  /// [setSessionNote] with the id from [WorkoutSummary.sessionId].
  WorkoutSession? finishActiveWorkout() {
    if (activeWorkout.sets.isEmpty) {
      showToast(
        AfStrings.workoutFinishEmptyToast,
        kind: ToastKind.info,
      );
      return null;
    }

    int totalReps = 0;
    double totalVolume = 0;
    final Set<String> methods = <String>{};
    for (final LoggedSet set in activeWorkout.sets) {
      totalReps += set.reps;
      totalVolume += set.weightKg * set.reps;
      methods.add(set.inputMethod);
    }

    final DateTime now = DateTime.now();
    final int durationSec = _durationSeconds;
    final int durationMin = _durationMinutes;
    final String label = DateFormat('MMM d, HH:mm').format(now);
    final String nowIso = now.toUtc().toIso8601String();
    final List<String> methodList = methods.toList(growable: false);

    // A full workout that falls well short of its program can be saved as a
    // micro session when the user enabled the classifier in Preferences. The
    // draft keeps its original sessionType so the next workout starts full.
    final Program? plannedProgram = programs
        .where((Program p) => p.id == activeWorkout.programId)
        .firstOrNull;
    final bool autoMicro = activeWorkout.sessionType == 'full' &&
        shouldAutoClassifyMicro(
          enabled: settings.autoMicroClassifier,
          programId: activeWorkout.programId,
          plannedExercises:
              plannedProgram?.exercises ?? activeWorkout.exercises,
          loggedSets: activeWorkout.sets,
          history: history,
        );
    final String sessionType = autoMicro ? 'micro' : activeWorkout.sessionType;

    final WorkoutSession session = WorkoutSession(
      id: 's_${DateTime.now().millisecondsSinceEpoch}',
      userId: _currentUserId,
      name: activeWorkout.sessionName,
      // An empty workout is not tied to a program, so it stays out of the
      // per-program progression graph.
      programId:
          activeWorkout.programId == 'p_empty' ? '' : activeWorkout.programId,
      type: sessionType,
      dateLabel: label,
      dayOfMonth: now.day,
      startedAtUtc: nowIso,
      durationMin: durationMin,
      reps: totalReps,
      volume: double.parse(totalVolume.toStringAsFixed(1)),
      setsCount: activeWorkout.sets.length,
      methods: methodList,
      setsDetail: activeWorkout.sets,
      createdAtUtc: nowIso,
      updatedAtUtc: nowIso,
    );

    history = <WorkoutSession>[session, ...history];
    lastCompletedWorkout = WorkoutSummary(
      name: session.name,
      type: session.type,
      durationMin: session.durationMin,
      durationSec: durationSec,
      totalSets: session.setsCount,
      totalReps: session.reps,
      totalVolume: session.volume,
      methods: methodList,
      sessionId: session.id,
    );
    // Double progression: only a full session whose planned sets were all
    // completed at the planned reps moves the program forward.
    _applyProgression(
      programId: activeWorkout.programId,
      sets: activeWorkout.sets,
      sessionType: sessionType,
    );

    activeWorkout = activeWorkout.copyWith(sets: <LoggedSet>[]);
    // Finishing ends the workout: no countdown or notification may survive it.
    _endRest();
    unawaited(persist());
    notifyStateChanged();
    if (autoMicro) {
      showToast(AfStrings.workoutAutoMicroToast, kind: ToastKind.info);
    }
    return session;
  }

  /// Moves every earned exercise of [programId] one progression step.
  void _applyProgression({
    required String programId,
    required List<LoggedSet> sets,
    required String sessionType,
  }) {
    if (sessionType != 'full' || programId.isEmpty) return;
    programs = programs.map((Program program) {
      if (program.id != programId) return program;
      bool touched = false;
      final List<ProgramExercise> next =
          program.exercises.map((ProgramExercise exercise) {
        if (!earnedProgression(exercise, sets)) return exercise;
        final ProgramExercise updated = progressExercise(exercise);
        if (updated.reps != exercise.reps ||
            updated.weightKg != exercise.weightKg) {
          touched = true;
        }
        return updated;
      }).toList(growable: false);
      return touched ? program.copyWith(exercises: next) : program;
    }).toList(growable: false);
  }

  /// Elapsed workout time, measured from the first logged set of the session.
  int get _durationMinutes {
    final int seconds = _durationSeconds;
    if (seconds <= 0) return 0;
    return (seconds / 60).ceil();
  }

  /// Elapsed workout time in seconds, measured from the first logged set.
  int get _durationSeconds {
    if (activeWorkout.sets.isEmpty) return 0;
    final DateTime first = DateTime.parse(activeWorkout.sets.first.loggedAtUtc);
    final int seconds = DateTime.now().difference(first).inSeconds;
    return seconds <= 0 ? 1 : seconds;
  }
}
