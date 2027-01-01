part of 'app_state.dart';

/// Calendar scheduling and reminder actions for [AppState].
extension AppStateScheduling on AppState {
  // ----------------------------------------------------------- scheduling

  /// The workout planned for [day], if any.
  ScheduledWorkout? scheduledOn(DateTime day) {
    for (final ScheduledWorkout item in scheduledWorkouts) {
      if (item.isOn(day)) return item;
    }
    return null;
  }

  /// The next planned workout that has not happened yet.
  ScheduledWorkout? get nextScheduledWorkout {
    ScheduledWorkout? next;
    for (final ScheduledWorkout item in scheduledWorkouts) {
      if (item.isPast) continue;
      if (next == null || item.dateTime.isBefore(next.dateTime)) {
        next = item;
      }
    }
    return next;
  }

  /// Plans [program] for the given local [date], [hour] and [minute].
  ///
  /// One workout per day: planning the same day again replaces the earlier
  /// entry and its reminder. Returns the planned workout.
  ScheduledWorkout scheduleWorkout({
    required DateTime date,
    required int hour,
    required int minute,
    required Program program,
  }) {
    final String now = DateTime.now().toUtc().toIso8601String();
    final List<ScheduledWorkout> kept = <ScheduledWorkout>[];
    for (final ScheduledWorkout item in scheduledWorkouts) {
      if (item.isOn(date)) {
        unawaited(reminders?.cancelWorkoutReminder(item.id));
      } else {
        kept.add(item);
      }
    }
    final ScheduledWorkout planned = ScheduledWorkout(
      id: 'sch_${date.year}-${date.month}-${date.day}_${program.id}',
      userId: user.id,
      programId: program.id,
      programName: program.name,
      year: date.year,
      month: date.month,
      day: date.day,
      hour: hour,
      minute: minute,
      createdAtUtc: now,
      updatedAtUtc: now,
    );
    scheduledWorkouts = <ScheduledWorkout>[...kept, planned]..sort(
        (ScheduledWorkout a, ScheduledWorkout b) =>
            a.dateTime.compareTo(b.dateTime));
    _armReminder(planned);
    unawaited(persist());
    notifyStateChanged();
    return planned;
  }

  /// Removes a planned workout and its reminder.
  void cancelScheduledWorkout(String scheduledId) {
    final bool existed =
        scheduledWorkouts.any((ScheduledWorkout s) => s.id == scheduledId);
    if (!existed) return;
    scheduledWorkouts = scheduledWorkouts
        .where((ScheduledWorkout s) => s.id != scheduledId)
        .toList(growable: false);
    unawaited(reminders?.cancelWorkoutReminder(scheduledId));
    unawaited(persist());
    notifyStateChanged();
  }

  /// (Re)arms the OS reminder for [item], or clears a stale one.
  void _armReminder(ScheduledWorkout item) {
    final WorkoutReminderScheduler? scheduler = reminders;
    if (scheduler == null) return;
    if (item.isPast) {
      unawaited(scheduler.cancelWorkoutReminder(item.id));
      return;
    }
    unawaited(scheduler.scheduleWorkoutReminder(
      scheduleId: item.id,
      programName: item.programName,
      when: item.dateTime,
    ));
  }

  /// Drops plans whose moment has passed, so "Up next" stays meaningful.
  void _purgePastSchedules() {
    final List<ScheduledWorkout> live = scheduledWorkouts
        .where((ScheduledWorkout item) => !item.isPast)
        .toList(growable: false);
    if (live.length != scheduledWorkouts.length) {
      scheduledWorkouts = live;
    }
  }

  /// Re-arms every future reminder.
  ///
  /// Android drops pending alarms when the app is reinstalled or the time zone
  /// changes; this restores them at launch.
  Future<void> reconcileReminders() async {
    final WorkoutReminderScheduler? scheduler = reminders;
    if (scheduler == null) return;
    _purgePastSchedules();
    for (final ScheduledWorkout item in scheduledWorkouts) {
      await scheduler.scheduleWorkoutReminder(
        scheduleId: item.id,
        programName: item.programName,
        when: item.dateTime,
      );
    }
  }
}
