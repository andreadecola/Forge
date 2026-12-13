import 'dart:convert';

import '../../../data/database/daos/app_settings_dao.dart';
import '../../../domain/entities/forge_generation_result.dart';
import '../../../domain/entities/forge_request.dart';
import '../../../domain/entities/persist_generated_workout_request.dart';
import '../../../domain/entities/planned_activity.dart';
import '../../../domain/entities/planned_activity_enums.dart';
import '../../../domain/entities/workout_enums.dart';
import '../../../domain/repositories/equipment_repository.dart';
import '../../../domain/repositories/planned_activity_repository.dart';
import '../../../domain/repositories/workout_repository.dart';
import '../../../domain/services/clock.dart';
import '../../../domain/services/training_path.dart';
import '../../../domain/services/user_equipment_resolver.dart';
import '../../../domain/services/weekly_planning_date_service.dart';
import '../../../domain/use_cases/generate_adapted_forge_workout.dart';
import '../../../domain/use_cases/persist_generated_workout.dart';
import '../../../domain/use_cases/planned_activity_session_lookup.dart';
import 'training_times.dart';

/// Stato del percorso a step, salvato nelle impostazioni dell'app.
class TrainingPathState {
  const TrainingPathState({
    required this.step,
    required this.stepStartedOn,
    required this.preferredDays,
    required this.workoutIds,
    required this.filledWeeks,
  });

  final int step;

  /// Lunedì della settimana in cui è iniziato lo step.
  final DateTime stepStartedOn;

  /// Giorni preferiti per allenarsi (1 = lunedì).
  final Set<int> preferredDays;

  /// Scheda dello step per tipo di allenamento (`WorkoutType.code` → id).
  final Map<String, int> workoutIds;

  /// Lunedì delle settimane già riempite: non si riempiono di nuovo, così
  /// ciò che l'utente toglie resta tolto.
  final Set<DateTime> filledWeeks;

  TrainingStep get trainingStep => TrainingPath.step(step);

  TrainingPathState copyWith({
    int? step,
    DateTime? stepStartedOn,
    Set<int>? preferredDays,
    Map<String, int>? workoutIds,
    Set<DateTime>? filledWeeks,
  }) => TrainingPathState(
    step: step ?? this.step,
    stepStartedOn: stepStartedOn ?? this.stepStartedOn,
    preferredDays: preferredDays ?? this.preferredDays,
    workoutIds: workoutIds ?? this.workoutIds,
    filledWeeks: filledWeeks ?? this.filledWeeks,
  );

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  String encode() => jsonEncode({
    'step': step,
    'stepStartedOn': _day(stepStartedOn),
    'preferredDays': preferredDays.toList()..sort(),
    'workoutIds': workoutIds,
    'filledWeeks': (filledWeeks.toList()..sort()).map(_day).toList(),
  });

  static TrainingPathState? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return TrainingPathState(
        step: (json['step'] as num).toInt(),
        stepStartedOn: DateTime.parse(json['stepStartedOn'] as String),
        preferredDays: {
          for (final d in json['preferredDays'] as List) (d as num).toInt(),
        },
        workoutIds: {
          for (final e in (json['workoutIds'] as Map).entries)
            e.key as String: (e.value as num).toInt(),
        },
        filledWeeks: {
          for (final w in json['filledWeeks'] as List)
            DateTime.parse(w as String),
        },
      );
    } on Object {
      return null;
    }
  }
}

/// Errore mostrabile all'utente.
class TrainingPathException implements Exception {
  const TrainingPathException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Gestisce il percorso a step: schede di ogni step generate da Forge,
/// settimane riempite in automatico secondo la settimana tipo, cambio step.
/// Una sola attività al giorno: i giorni già occupati non si toccano.
class TrainingPathService {
  TrainingPathService({
    required this.settings,
    required this.plannedActivities,
    required this.workouts,
    required this.equipment,
    required this.generateWorkout,
    required this.resolveSession,
    required this.clock,
  });

  static const settingsKey = 'trainingPath';

  final AppSettingsDao settings;
  final PlannedActivityRepository plannedActivities;
  final WorkoutRepository workouts;
  final EquipmentRepository equipment;
  final GenerateAdaptedForgeWorkout generateWorkout;
  final Future<LinkedSessionState> Function(PlannedActivity) resolveSession;
  final Clock clock;

  DateTime get _today => WeeklyPlanningDateService.atMidnight(clock.now());

  Future<TrainingPathState?> load() async =>
      TrainingPathState.decode(await settings.getValue(settingsKey));

  Future<void> _save(TrainingPathState? state) =>
      settings.setValue(settingsKey, state?.encode() ?? '');

