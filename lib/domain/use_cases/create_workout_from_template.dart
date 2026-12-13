import '../entities/workout.dart';
import '../entities/workout_details.dart';
import '../entities/workout_enums.dart';
import '../entities/workout_exercise.dart';
import '../entities/workout_exercise_details.dart';
import '../repositories/exercise_repository.dart';
import '../repositories/workout_repository.dart';
import '../services/clock.dart';
import '../services/ready_workout_templates.dart';
import '../services/workout_validation_service.dart';

/// Copia una scheda pronta tra le schede dell'utente: da lì si modifica,
/// si pianifica e si esegue come qualsiasi altra. Scrittura unica e atomica.
class CreateWorkoutFromTemplate {
  const CreateWorkoutFromTemplate({
    required this.workoutRepository,
    required this.exerciseRepository,
    this.clock = const SystemClock(),
    this.validation = const WorkoutValidationService(),
  });

  final WorkoutRepository workoutRepository;
  final ExerciseRepository exerciseRepository;
  final Clock clock;
  final WorkoutValidationService validation;

  /// Ritorna l'id della nuova scheda. Lancia [StateError] se un esercizio
  /// non esiste nel catalogo installato o la scheda non è valida.
  Future<int> call({
    required int profileId,
    required ReadyWorkoutTemplate template,
  }) async {
    final now = clock.now();
    final rows = <WorkoutExerciseDetails>[];
    for (var i = 0; i < template.items.length; i++) {
      final item = template.items[i];
      final exercise = await exerciseRepository.getExerciseByCode(
        item.exerciseCode,
      );
      if (exercise == null) {
        throw StateError('Esercizio ${item.exerciseCode} non trovato.');
      }
      rows.add(
        WorkoutExerciseDetails(
          workoutExercise: WorkoutExercise(
            workoutId: 0,
            exerciseId: exercise.id,
            order: i + 1,
            sets: item.sets,
            repetitions: item.repetitions,
            durationSeconds: item.durationSeconds,
            restSeconds: item.restSeconds,
            createdAt: now,
            updatedAt: now,
          ),
          exercise: exercise,
        ),
      );
    }

    final workout = Workout(
      profileId: profileId,
      name: template.name,
      description: template.description,
      type: template.type,
      level: template.level,
      selectedLevels: {template.level},
      estimatedDurationMinutes: template.estimatedMinutes,
      status: WorkoutDefinitionStatus.ready,
      origin: WorkoutOrigin.system,
      createdAt: now,
      updatedAt: now,
    );
    final result = validation.validateReady(
      WorkoutDetails(workout: workout, exercises: rows),
    );
    if (!result.isValid) {
      throw StateError(result.errors.join(' '));
    }
    return workoutRepository.createWorkoutWithExercises(
      workout: workout,
      exercises: [for (final r in rows) r.workoutExercise],
    );
  }
}
