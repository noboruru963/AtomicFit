part of 'app_state.dart';

/// Discover catalogue browsing and custom-exercise actions for [AppState].
extension AppStateCatalogue on AppState {
  // -------------------------------------------------------------- catalogue

  /// The body-part filter pills offered by the Discover screen.
  ///
  /// "Other" is only offered when at least one exercise uses it — the same
  /// rule as the prototype's `getAvailableDiscoverFilters`.
  List<String> get availableCatalogueFilters {
    final bool hasOther = catalogue.any(
      (Exercise e) => _bodyPartLabel(e) == 'Other',
    );
    return discoverBodyPartFilters
        .where((String filter) => filter != 'Other' || hasOther)
        .toList(growable: false);
  }

  /// The display label of an exercise's body part.
  String _bodyPartLabel(Exercise exercise) {
    if (exercise.bodyPartLabel.isNotEmpty) return exercise.bodyPartLabel;
    return normalizeExerciseBodyPart(
      exercise.bodyPart.isEmpty ? exercise.category : exercise.bodyPart,
      primaryMuscles: exercise.primaryMuscles,
    );
  }

  /// The lower-cased search haystack of an exercise.
  String _searchIndexFor(Exercise exercise) {
    if (exercise.searchIndex.isNotEmpty) return exercise.searchIndex;
    return buildSearchIndex(
      id: exercise.id,
      name: exercise.nameEn.isEmpty ? exercise.name : exercise.nameEn,
      description: exercise.descriptionEn.isEmpty
          ? exercise.description
          : exercise.descriptionEn,
      bodyPart: exercise.bodyPart,
      bodyPartLabel: _bodyPartLabel(exercise),
      exerciseCategory: exercise.exerciseCategory,
      difficulty: exercise.difficulty,
      equipment: exercise.equipment,
      equipmentLabel: exercise.equipment,
      isBodyweight: exercise.isBodyweight,
      isUnilateral: exercise.isUnilateral,
      primaryMuscles: exercise.primaryMuscles,
      secondaryMuscles: exercise.secondaryMuscles,
      goals: exercise.goals,
      tags: exercise.tags,
    );
  }

  /// Whether an exercise passes the current Discover filter and search.
  bool matchesCatalogueFilters(Exercise exercise) {
    final bool filterMatches = matchesBodyPartFilter(
      bodyPartLabel: _bodyPartLabel(exercise),
      exerciseCategory: exercise.exerciseCategory,
      goals: exercise.goals,
      tags: exercise.tags,
      filter: catalogueFilter,
    );
    final bool searchMatches =
        matchesSearchIndex(_searchIndexFor(exercise), catalogueSearch);
    return filterMatches && searchMatches;
  }

  /// The Discover results for the current filter and search.
  ///
  /// The database answers the query; without a repository the state falls
  /// back to filtering the in-memory catalogue.
  Future<List<Exercise>> searchCatalogue(
      {int limit = 60, int offset = 0}) async {
    final ExerciseRepository? repository = _exercises;
    if (repository != null) {
      return repository.search(
        query: catalogueSearch,
        bodyPartFilter: catalogueFilter,
        limit: limit,
        offset: offset,
      );
    }
    final List<Exercise> filtered =
        catalogue.where(matchesCatalogueFilters).toList(growable: false);
    if (limit <= 0) return filtered;
    return filtered.skip(offset).take(limit).toList(growable: false);
  }

  /// How many exercises match the current filter and search.
  Future<int> countCatalogue() async {
    final ExerciseRepository? repository = _exercises;
    if (repository != null) {
      return repository.count(
        query: catalogueSearch,
        bodyPartFilter: catalogueFilter,
      );
    }
    return catalogue.where(matchesCatalogueFilters).length;
  }

  /// The exercise the Discover detail screen is showing.
  Exercise? get selectedExercise {
    final String? id = selectedExerciseId;
    if (id == null) return null;
    for (final Exercise exercise in catalogue) {
      if (exercise.id == id) return exercise;
    }
    return null;
  }

  /// Opens the detail screen of an exercise.
  void openExerciseDetail(String exerciseId) {
    selectedExerciseId = exerciseId;
    notifyStateChanged();
  }

  /// Clears the Discover search and body-part filter.
  void resetCatalogueFilters() {
    catalogueFilter = 'All';
    catalogueSearch = '';
    discoverVisibleLimit = 60;
    notifyStateChanged();
  }

  /// Reveals the next batch of Discover results.
  void showMoreCatalogue() {
    discoverVisibleLimit += 120;
    notifyStateChanged();
  }

  Exercise? findExercise(String name) {
    for (final Exercise exercise in catalogue) {
      if (exercise.name.toLowerCase() == name.toLowerCase()) return exercise;
    }
    return null;
  }

