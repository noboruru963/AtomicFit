import '../models/app_models.dart';

/// Progression calculations for the Programs > Progression section.
///
/// Everything here is pure Dart over the stored history, so the chart and the
/// tests share the exact same numbers.
///
/// The metric is **volume per session**: Σ(weight × reps) over the matching
/// logged sets. A bodyweight set (0 kg) still produces a point worth 0 kg.
///
/// Stitched sessions follow F-16: the parent only references its two children,
/// so the parent is **skipped** and each child becomes its own point. That
/// way every logged set is counted exactly once, stitched or not.

/// One point on a progression graph: one finished session.
class ProgressionPoint {
  const ProgressionPoint({
    required this.sessionId,
    required this.atUtc,
    required this.volumeKg,
  });

  /// The session (or stitched child) the point came from.
  final String sessionId;

  /// The session's stored start timestamp (`startedAtUtc`).
  final String atUtc;

  /// Σ(weight × reps) for this session and the selected exercise or program.
  final double volumeKg;

  DateTime? get at => DateTime.tryParse(atUtc);
}

/// The sessions that count once each, in stored order.
///
/// A stitched parent is replaced by its two children; everything else is kept
/// as is (full sessions, micro sessions, unfinished drafts never reach history).
List<WorkoutSession> countedSessions(List<WorkoutSession> history) {
  final List<WorkoutSession> out = <WorkoutSession>[];
  for (final WorkoutSession session in history) {
    if (session.isStitched) {
      out.addAll(session.children);
    } else {
      out.add(session);
    }
  }
  return out;
}

/// Volume per session for one exercise, oldest session first.
///
/// Only sessions with at least one logged set for [exerciseName] produce a
/// point; the name comparison ignores case and surrounding spaces.
List<ProgressionPoint> exerciseProgression(
  List<WorkoutSession> history,
  String exerciseName,
) {
  final String key = exerciseName.trim().toLowerCase();
  if (key.isEmpty) return const <ProgressionPoint>[];

  final List<ProgressionPoint> points = <ProgressionPoint>[];
  for (final WorkoutSession session in countedSessions(history)) {
    double volume = 0;
    bool found = false;
    for (final LoggedSet set in session.setsDetail) {
      if (set.exerciseName.trim().toLowerCase() != key) continue;
      found = true;
      volume += set.weightKg * set.reps;
    }
    if (!found) continue;
    points.add(
      ProgressionPoint(
        sessionId: session.id,
        atUtc: session.startedAtUtc,
        volumeKg: _round(volume),
      ),
    );
  }
  return _oldestFirst(points);
}

/// Volume per session for one program, oldest session first.
///
/// A session belongs to a program through [WorkoutSession.programId]. Empty
/// workouts and sessions logged before the link existed have no program id and
/// are therefore absent here.
List<ProgressionPoint> programProgression(
  List<WorkoutSession> history,
  String programId,
) {
  final String key = programId.trim();
  if (key.isEmpty) return const <ProgressionPoint>[];

  final List<ProgressionPoint> points = <ProgressionPoint>[];
  for (final WorkoutSession session in countedSessions(history)) {
    if (session.programId != key) continue;
    double volume = 0;
    for (final LoggedSet set in session.setsDetail) {
      volume += set.weightKg * set.reps;
    }
    points.add(
      ProgressionPoint(
        sessionId: session.id,
        atUtc: session.startedAtUtc,
        volumeKg: _round(volume),
      ),
    );
  }
  return _oldestFirst(points);
}

/// Exercise names that have at least one logged set, A–Z.
List<String> loggedExerciseNames(List<WorkoutSession> history) {
  final Map<String, String> byKey = <String, String>{};
  for (final WorkoutSession session in countedSessions(history)) {
    for (final LoggedSet set in session.setsDetail) {
      final String name = set.exerciseName.trim();
      if (name.isEmpty) continue;
      byKey.putIfAbsent(name.toLowerCase(), () => name);
    }
  }
  final List<String> names = byKey.values.toList();
  names.sort(
    (String a, String b) => a.toLowerCase().compareTo(b.toLowerCase()),
  );
  return names;
}

/// The newest [limit] points; [limit] of 0 (or more than there are) returns
/// everything.
List<ProgressionPoint> recentPoints(
  List<ProgressionPoint> points,
  int limit,
) {
  if (limit <= 0 || points.length <= limit) return points;
  return points.sublist(points.length - limit);
}

double _round(double value) => double.parse(value.toStringAsFixed(1));

/// Sorts by start time while keeping the stored order for equal timestamps.
List<ProgressionPoint> _oldestFirst(List<ProgressionPoint> points) {
  final List<int> order = List<int>.generate(points.length, (int i) => i);
  order.sort((int a, int b) {
    final DateTime? da = points[a].at;
    final DateTime? db = points[b].at;
    final int byTime;
    if (da != null && db != null) {
      byTime = da.compareTo(db);
    } else {
      byTime = points[a].atUtc.compareTo(points[b].atUtc);
    }
    return byTime != 0 ? byTime : a.compareTo(b);
  });
  return <ProgressionPoint>[for (final int i in order) points[i]];
}
