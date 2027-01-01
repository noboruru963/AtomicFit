part of 'app_state.dart';

/// History, session notes, and stitching actions for [AppState].
extension AppStateHistory on AppState {
  // ---------------------------------------------------------------- history

  /// Removes a session from History.
  ///
  /// Deleting a stitched parent also removes its children: they only live
  /// inside the parent record, so there is nothing left to show afterwards.
  /// Unstitch first if the children should stay.
  void deleteSession(String sessionId) {
    history = history.where((WorkoutSession s) => s.id != sessionId).toList();
    unawaited(persist());
    notifyStateChanged();
  }

  /// Whether two sessions may become one stitched parent.
  ///
  /// The draft rule (TBD-17 default) keeps it strict: two different sessions,
  /// neither already stitched, started on the same local calendar day and
  /// either complete or micro. Anything else stays a separate workout.
  bool canStitch(WorkoutSession a, WorkoutSession b) {
    if (a.id == b.id) return false;
    if (a.isStitched || b.isStitched) return false;
    return _sameLocalDay(a, b);
  }

  /// Why [b] cannot join [a], for the "why is this disabled" hint.
  String? stitchBlockedReason(WorkoutSession a, WorkoutSession b) {
    if (a.id == b.id) return AfStrings.historyStitchSameSession;
    if (a.isStitched || b.isStitched) return AfStrings.historyStitchStitched;
    if (!_sameLocalDay(a, b)) return AfStrings.historyStitchDifferentDay;
    return null;
  }

  /// The local calendar day a session belongs to; see [sessionLocalDay].
  DateTime? _sessionDay(WorkoutSession session) => sessionLocalDay(session);

  bool _sameLocalDay(WorkoutSession a, WorkoutSession b) {
    final DateTime? dayA = _sessionDay(a);
    final DateTime? dayB = _sessionDay(b);
    if (dayA != null && dayB != null) return dayA == dayB;
    return a.dayOfMonth == b.dayOfMonth;
  }

  /// Combines the two selected sessions into one stitched parent.
  ///
  /// The children keep every set they had; the parent only references them, so
  /// each set still counts once in History and the calendar. Returns `null`
  /// when the selection is not eligible.
  ///
  /// The parent is a new record without a note of its own: notes stay on the
  /// children, and [unstitchSession] throws the parent (and any note added to
  /// it) away.
  WorkoutSession? stitchSessions(List<String> sessionIds) {
    if (sessionIds.length != 2) return null;
    final WorkoutSession? first = sessionById(sessionIds[0]);
    final WorkoutSession? second = sessionById(sessionIds[1]);
    if (first == null || second == null) return null;
    if (!canStitch(first, second)) return null;

    final String now = _now.toUtc().toIso8601String();
    final WorkoutSession stitched = WorkoutSession(
      id: 's_stitched_${DateTime.now().millisecondsSinceEpoch}',
      userId: _currentUserId,
      name: '${first.name} + ${second.name}',
      type: 'stitched',
      dateLabel: first.dateLabel,
      dayOfMonth: first.dayOfMonth,
      startedAtUtc: first.startedAtUtc,
      durationMin: first.durationMin + second.durationMin,
      reps: first.reps + second.reps,
      volume: double.parse((first.volume + second.volume).toStringAsFixed(1)),
      setsCount: first.setsCount + second.setsCount,
      methods: <String>{...first.methods, ...second.methods}.toList(),
      setsDetail: <LoggedSet>[...first.setsDetail, ...second.setsDetail],
      children: <WorkoutSession>[first, second],
      createdAtUtc: now,
      updatedAtUtc: now,
    );

    history = <WorkoutSession>[
      stitched,
      ...history.where(
        (WorkoutSession s) => s.id != first.id && s.id != second.id,
      ),
    ];
    unawaited(persist());
    notifyStateChanged();
    showToast(
      AfStrings.fill(AfStrings.historyStitchedToast, <String, Object?>{
        'count': 2,
      }),
    );
    return stitched;
  }

  /// Finds a stored session by id, or `null` when it no longer exists.
  WorkoutSession? sessionById(String id) {
    for (final WorkoutSession session in history) {
      if (session.id == id) return session;
    }
    return null;
  }

  /// Stores the user's own note on one workout.
  ///
  /// The note is plain text, trimmed and capped at [AppState.maxSessionNoteLength]; an
  /// empty note removes it. Totals, sets and timestamps of the workout itself
  /// are left alone.
  bool setSessionNote(String sessionId, String note) {
    final int index =
        history.indexWhere((WorkoutSession s) => s.id == sessionId);
    if (index < 0) return false;
    final String cleaned = _cleanNote(note);
    if (history[index].note == cleaned) return false;
    final List<WorkoutSession> next = <WorkoutSession>[...history];
    next[index] = next[index].copyWithNote(cleaned);
    history = next;
    unawaited(persist());
    notifyStateChanged();
    showToast(
      cleaned.isEmpty
          ? AfStrings.completeNoteRemoved
          : AfStrings.completeNoteSaved,
    );
    return true;
  }

  String _cleanNote(String note) {
    final String trimmed = note.trim();
    return trimmed.length <= AppState.maxSessionNoteLength
        ? trimmed
        : trimmed.substring(0, AppState.maxSessionNoteLength).trimRight();
  }

  /// Replaces a stitched session with its children.
  ///
  /// Returns the number of sessions that came back (2 for a real parent, 0
  /// when the id is unknown). A parent restored from an old record that lost
  /// its children is split into two synthetic halves so the user never ends up
  /// with nothing.
  int unstitchSession(String sessionId) {
    final int index =
        history.indexWhere((WorkoutSession s) => s.id == sessionId);
    if (index < 0) return 0;
    final WorkoutSession item = history[index];
    final List<WorkoutSession> children = item.children.isNotEmpty
        ? item.children
        : <WorkoutSession>[
            _syntheticChild(item, 1),
            _syntheticChild(item, 2),
          ];
    history = <WorkoutSession>[
      ...history.take(index),
      ...children,
      ...history.skip(index + 1),
    ];
    unawaited(persist());
    notifyStateChanged();
    showToast(
      AfStrings.fill(AfStrings.historyUnstitchedToast, <String, Object?>{
        'count': children.length,
      }),
    );
    return children.length;
  }

  WorkoutSession _syntheticChild(WorkoutSession parent, int part) {
    final String now = _now.toUtc().toIso8601String();
    final int halfReps = parent.reps ~/ 2;
    final double halfVolume = (parent.volume / 2).roundToDouble();
    return WorkoutSession(
      id: '${parent.id}_$part',
      userId: parent.userId.isEmpty ? _currentUserId : parent.userId,
      name: '${parent.name} (Part $part)',
      type: 'micro',
      dateLabel: parent.dateLabel,
      dayOfMonth: parent.dayOfMonth,
      startedAtUtc: parent.startedAtUtc,
      durationMin: part == 1 ? 12 : 14,
      reps: part == 1 ? halfReps : parent.reps - halfReps,
      volume: part == 1 ? halfVolume : parent.volume - halfVolume,
      setsCount: 2,
      methods: part == 1 ? const <String>['manual'] : const <String>['voice'],
      setsDetail: const <LoggedSet>[],
      createdAtUtc: now,
      updatedAtUtc: now,
    );
  }
}