  /// Adds an exercise to the catalogue and to the active workout + program.
  Exercise addExerciseToWorkoutAndProgram({
    required String name,
    int sets = 3,
    int reps = 10,
    double weightKg = 15,
    String category = 'Custom',
  }) {
    Exercise? exercise = findExercise(name);
    if (exercise == null) {
      final String now = _now.toUtc().toIso8601String();
      final String bodyPartLabel =
          normalizeExerciseBodyPart(category, primaryMuscles: const <String>[]);
      exercise = Exercise(
        id: 'cat_custom_${DateTime.now().millisecondsSinceEpoch}',
        userId: _currentUserId,
        name: name,
        nameEn: name,
        category: bodyPartLabel,
        bodyPart: category,
        bodyPartLabel: bodyPartLabel,
        exerciseCategory: 'strength',
        difficulty: 'beginner',
        equipment: weightKg > 0 ? 'dumbbell' : 'none',
        isBodyweight: weightKg <= 0,
        defaultKg: weightKg,
        defaultReps: reps,
        defaultSets: sets,
        description: 'Custom exercise added manually.',
        descriptionEn: 'Custom exercise added manually.',
        isCustom: true,
        createdAtUtc: now,
        updatedAtUtc: now,
      );
      exercise = exercise.copyWith(
        searchIndex: buildSearchIndex(
          id: exercise.id,
          name: name,
          description: exercise.description,
          bodyPart: exercise.bodyPart,
          bodyPartLabel: bodyPartLabel,
          exerciseCategory: exercise.exerciseCategory,
          difficulty: exercise.difficulty,
          equipment: exercise.equipment,
          equipmentLabel: formatExerciseIdentifier(exercise.equipment),
          isBodyweight: exercise.isBodyweight,
          isUnilateral: exercise.isUnilateral,
          primaryMuscles: exercise.primaryMuscles,
          secondaryMuscles: exercise.secondaryMuscles,
          goals: exercise.goals,
          tags: exercise.tags,
        ),
      );
      catalogue = <Exercise>[exercise, ...catalogue];
      final ExerciseRepository? repository = _exercises;
      if (repository != null) {
        unawaited(repository.upsert(exercise));
      }
    } else {
      catalogue = catalogue.map((Exercise e) {
        if (e.id != exercise!.id) return e;
        return e.copyWith(
          defaultKg: weightKg,
          defaultReps: reps,
          defaultSets: sets,
        );
      }).toList();
    }

    final ProgramExercise programExercise = ProgramExercise(
      name: name,
      sets: sets,
      reps: reps,
      weightKg: weightKg,
      exerciseId: exercise.id,
    );

    final List<ProgramExercise> workoutExercises =
        List<ProgramExercise>.from(activeWorkout.exercises);
    final bool alreadyInWorkout = workoutExercises.any(
      (ProgramExercise e) => e.name.toLowerCase() == name.toLowerCase(),
    );
    if (!alreadyInWorkout) {
      workoutExercises.add(programExercise);
    }

    final String programId = activeWorkout.programId;
    programs = programs.map((Program p) {
      if (p.id != programId) return p;
      final bool already = p.exercises.any(
        (ProgramExercise e) => e.name.toLowerCase() == name.toLowerCase(),
      );
      if (already) return p;
      return p.copyWith(exercises: <ProgramExercise>[
        ...p.exercises,
        programExercise,
      ]);
    }).toList();

    activeWorkout = activeWorkout.copyWith(
      exercises: workoutExercises,
      currentExercise: name,
      weightInput: weightKg.toString(),
      repsInput: reps,
    );
    unawaited(persist());
    notifyStateChanged();
    return exercise;
  }

  /// Removes a user-created exercise from Discover, from every program and
  /// from the active workout draft.
  ///
  /// Seeded catalogue exercises cannot be deleted: the prototype keeps them
  /// available for every program. History is left untouched, so sets that
  /// were already logged stay in their sessions. The catalogue row is soft
  /// deleted through [ExerciseRepository.softDelete].
  ///
  /// Returns whether anything was removed.
  bool deleteCustomExercise(String exerciseId) {
    final Exercise? target =
        catalogue.where((Exercise e) => e.id == exerciseId).firstOrNull;
    if (target == null || !target.isCustom) {
      showToast(AfStrings.discoverDeleteNotCustom, kind: ToastKind.info);
      return false;
    }

    final String lowerName = target.name.trim().toLowerCase();
    bool isTarget(ProgramExercise exercise) =>
        exercise.exerciseId == exerciseId ||
        exercise.name.trim().toLowerCase() == lowerName;

    catalogue = catalogue
        .where((Exercise e) => e.id != exerciseId)
        .toList(growable: false);

    programs = programs.map((Program program) {
      final List<ProgramExercise> kept =
          program.exercises.where((ProgramExercise e) => !isTarget(e)).toList();
      if (kept.length == program.exercises.length) return program;
      return program.copyWith(exercises: kept);
    }).toList(growable: false);

    final List<ProgramExercise> workoutExercises = activeWorkout.exercises
        .where((ProgramExercise e) => !isTarget(e))
        .toList(growable: false);
    if (workoutExercises.length != activeWorkout.exercises.length) {
      final bool wasCurrent =
          activeWorkout.currentExercise.trim().toLowerCase() == lowerName;
      final ProgramExercise? next =
          workoutExercises.isEmpty ? null : workoutExercises.first;
      activeWorkout = activeWorkout.copyWith(
        exercises: workoutExercises,
        currentExercise:
            wasCurrent ? (next?.name ?? '') : activeWorkout.currentExercise,
        weightInput: wasCurrent
            ? (next == null ? '0' : _weightText(next))
            : activeWorkout.weightInput,
        repsInput: wasCurrent ? (next?.reps ?? 10) : activeWorkout.repsInput,
      );
    }

    final ExerciseRepository? repository = _exercises;
    if (repository != null) {
      unawaited(repository.softDelete(exerciseId));
    }
    unawaited(persist());
    notifyStateChanged();
    showToast(
      AfStrings.fill(AfStrings.discoverDeletedToast, <String, Object?>{
        'name': target.name,
      }),
    );
    return true;
  }
}
