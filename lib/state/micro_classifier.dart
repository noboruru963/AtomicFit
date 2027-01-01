import '../models/app_models.dart';
import 'progression.dart';

/// Volume drop (kg) below the last same-program workout at which a finished
/// workout can be classified as a micro session.
///
/// The comparison is strict: `lastVolume - currentVolume > 500` (exactly 500
/// kg lower is not enough).
const double kAutoMicroVolumeDropKg = 500;

/// Whether finishing the current workout should save it as a **micro session**
/// even though it was started as a full workout.
///
/// This is pure Dart over the draft, the planned program and [history] so the
/// rule can be tested without touching the database. Every condition must hold:
///
/// 1. the user turned the option on (`enabled`);
/// 2. the workout belongs to a real program (`programId` is not empty or
///    `p_empty`) with at least one planned exercise;
/// 3. at least one set is logged and fewer sets are logged than the program
///    plans (sum of `sets` over the planned exercises);
/// 4. the set of logged exercise names is not identical to the set of planned
///    exercise names (names are trimmed and compared case-insensitively;
///    order is ignored). Even one missing, extra or renamed exercise counts as
///    different;
/// 5. the current volume (sum of `weightKg * reps` over the logged sets) is
///    more than [kAutoMicroVolumeDropKg] below the last recorded workout with
///    the same program.
///
/// "Last recorded workout" is the most recent session (full or micro) linked
/// to the same program by [WorkoutSession.programId]. Stitched parents only
/// reference their children, so the parent is skipped and its children are
/// considered (F-16). When no earlier session exists for the program the
/// condition is false and the workout stays a full session.
bool shouldAutoClassifyMicro({
  required bool enabled,
  required String programId,
  required List<ProgramExercise> plannedExercises,
  required List<LoggedSet> loggedSets,
  required List<WorkoutSession> history,
}) {
  if (!enabled) return false;

  final String programKey = programId.trim();
  if (programKey.isEmpty || programKey == 'p_empty') return false;
  if (plannedExercises.isEmpty || loggedSets.isEmpty) return false;

  int plannedSetCount = 0;
  final Set<String> plannedNames = <String>{};
  for (final ProgramExercise exercise in plannedExercises) {
    plannedSetCount += exercise.sets;
    final String name = exercise.name.trim().toLowerCase();
    if (name.isNotEmpty) plannedNames.add(name);
  }
  if (loggedSets.length >= plannedSetCount) return false;

  final Set<String> loggedNames = <String>{};
  for (final LoggedSet set in loggedSets) {
    final String name = set.exerciseName.trim().toLowerCase();
    if (name.isNotEmpty) loggedNames.add(name);
  }
  final bool sameNames = loggedNames.length == plannedNames.length &&
      loggedNames.every(plannedNames.contains);
  if (sameNames) return false;

  double currentVolume = 0;
  for (final LoggedSet set in loggedSets) {
    currentVolume += set.weightKg * set.reps;
  }

  final WorkoutSession? previous = _lastSessionForProgram(
    history,
    programKey,
  );
  if (previous == null) return false;

  return previous.volume - currentVolume > kAutoMicroVolumeDropKg;
}

/// The most recently started counted session for [programId], or null.
///
/// Stitched parents are skipped and their children are checked instead. Ties
/// keep the session that appears first in [history] (newest-first in the app).
WorkoutSession? _lastSessionForProgram(
  List<WorkoutSession> history,
  String programId,
) {
  WorkoutSession? latest;
  DateTime? latestAt;
  for (final WorkoutSession session in countedSessions(history)) {
    if (session.programId != programId) continue;
    final DateTime? at = DateTime.tryParse(session.startedAtUtc);
    if (latest == null) {
      latest = session;
      latestAt = at;
      continue;
    }
    final bool isNewer;
    if (at != null && latestAt != null) {
      isNewer = at.isAfter(latestAt);
    } else {
      isNewer = session.startedAtUtc.compareTo(latest.startedAtUtc) > 0;
    }
    if (isNewer) {
      latest = session;
      latestAt = at;
    }
  }
  return latest;
}
