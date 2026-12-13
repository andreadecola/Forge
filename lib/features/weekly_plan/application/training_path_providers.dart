import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/database/database_provider.dart';
import '../../../data/repositories/forge_providers.dart';
import '../../../data/repositories/repository_providers.dart';
import '../../../data/repositories/walking_session_providers.dart';
import '../../../data/repositories/workout_providers.dart';
import '../../../data/repositories/workout_session_providers.dart';
import '../../../domain/services/training_path.dart';
import '../../../domain/services/weekly_planning_date_service.dart';
import '../../../domain/use_cases/planned_activity_session_lookup.dart';
import '../../notifications/application/notification_providers.dart';
import 'training_path_service.dart';
import 'training_times.dart';

final trainingPathServiceProvider = Provider<TrainingPathService>((ref) {
  return TrainingPathService(
    settings: ref.watch(databaseProvider).appSettingsDao,
    plannedActivities: ref.watch(plannedActivityRepositoryProvider),
    workouts: ref.watch(workoutRepositoryProvider),
    equipment: ref.watch(equipmentRepositoryProvider),
    generateWorkout: ref.watch(generateAdaptedForgeWorkoutProvider),
    resolveSession: (activity) => resolveLinkedSessionState(
      activity,
      ref.read(workoutSessionRepositoryProvider),
      ref.read(walkingSessionRepositoryProvider),
    ),
    clock: ref.watch(clockProvider),
  );
});

/// Stato del percorso, `null` se non è attivo. Al primo caricamento riempie
/// anche la settimana corrente e la successiva, se mancano.
final trainingPathStateProvider =
    FutureProvider.family<TrainingPathState?, int>((ref, profileId) async {
      final service = ref.watch(trainingPathServiceProvider);
      final state = await service.load();
      if (state == null) return null;
      try {
        final created = await service.ensureFilled(profileId);
        if (created > 0) await _syncReminders(ref, profileId);
      } on Object {
        // Le settimane si riprovano alla prossima apertura.
      }
      return service.load();
    });

final trainingPathAdviceProvider = FutureProvider.family<StepAdvice, int>((
  ref,
  profileId,
) async {
  await ref.watch(trainingPathStateProvider(profileId).future);
  return ref.watch(trainingPathServiceProvider).advice(profileId);
});

Future<void> _syncReminders(Ref ref, int profileId) async {
  try {
    await ref
        .read(plannedActivityReminderSyncServiceProvider)
        .syncAllPlannedActivityReminders(profileId: profileId);
  } on Object {
    // Un problema di notifiche non annulla il piano.
  }
}

final trainingPathControllerProvider = Provider<TrainingPathController>(
  (ref) => TrainingPathController(ref),
);

class TrainingPathController {
  TrainingPathController(this._ref);

  final Ref _ref;

  TrainingPathService get _service => _ref.read(trainingPathServiceProvider);

  Future<void> start({
    required int profileId,
    required int stepNumber,
    required Set<int> preferredDays,
  }) => _run(
    profileId,
    () => _service.start(
      profileId: profileId,
      stepNumber: stepNumber,
      preferredDays: preferredDays,
    ),
  );

  Future<void> changeStep({required int profileId, required int stepNumber}) =>
      _run(
        profileId,
        () => _service.changeStep(profileId: profileId, stepNumber: stepNumber),
      );

  Future<void> changePreferredDays({
    required int profileId,
    required Set<int> preferredDays,
  }) => _run(
    profileId,
    () => _service.changePreferredDays(
      profileId: profileId,
      preferredDays: preferredDays,
    ),
  );

  Future<void> stop(int profileId) =>
      _run(profileId, () => _service.stop(profileId));

  Future<void> _run(int profileId, Future<Object?> Function() action) async {
    await action();
    _ref.invalidate(trainingPathStateProvider(profileId));
    _ref.invalidate(trainingPathAdviceProvider(profileId));
    _ref.invalidate(watchWorkoutsProvider(profileId));
    await _syncReminders(_ref, profileId);
  }
}

/// Orario fisso di allenamenti e camminate.
final trainingTimesProvider = FutureProvider<TrainingTimes>((ref) {
  return TrainingTimes.load(ref.watch(databaseProvider).appSettingsDao);
});

final trainingTimesControllerProvider = Provider<TrainingTimesController>(
  (ref) => TrainingTimesController(ref),
);

class TrainingTimesController {
  TrainingTimesController(this._ref);

  final Ref _ref;

  /// Salva il nuovo orario fisso e lo applica ai giorni da oggi in poi.
  /// Ritorna quante attività sono state aggiornate.
  Future<int> save({
    required int profileId,
    required TrainingTimes next,
  }) async {
    final dao = _ref.read(databaseProvider).appSettingsDao;
    final previous = await TrainingTimes.load(dao);
    await TrainingTimes.save(dao, next);
    final now = _ref.read(clockProvider).now();
    final changed = await TrainingTimes.applyToFuture(
      repository: _ref.read(plannedActivityRepositoryProvider),
      profileId: profileId,
      today: WeeklyPlanningDateService.atMidnight(now),
      previous: previous,
      next: next,
      now: now,
    );
    _ref.invalidate(trainingTimesProvider);
    await _syncReminders(_ref, profileId);
    return changed.length;
  }
}
