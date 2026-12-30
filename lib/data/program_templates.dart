import '../models/app_models.dart';

/// A ready-made program offered in **Programs > Pre-existing programs**.
///
/// The library is intentionally empty for now (`kPreExistingPrograms` is an
/// empty list); the Programs page and this model are ready for the team to
/// fill the list with data later without touching the screen.
class ProgramTemplate {
  const ProgramTemplate({
    required this.id,
    required this.name,
    required this.description,
    required this.splitGroup,
    required this.type,
    required this.duration,
    required this.frequency,
    required this.difficulty,
    required this.exercises,
  });

  final String id;
  final String name;
  final String description;
  final String splitGroup;
  final String type;
  final String duration;
  final String frequency;
  final String difficulty;
  final List<ProgramExercise> exercises;
}

/// The ready-made program library shown under **Pre-existing programs**.
///
/// Empty on purpose (ASSUMPTION: the team supplies the programs later).
const List<ProgramTemplate> kPreExistingPrograms = <ProgramTemplate>[];
