import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/data/database/app_database.dart';
import 'package:forge/data/repositories/drift_exercise_repository.dart';
import 'package:forge/data/repositories/drift_workout_repository.dart';
import 'package:forge/data/seed/exercise_catalog_seeder.dart';
import 'package:forge/domain/entities/workout_enums.dart';
import 'package:forge/domain/services/ready_workout_templates.dart';
import 'package:forge/domain/use_cases/create_workout_from_template.dart';

import 'package:forge/data/repositories/profile_repository_impl.dart';
import 'package:forge/domain/entities/user_profile.dart';

void main() {
  late AppDatabase db;
  late DriftExerciseRepository exercises;
  late int profileId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    final raw = File('assets/data/exercises_v1.json').readAsStringSync();
    await ExerciseCatalogSeeder(db).seedFromString(raw);
    exercises = DriftExerciseRepository(db);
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
  });

  tearDown(() => db.close());

  test('ogni scheda pronta usa solo esercizi del catalogo reale', () async {
    final codes = ReadyWorkoutTemplates.all.map((t) => t.code).toSet();
    expect(codes, hasLength(ReadyWorkoutTemplates.all.length));
    for (final t in ReadyWorkoutTemplates.all) {
      for (final item in t.items) {
        expect(
          await exercises.getExerciseByCode(item.exerciseCode),
          isNotNull,
          reason: '${t.code}: ${item.exerciseCode}',
        );
      }
      expect(t.estimatedMinutes, inInclusiveRange(8, 40), reason: t.code);
    }
  });

  test('tutte le schede pronte si salvano come schede eseguibili', () async {
    final workouts = DriftWorkoutRepository(db);
    final create = CreateWorkoutFromTemplate(
      workoutRepository: workouts,
      exerciseRepository: exercises,
    );
    for (final t in ReadyWorkoutTemplates.all) {
      final id = await create(profileId: profileId, template: t);
      final details = (await workouts.getWorkoutDetails(id))!;
      expect(details.workout.name, t.name);
      expect(details.workout.origin, WorkoutOrigin.system);
      expect(details.workout.status, WorkoutDefinitionStatus.ready);
      expect(details.exercises, hasLength(t.items.length));
    }
  });
}