  /// Avvia il percorso dallo step [stepNumber].
  Future<TrainingPathState> start({
    required int profileId,
    required int stepNumber,
    required Set<int> preferredDays,
  }) async {
    final step = TrainingPath.step(stepNumber);
    final ids = await _createWorkouts(profileId, step);
    final state = TrainingPathState(
      step: step.number,
      stepStartedOn: WeeklyPlanningDateService.weekStart(_today),
      preferredDays: preferredDays,
      workoutIds: ids,
      filledWeeks: const {},
    );
    await _save(state);
    await ensureFilled(profileId);
    return (await load())!;
  }

  /// Passa allo step [stepNumber]: nuove schede e settimane future rifatte.
  /// Le attività già fatte, in corso o aggiunte a mano restano.
  Future<void> changeStep({
    required int profileId,
    required int stepNumber,
  }) async {
    final current = await load();
    if (current == null) {
      throw const TrainingPathException('Nessun percorso attivo.');
    }
    final step = TrainingPath.step(stepNumber);
    final ids = await _createWorkouts(profileId, step);
    await _removeFuturePathActivities(profileId, current);
    final thisWeek = WeeklyPlanningDateService.weekStart(_today);
    await _save(
      current.copyWith(
        step: step.number,
        stepStartedOn: thisWeek,
        workoutIds: ids,
        filledWeeks: current.filledWeeks
            .where((w) => w.isBefore(thisWeek))
            .toSet(),
      ),
    );
    await ensureFilled(profileId);
  }

  /// Cambia i giorni preferiti e rifà le settimane future.
  Future<void> changePreferredDays({
    required int profileId,
    required Set<int> preferredDays,
  }) async {
    final current = await load();
    if (current == null) return;
    await _removeFuturePathActivities(profileId, current);
    final thisWeek = WeeklyPlanningDateService.weekStart(_today);
    await _save(
      current.copyWith(
        preferredDays: preferredDays,
        filledWeeks: current.filledWeeks
            .where((w) => w.isBefore(thisWeek))
            .toSet(),
      ),
    );
    await ensureFilled(profileId);
  }

  /// Interrompe il percorso: toglie le attività future non ancora iniziate.
  Future<void> stop(int profileId) async {
    final current = await load();
    if (current == null) return;
    await _removeFuturePathActivities(profileId, current);
    await _save(null);
  }

  /// Riempie settimana corrente e successiva, se non già fatto.
  /// Ritorna quante attività ha creato.
  Future<int> ensureFilled(int profileId) async {
    final state = await load();
    if (state == null) return 0;
    final thisWeek = WeeklyPlanningDateService.weekStart(_today);
    final weeks = [thisWeek, thisWeek.add(const Duration(days: 7))];
    var created = 0;
    final filled = Set<DateTime>.of(state.filledWeeks);
    for (final week in weeks) {
      if (filled.contains(week)) continue;
      created += await _fillWeek(profileId, state, week);
      filled.add(week);
    }
    // Teniamo solo le ultime settimane: il resto non serve più.
    final recent = filled
        .where((w) => !w.isBefore(thisWeek.subtract(const Duration(days: 56))))
        .toSet();
    await _save(state.copyWith(filledWeeks: recent));
    return created;
  }

  Future<int> _fillWeek(
    int profileId,
    TrainingPathState state,
    DateTime weekStart,
  ) async {
    final weekEnd = WeeklyPlanningDateService.weekEnd(weekStart);
    final existing = await plannedActivities.getForWeek(
      profileId: profileId,
      weekStart: weekStart,
      weekEnd: weekEnd,
    );
    final busy = existing.map((a) => a.scheduledDate).toSet();
    final times = await TrainingTimes.load(settings);
    final layout = TrainingPath.layout(state.trainingStep, state.preferredDays);
    final now = clock.now();
    var created = 0;
    for (var i = 0; i < 7; i++) {
      final day = WeeklyPlanningDateService.atMidnight(
        DateTime(weekStart.year, weekStart.month, weekStart.day + i),
      );
      if (day.isBefore(_today) || busy.contains(day)) continue;
      final plan = layout[i + 1]!;
      PlannedActivity? activity;
      switch (plan.kind) {
        case TrainingDayKind.workout:
          final id = state.workoutIds[plan.workoutType!.code];
          if (id == null) continue;
          activity = PlannedActivity(
            profileId: profileId,
            scheduledDate: day,
            type: PlannedActivityType.workout,
            workoutId: id,
            origin: PlannedActivityOrigin.forgeEngine,
            reminderAt: times.at(PlannedActivityType.workout, day),
            createdAt: now,
            updatedAt: now,
          );
        case TrainingDayKind.walk:
          activity = PlannedActivity(
            profileId: profileId,
            scheduledDate: day,
            type: PlannedActivityType.walk,
            plannedDurationMinutes: state.trainingStep.walkMinutes,
            origin: PlannedActivityOrigin.forgeEngine,
            reminderAt: times.at(PlannedActivityType.walk, day),
            createdAt: now,
            updatedAt: now,
          );
        case TrainingDayKind.rest:
          continue;
      }
      await plannedActivities.addPlannedActivity(activity);
      created++;
    }
    return created;
  }

