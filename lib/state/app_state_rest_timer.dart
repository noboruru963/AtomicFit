part of 'app_state.dart';

/// Rest-timer actions for [AppState].
extension AppStateRestTimer on AppState {
  // ------------------------------------------------------------- rest timer

  int get restTotalSeconds => activeWorkout.restTotalSeconds;

  /// Seconds left, always derived from the stored end time so the countdown
  /// stays correct while the app is backgrounded.
  int get restSecondsRemaining {
    if (restEndTime == null) return activeWorkout.restSeconds;
    final int remaining =
        (restEndTime!.difference(DateTime.now()).inMilliseconds / 1000).ceil();
    return remaining < 0 ? 0 : remaining;
  }

  bool get isTimerRunning => restRunning;

  /// Starts (or resumes) the countdown.
  ///
  /// Only the end time is stored; the 250 ms ticker just refreshes the UI, so
  /// the remaining time stays correct after the app was in the background.
  /// Reaching zero fires the bell, the vibration and [onRestTimerFinished]
  /// here (not on the screen), so the feedback still happens when the user
  /// navigated away.
  void startRestTimerCountdown() {
    timerRunId += 1;
    restRunning = true;
    restCompleted = false;
    // Resume from what is left, or restart the target when nothing is left.
    final int seconds = activeWorkout.restSeconds > 0
        ? activeWorkout.restSeconds
        : activeWorkout.restTotalSeconds;
    restEndTime = DateTime.now().add(Duration(seconds: seconds));
    restTimerNotifications?.cancelAutoOpen();
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (restEndTime == null) return;
      final int remaining = restSecondsRemaining;
      activeWorkout = activeWorkout.copyWith(restSeconds: remaining);
      if (remaining <= 0) {
        _ticker?.cancel();
        restRunning = false;
        restCompleted = true;
        restEndTime = null;
        _lastRestEndNotifiedAt = DateTime.now();
        activeWorkout = activeWorkout.copyWith(restSeconds: 0);
        restTimerNotifications?.showFinished(
          exercise: _restExerciseLabel,
          openAppOnRestEnd: settings.openAppOnRestEnd,
        );
        // Feedback lives here rather than on the screen so it still fires when
        // the app is backgrounded or the user navigated away.
        if (settings.bellSound) {
          unawaited(RestAlerts.instance.playBell());
        }
        if (settings.hapticFeedback) {
          unawaited(RestAlerts.instance.vibrate());
        }
        onRestTimerFinished?.call();
      }
      notifyStateChanged();
    });
    _syncRestNotification();
    notifyStateChanged();
  }

  /// The exercise the ongoing rest notification talks about.
  String get _restExerciseLabel => activeWorkout.currentExercise.isEmpty
      ? 'your workout'
      : activeWorkout.currentExercise;

  /// Pushes the countdown into the OS notification, or clears it when nothing
  /// is running or the user switched rest notifications off.
  void _syncRestNotification() {
    final DateTime? end = restEndTime;
    if (!restRunning || end == null) {
      restTimerNotifications?.cancelProgress();
      restTimerNotifications?.cancelAutoOpen();
      return;
    }
    if (!settings.restNotifications) {
      restTimerNotifications?.cancelProgress();
      return;
    }
    restTimerNotifications?.showProgress(
      exercise: _restExerciseLabel,
      endTime: end,
      openAppOnRestEnd: settings.openAppOnRestEnd,
    );
  }

  /// Schedules the native alarm when the app goes to the background while a
  /// rest is running and the user opted into opening AtomicFit at rest end.
  void handleAppBackgrounded() {
    final DateTime? end = restEndTime;
    if (!settings.openAppOnRestEnd || !restRunning || end == null) {
      restTimerNotifications?.cancelAutoOpen();
      return;
    }
    restTimerNotifications?.scheduleAutoOpen(
      exercise: _restExerciseLabel,
      endTime: end,
    );
  }

  /// Cancels the native alarm when the user returns to the app; the in-app
  /// ticker takes over again and must not trigger a redundant launch.
  void handleAppForegrounded() {
    restTimerNotifications?.cancelAutoOpen();
  }

  /// Handles a rest-over event delivered by the native alarm or a notification
  /// tap. Stops the countdown, gives the rest-complete feedback and returns
  /// false when the same completion was already handled a moment ago.
  bool handleRestEndedByAlarm() {
    restTimerNotifications?.cancelProgress();
    restTimerNotifications?.cancelAutoOpen();
    final DateTime now = DateTime.now();
    final DateTime? last = _lastRestEndNotifiedAt;
    if (last != null && now.difference(last) < const Duration(seconds: 3)) {
      return false;
    }
    _lastRestEndNotifiedAt = now;
    final bool wasRunning = restRunning || restEndTime != null;
    _ticker?.cancel();
    restRunning = false;
    restCompleted = true;
    restEndTime = null;
    activeWorkout = activeWorkout.copyWith(restSeconds: 0);
    if (settings.bellSound) {
      unawaited(RestAlerts.instance.playBell());
    }
    if (settings.hapticFeedback) {
      unawaited(RestAlerts.instance.vibrate());
    }
    if (wasRunning) unawaited(persist());
    showToast(AfStrings.timerCompleteToast);
    return true;
  }

  void pauseRestTimer() {
    if (!restRunning) return;
    restRunning = false;
    final int remaining = restSecondsRemaining;
    restEndTime = null;
    _ticker?.cancel();
    activeWorkout = activeWorkout.copyWith(restSeconds: remaining);
    _syncRestNotification();
    notifyStateChanged();
  }

  void resetRestTimer() {
    restRunning = false;
    restCompleted = false;
    restEndTime = null;
    _ticker?.cancel();
    activeWorkout = activeWorkout.copyWith(
      restSeconds: activeWorkout.restTotalSeconds,
    );
    _syncRestNotification();
    notifyStateChanged();
  }

  /// Stops the countdown and removes the OS notification, without notifying
  /// listeners. Used when a rest is over for good: Back to workout, finishing
  /// a workout, or starting another one.
  void _endRest() {
    restRunning = false;
    restCompleted = false;
    restEndTime = null;
    _ticker?.cancel();
    activeWorkout = activeWorkout.copyWith(restSeconds: 0);
    _syncRestNotification();
  }

  void skipRestTimer() {
    _endRest();
    notifyStateChanged();
  }

  /// Applies a ±15 second adjustment to the countdown.
  ///
  /// The new value also becomes the target duration, so every later set rests
  /// for the same time (the prototype keeps the last chosen duration).
  void adjustRestSeconds(int delta) {
    final int total = (activeWorkout.restTotalSeconds + delta).clamp(15, 10800);
    final int current =
        restRunning ? restSecondsRemaining : activeWorkout.restSeconds;
    final int next = (current + delta).clamp(0, total);
    activeWorkout = activeWorkout.copyWith(
      restSeconds: next,
      restTotalSeconds: total,
    );
    if (restRunning) {
      restEndTime = DateTime.now().add(Duration(seconds: next));
      _syncRestNotification();
    }
    notifyStateChanged();
  }

  /// Applies an edited minutes/seconds duration.
  String? setTimerDuration(int minutes, int seconds) {
    if (minutes < 0 || seconds < 0) {
      return 'Timer duration cannot be negative.';
    }
    if (seconds > 59) return 'Seconds must be between 0 and 59.';
    final int total = minutes * 60 + seconds;
    if (total <= 0) return 'Timer duration must be greater than 0 seconds.';
    if (total > 180 * 60) return 'Timer duration cannot exceed 180 minutes.';
    activeWorkout = activeWorkout.copyWith(
      restTotalSeconds: total,
      restSeconds: total,
    );
    restEndTime = null;
    restRunning = false;
    restCompleted = false;
    _ticker?.cancel();
    _syncRestNotification();
    notifyStateChanged();
    return null;
  }
}
