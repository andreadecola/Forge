import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/data/database/app_database.dart';
import 'package:forge/data/database/database_provider.dart';
import 'package:forge/data/repositories/equipment_repository_impl.dart';
import 'package:forge/data/repositories/forge_providers.dart';
import 'package:forge/data/repositories/profile_repository_impl.dart';
import 'package:forge/data/repositories/repository_providers.dart';
import 'package:forge/data/seed/exercise_catalog_seeder.dart';
import 'package:forge/domain/entities/equipment_item.dart';
import 'package:forge/domain/entities/planned_activity.dart';
import 'package:forge/domain/entities/planned_activity_enums.dart';
import 'package:forge/domain/entities/user_profile.dart';
import 'package:forge/domain/services/clock.dart';
import 'package:forge/domain/services/training_path.dart';
import 'package:forge/features/weekly_plan/application/training_path_providers.dart';
import 'package:forge/features/weekly_plan/application/training_path_service.dart';

class _Clock implements Clock {
  DateTime value = DateTime(2026, 12, 16, 9); // mercoledì

  @override
  DateTime now() => value;
}

void main() {
  late AppDatabase db;
  late ProviderContainer container;
  late TrainingPathService service;
  late _Clock clock;
  late int profileId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    final raw = File('assets/data/exercises_v1.json').readAsStringSync();
    await ExerciseCatalogSeeder(db).seedFromString(raw);
    profileId = await ProfileRepositoryImpl(db.userProfileDao).saveProfile(
      UserProfile(
        name: 'Alex',
        birthDate: DateTime(1990, 1, 1),
        heightCm: 175,
        initialWeightKg: 80,
        preferredWalkMinutes: 30,
        equipmentBudgetLimit: 50,
        startDate: DateTime(2026, 1, 1),
      ),
    );
    await EquipmentRepositoryImpl(db.userEquipmentDao).saveInitialEquipment(
      profileId: profileId,
      owned: {EquipmentItem.chair, EquipmentItem.wall},
    );
    clock = _Clock();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
      ],
    );
    service = container.read(trainingPathServiceProvider);
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<List<PlannedActivity>> all() => container
      .read(plannedActivityRepositoryProvider)
      .getAllForProfile(profileId: profileId);

  test('avvio: schede dello step e due settimane riempite da oggi', () async {
    final state = await service.start(
      profileId: profileId,
      stepNumber: 1,
      preferredDays: {1, 3, 5},
    );
    expect(state.step, 1);
    expect(state.stepStartedOn, DateTime(2026, 12, 14));
    expect(state.workoutIds.keys, ['FULL_BODY']);
    expect(state.filledWeeks, {DateTime(2026, 12, 14), DateTime(2026, 12, 21)});

    final workout = (await container
        .read(plannedActivityRepositoryProvider)
        .getAllForProfile(profileId: profileId));
    // Nulla nel passato (lunedì 14 e martedì 15).
    expect(
      workout.where((a) => a.scheduledDate.isBefore(DateTime(2026, 12, 16))),
      isEmpty,
    );
    // Settimana prossima completa: 2 allenamenti lun/ven, 2 camminate.
    final next = workout
        .where((a) => !a.scheduledDate.isBefore(DateTime(2026, 12, 21)))
        .toList();
    expect(
      next
          .where((a) => a.type == PlannedActivityType.workout)
          .map((a) => a.scheduledDate.weekday),
      [1, 5],
    );
    expect(next.where((a) => a.type == PlannedActivityType.walk), hasLength(2));
    expect(
      next
          .firstWhere((a) => a.type == PlannedActivityType.walk)
          .plannedDurationMinutes,
      TrainingPath.step(1).walkMinutes,
    );
    // Una sola attività al giorno.
    final days = workout.map((a) => a.scheduledDate).toList();
    expect(days.toSet(), hasLength(days.length));
  });

  test(
    'i giorni occupati non si toccano e ciò che togli resta tolto',
    () async {
      final repo = container.read(plannedActivityRepositoryProvider);
      await repo.addPlannedActivity(
        PlannedActivity(
          profileId: profileId,
          scheduledDate: DateTime(2026, 12, 21),
          type: PlannedActivityType.recovery,
          origin: PlannedActivityOrigin.user,
        ),
      );
      await service.start(
        profileId: profileId,
        stepNumber: 1,
        preferredDays: {1, 3, 5},
      );
      final monday = (await all())
          .where((a) => a.scheduledDate == DateTime(2026, 12, 21))
          .toList();
      expect(monday.single.type, PlannedActivityType.recovery);

      final friday = (await all()).firstWhere(
        (a) => a.scheduledDate == DateTime(2026, 12, 25),
      );
      await repo.deletePlannedActivity(friday.id!);
      expect(await service.ensureFilled(profileId), 0);
      expect(
        (await all()).where((a) => a.scheduledDate == DateTime(2026, 12, 25)),
        isEmpty,
      );
    },
  );

  test('la settimana dopo si riempie da sola', () async {
    await service.start(
      profileId: profileId,
      stepNumber: 1,
      preferredDays: {1, 3, 5},
    );
    clock.value = DateTime(2026, 12, 28, 8);
    expect(await service.ensureFilled(profileId), greaterThan(0));
    expect(
      (await all()).where(
        (a) => !a.scheduledDate.isBefore(DateTime(2027, 1, 4)),
      ),
      isNotEmpty,
    );
  });

  test('cambio step: nuove schede e settimane future rifatte', () async {
    await service.start(
      profileId: profileId,
      stepNumber: 1,
      preferredDays: {1, 3, 5},
    );
    await service.changeStep(profileId: profileId, stepNumber: 2);
    final state = (await service.load())!;
    expect(state.step, 2);
    expect(state.workoutIds.keys.toSet(), {'FULL_BODY', 'MOBILITY'});

    final next = (await all())
        .where((a) => !a.scheduledDate.isBefore(DateTime(2026, 12, 21)))
        .toList();
    expect(
      next.where((a) => a.type == PlannedActivityType.workout),
      hasLength(3),
    );
    expect(
      next
          .where((a) => a.type == PlannedActivityType.walk)
          .first
          .plannedDurationMinutes,
      TrainingPath.step(2).walkMinutes,
    );
    expect(
      next
          .where((a) => a.type == PlannedActivityType.workout)
          .every((a) => state.workoutIds.values.contains(a.workoutId)),
      isTrue,
    );
  });

  test(
    'interrompi: tolte le attività future del percorso, le tue restano',
    () async {
      await service.start(
        profileId: profileId,
        stepNumber: 1,
        preferredDays: {1, 3, 5},
      );
      await container
          .read(plannedActivityRepositoryProvider)
          .addPlannedActivity(
            PlannedActivity(
              profileId: profileId,
              scheduledDate: DateTime(2026, 12, 27),
              type: PlannedActivityType.recovery,
              origin: PlannedActivityOrigin.user,
            ),
          );
      await service.stop(profileId);
      expect(await service.load(), isNull);
      expect((await all()).single.type, PlannedActivityType.recovery);
    },
  );

  test('consiglio: settimane passate senza attività fatte', () async {
    await service.start(
      profileId: profileId,
      stepNumber: 2,
      preferredDays: {1, 3, 5},
    );
    // Due settimane dopo, nulla è stato fatto.
    clock.value = DateTime(2026, 12, 30, 8);
    final advice = await service.advice(profileId);
    expect(advice.fullWeeks, 2);
    expect(advice.recentCompletion, 0);
    expect(advice.kind, StepAdviceKind.considerEasier);
  });
}