  /// Attività del percorso da oggi in poi, non iniziate: si possono rifare.
  Future<void> _removeFuturePathActivities(
    int profileId,
    TrainingPathState state,
  ) async {
    final pathWorkouts = state.workoutIds.values.toSet();
    final all = await plannedActivities.getAllForProfile(profileId: profileId);
    for (final a in all) {
      final isPath =
          a.origin == PlannedActivityOrigin.forgeEngine &&
          (a.type == PlannedActivityType.walk ||
              pathWorkouts.contains(a.workoutId));
      if (!isPath ||
          a.scheduledDate.isBefore(_today) ||
          a.workoutSessionId != null ||
          a.walkingSessionId != null) {
        continue;
      }
      await plannedActivities.deletePlannedActivity(a.id!);
    }
  }

  /// Consiglio sullo step in base alle settimane intere già passate.
  Future<StepAdvice> advice(int profileId) async {
    final state = await load();
    if (state == null) {
      return const StepAdvice(
        kind: StepAdviceKind.keepGoing,
        fullWeeks: 0,
        recentCompletion: null,
      );
    }
    final thisWeek = WeeklyPlanningDateService.weekStart(_today);
    final outcomes = <WeekOutcome>[];
    for (
      var week = state.stepStartedOn;
      week.isBefore(thisWeek);
      week = WeeklyPlanningDateService.atMidnight(
        DateTime(week.year, week.month, week.day + 7),
      )
    ) {
      final activities = await plannedActivities.getForWeek(
        profileId: profileId,
        weekStart: week,
        weekEnd: WeeklyPlanningDateService.weekEnd(week),
      );
      var planned = 0;
      var done = 0;
      for (final a in activities) {
        if (a.type == PlannedActivityType.recovery) continue;
        planned++;
        if (await resolveSession(a) == LinkedSessionState.completed) done++;
      }
      outcomes.add((planned: planned, done: done));
    }
    return TrainingPath.evaluate(step: state.trainingStep, weeks: outcomes);
  }

  Future<Map<String, int>> _createWorkouts(
    int profileId,
    TrainingStep step,
  ) async {
    final owned = await equipment.getOwnedEquipment(profileId);
    final codes = UserEquipmentResolver.toMasterCodes(
      owned.map((s) => s.item.code),
    );
    final persist = PersistGeneratedWorkout(workouts, clock: clock);
    final maxLevel = step.levels.reduce((a, b) => a > b ? a : b);
    final ids = <String, int>{};
    for (final type in step.distinctTypes) {
      // Se l'attrezzatura non basta per il livello o il tipo, si ripiega
      // su tutti i livelli fino al massimo e poi su un total body.
      final attempts = <(WorkoutType, Set<int>)>[
        (type, step.levels),
        (type, {for (var l = 1; l <= maxLevel; l++) l}),
        if (type != WorkoutType.fullBody)
          (WorkoutType.fullBody, {for (var l = 1; l <= maxLevel; l++) l}),
      ];
      int? id;
      for (final (attemptType, levels) in attempts) {
        final result = await generateWorkout(
          request: ForgeRequest(
            profileId: profileId,
            userLevel: levels.reduce((a, b) => a > b ? a : b),
            selectedLevels: levels,
            availableEquipmentCodes: codes,
            targetDurationMinutes: step.workoutMinutes,
            workoutType: attemptType,
          ),
          profileId: profileId,
          now: clock.now(),
        );
        if (!result.success || result.plan == null) continue;
        final persisted = await persist(
          PersistGeneratedWorkoutRequest(
            profileId: profileId,
            generationResult: ForgeGenerationResult(
              plan: result.plan!.plan,
              errors: result.errors,
              warnings: result.warnings,
              evaluation: result.evaluation,
            ),
            name: 'Step ${step.number} · ${typeLabel(type)}',
            description:
                'Scheda dello step ${step.number} «${step.name}» del percorso.',
          ),
        );
        if (persisted.success) {
          id = persisted.workoutId;
          break;
        }
      }
      if (id == null) {
        throw const TrainingPathException(
          'Forge non riesce a creare le schede con l\'attrezzatura che hai. '
          'Controlla l\'attrezzatura nel Profilo e riprova.',
        );
      }
      ids[type.code] = id;
    }
    return ids;
  }

  static String typeLabel(WorkoutType type) => switch (type) {
    WorkoutType.fullBody => 'Total body',
    WorkoutType.upperBody => 'Parte alta',
    WorkoutType.lowerBody => 'Gambe e glutei',
    WorkoutType.mobility => 'Mobilità',
    WorkoutType.cardio => 'Cardio',
    WorkoutType.recovery => 'Recupero',
    WorkoutType.custom => 'Allenamento',
  };
}
