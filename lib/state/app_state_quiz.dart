part of 'app_state.dart';

/// Re-engagement quiz actions for [AppState].
extension AppStateQuiz on AppState {
  // ------------------------------------------------------------------- quiz

  List<QuizQuestion> get activeQuizQuestions => SeedData.quizQuestions;

  void selectQuizOption(String questionId, String value) {
    quizAnswers[questionId] = value;
    notifyStateChanged();
  }

  void setQuizStep(int index) {
    quizStepIndex = index;
    notifyStateChanged();
  }

  /// The quiz rule table, ported from `getComputedQuizAdjustment`
  /// (`index.html` lines 1885-1895) and extended so an all-high answer set can
  /// never cut the load (see [computeQuizAdjustment]).
  QuizAdjustment computedQuizAdjustment() => computeQuizAdjustment(quizAnswers);

  /// Applies the adjusted weights to the active program.
  ///
  /// The adjustment is written straight into the Current program (there is no
  /// separate version record in this build), the draft is rebuilt from it, and
  /// the Home banner is hidden. **Keep my old program** on the preview screen
  /// is the only way back, so nothing is applied before the user taps Accept.
  void acceptAdjustedProgram() {
    final QuizAdjustment adjustment = computedQuizAdjustment();
    final Program? active = getActiveProgram();
    if (active != null) {
      programs = programs.map((Program p) {
        if (p.id != active.id) return p;
        return p.copyWith(
          exercises: p.exercises
              .map(
                (ProgramExercise e) => e.copyWith(
                  weightKg: _roundToHalf(e.weightKg * adjustment.factor),
                ),
              )
              .toList(),
        );
      }).toList();
      activeWorkout = _workoutFor(active, 'full', clearSets: true);
    }
    isProgramAdjusted = true;
    adjustmentFactor = adjustment.factor;
    showQuizBannerOnHome = false;
    unawaited(persist());
    notifyStateChanged();
    showToast(
      'Adjusted program accepted (${adjustment.pctText} load applied)!',
    );
  }

  void keepOldProgram() {
    isProgramAdjusted = false;
    showQuizBannerOnHome = false;
    unawaited(persist());
    notifyStateChanged();
    showToast('Kept original program weights.', kind: ToastKind.info);
  }

  void dismissQuizBanner() {
    showQuizBannerOnHome = false;
    unawaited(persist());
    notifyStateChanged();
    showToast(
      'Quiz reminder snoozed. You can launch it anytime from Settings.',
      kind: ToastKind.info,
    );
  }

  void retriggerQuizBanner() {
    showQuizBannerOnHome = true;
    unawaited(persist());
    notifyStateChanged();
  }
}
