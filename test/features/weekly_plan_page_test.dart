import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:forge/app.dart';
import 'package:forge/data/database/app_database.dart';
import 'package:forge/data/database/database_provider.dart';
import 'package:forge/data/repositories/drift_planned_activity_repository.dart';
import 'package:forge/data/repositories/drift_workout_repository.dart';
import 'package:forge/data/repositories/forge_providers.dart';
import 'package:forge/data/repositories/profile_repository_impl.dart';
import 'package:forge/domain/entities/planned_activity.dart';
import 'package:forge/domain/entities/planned_activity_enums.dart';
import 'package:forge/domain/entities/workout.dart';
import 'package:forge/domain/entities/workout_enums.dart';
import 'package:forge/domain/entities/workout_exercise.dart';
import 'package:forge/domain/services/clock.dart';
import 'package:forge/features/weekly_plan/application/training_times.dart';

import 'exercise_test_fixtures.dart';

/// «La mia settimana»: striscia dei giorni, giorno scelto con aggiunta in un
/// tocco (una attività al giorno), azioni Sposta/Salta/Togli, navigazione,
/// copia della settimana scorsa. `fixedNow` è mercoledì 26 agosto 2026.
void main() {
  final fixedNow = DateTime(2026, 8, 26, 12);
  final today = DateTime(2026, 8, 26);

  late AppDatabase database;
  late int profileId;

  setUp(() async {
    database = memoryDatabase();
    await seedAppWith(database);
    profileId = (await ProfileRepositoryImpl(
      database.userProfileDao,
    ).getCurrentProfile())!.id!;
  });

  tearDown(() => database.close());

  DriftPlannedActivityRepository repo() =>
      DriftPlannedActivityRepository(database.attivitaPianificateDao);

  Future<List<PlannedActivity>> activities(WidgetTester tester) async =>
      (await tester.runAsync(
        () => repo().getAllForProfile(profileId: profileId),
      ))!;

  Future<int> createWorkoutWithExercise(String name) async {
    final workouts = DriftWorkoutRepository(database);
    final workoutId = await workouts.createWorkout(
      Workout(
        profileId: profileId,
        name: name,
        type: WorkoutType.lowerBody,
        level: 1,
        status: WorkoutDefinitionStatus.ready,
        origin: WorkoutOrigin.user,
      ),
    );
    final exerciseId = (await database.eserciziDao.getByCode(
      'EX-AVAILABLE',
    ))!.id;
    await workouts.addExercise(
      workoutId: workoutId,
      exercise: WorkoutExercise(
        workoutId: workoutId,
        exerciseId: exerciseId,
        order: 1,
        sets: 1,
        repetitions: 10,
      ),
    );
    return workoutId;
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> openPage(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          clockProvider.overrideWithValue(_FixedClock(fixedNow)),
        ],
        child: const ForgeApp(),
      ),
    );
    await settle(tester);
    final button = find.byKey(const ValueKey('home-plan-workout'));
    await tester.scrollUntilVisible(
      button,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tap(tester, button);
  }

  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  }

  testWidgets('settimana vuota: 7 giorni, oggi selezionato, aggiunta rapida '
      'e invito al percorso', (tester) async {
    await openPage(tester);
    expect(find.text('La mia settimana'), findsOneWidget);
    for (var d = 1; d <= 7; d++) {
      expect(find.byKey(ValueKey('day-$d')), findsOneWidget);
    }
    expect(find.textContaining('Mercoledì'), findsOneWidget);
    expect(find.text('Oggi'), findsOneWidget);
    expect(find.byKey(const ValueKey('day-empty')), findsOneWidget);
    expect(find.byKey(const ValueKey('quick-add-workout')), findsOneWidget);
    expect(find.byKey(const ValueKey('quick-add-walk')), findsOneWidget);
    expect(find.byKey(const ValueKey('quick-add-recovery')), findsOneWidget);
    expect(find.byKey(const ValueKey('path-intro')), findsOneWidget);
    await dispose(tester);
  });

  testWidgets('camminata in due tocchi; poi il giorno è occupato', (
    tester,
  ) async {
    await openPage(tester);
    await tap(tester, find.byKey(const ValueKey('quick-add-walk')));
    await tap(tester, find.byKey(const ValueKey('walk-minutes-30')));

    final saved = await activities(tester);
    expect(saved.single.type, PlannedActivityType.walk);
    expect(saved.single.scheduledDate, today);
    expect(saved.single.plannedDurationMinutes, 30);
    // Una attività al giorno: niente più pulsanti di aggiunta.
    expect(find.byKey(const ValueKey('quick-add-walk')), findsNothing);
    expect(find.byKey(const ValueKey('activity-move')), findsOneWidget);
    await dispose(tester);
  });

  testWidgets('riposo su un altro giorno scelto dalla striscia', (
    tester,
  ) async {
    await openPage(tester);
    await tap(tester, find.byKey(const ValueKey('day-5')));
    expect(find.textContaining('Venerdì'), findsOneWidget);
    await tap(tester, find.byKey(const ValueKey('quick-add-recovery')));

    final saved = await activities(tester);
    expect(saved.single.type, PlannedActivityType.recovery);
    expect(saved.single.scheduledDate, DateTime(2026, 8, 28));
    await dispose(tester);
  });

  testWidgets('allenamento scelto tra le proprie schede', (tester) async {
    final workoutId = (await tester.runAsync(
      () => createWorkoutWithExercise('Gambe facili'),
    ))!;
    await openPage(tester);
    await tap(tester, find.byKey(const ValueKey('day-4')));
    await tap(tester, find.byKey(const ValueKey('quick-add-workout')));
    await tap(tester, find.text('Gambe facili'));

    final saved = await activities(tester);
    expect(saved.single.workoutId, workoutId);
    expect(saved.single.scheduledDate, DateTime(2026, 8, 27));
    await dispose(tester);
  });

  testWidgets('Sposta propone solo i giorni liberi della settimana', (
    tester,
  ) async {
    await tester.runAsync(() async {
      for (final day in [today, DateTime(2026, 8, 27)]) {
        await repo().addPlannedActivity(
          PlannedActivity(
            profileId: profileId,
            scheduledDate: day,
            type: PlannedActivityType.walk,
            plannedDurationMinutes: 20,
            origin: PlannedActivityOrigin.user,
          ),
        );
      }
    });
    await openPage(tester);
    await tap(tester, find.byKey(const ValueKey('activity-move')));
    // Giovedì è occupato, lunedì e martedì sono passati.
    expect(find.byKey(const ValueKey('move-to-4')), findsNothing);
    expect(find.byKey(const ValueKey('move-to-1')), findsNothing);
    await tap(tester, find.byKey(const ValueKey('move-to-6')));

    final days = (await activities(tester)).map((a) => a.scheduledDate).toSet();
    expect(days, {DateTime(2026, 8, 27), DateTime(2026, 8, 29)});
    await dispose(tester);
  });

  testWidgets('Salta e Rimetti nel piano', (tester) async {
    await tester.runAsync(
      () => repo().addPlannedActivity(
        PlannedActivity(
          profileId: profileId,
          scheduledDate: today,
          type: PlannedActivityType.walk,
          plannedDurationMinutes: 20,
          origin: PlannedActivityOrigin.user,
        ),
      ),
    );
    await openPage(tester);
    await tap(tester, find.byKey(const ValueKey('activity-skip')));
    expect(
      (await activities(tester)).single.status,
      PlannedActivityStatus.skipped,
    );
    expect(find.textContaining('Saltata'), findsWidgets);

    await tap(tester, find.byKey(const ValueKey('activity-restore')));
    expect(
      (await activities(tester)).single.status,
      PlannedActivityStatus.planned,
    );
    await dispose(tester);
  });

  testWidgets('Togli dopo conferma libera il giorno', (tester) async {
    await tester.runAsync(
      () => repo().addPlannedActivity(
        PlannedActivity(
          profileId: profileId,
          scheduledDate: today,
          type: PlannedActivityType.recovery,
          origin: PlannedActivityOrigin.user,
        ),
      ),
    );
    await openPage(tester);
    await tap(tester, find.byKey(const ValueKey('activity-delete')));
    await tap(tester, find.byKey(const ValueKey('activity-delete-confirm')));
    expect(await activities(tester), isEmpty);
    expect(find.byKey(const ValueKey('quick-add-walk')), findsOneWidget);
    await dispose(tester);
  });

  testWidgets('navigazione: settimana dopo e ritorno a oggi', (tester) async {
    await openPage(tester);
    expect(find.byKey(const ValueKey('week-today')), findsNothing);
    await tap(tester, find.byTooltip('Settimana successiva'));
    expect(find.textContaining('31'), findsWidgets);
    expect(find.byKey(const ValueKey('week-today')), findsOneWidget);
    await tap(tester, find.byKey(const ValueKey('week-today')));
    expect(find.byKey(const ValueKey('week-today')), findsNothing);
    expect(find.text('Oggi'), findsOneWidget);
    await dispose(tester);
  });

  testWidgets('copia dalla settimana scorsa nei giorni liberi da oggi', (
    tester,
  ) async {
    await tester.runAsync(() async {
      // Settimana scorsa: lunedì (ora passato) e giovedì.
      for (final day in [DateTime(2026, 8, 17), DateTime(2026, 8, 20)]) {
        await repo().addPlannedActivity(
          PlannedActivity(
            profileId: profileId,
            scheduledDate: day,
            type: PlannedActivityType.walk,
            plannedDurationMinutes: 25,
            origin: PlannedActivityOrigin.user,
          ),
        );
      }
    });
    await openPage(tester);
    await tap(tester, find.byKey(const ValueKey('week-menu')));
    await tap(tester, find.text('Copia dalla settimana scorsa'));

    final thisWeek = (await activities(
      tester,
    )).where((a) => !a.scheduledDate.isBefore(DateTime(2026, 8, 24)));
    expect(thisWeek.single.scheduledDate, DateTime(2026, 8, 27));
    expect(thisWeek.single.plannedDurationMinutes, 25);
    await dispose(tester);
  });

  testWidgets('orario fisso: le attività nuove lo prendono da sole e il '
      'cambio vale per i giorni futuri senza orario scelto a mano', (
    tester,
  ) async {
    await tester.runAsync(
      () => TrainingTimes.save(
        database.appSettingsDao,
        const TrainingTimes(workoutMinutes: 18 * 60, walkMinutes: 7 * 60 + 30),
      ),
    );
    final custom = DateTime(2026, 8, 28, 12, 15);
    await tester.runAsync(
      () => repo().addPlannedActivity(
        PlannedActivity(
          profileId: profileId,
          scheduledDate: DateTime(2026, 8, 28),
          type: PlannedActivityType.walk,
          plannedDurationMinutes: 20,
          origin: PlannedActivityOrigin.user,
          reminderAt: custom,
        ),
      ),
    );
    await openPage(tester);
    expect(
      find.textContaining('Allenamento alle 18:00 · camminata alle 07:30'),
      findsOneWidget,
    );

    await tap(tester, find.byKey(const ValueKey('quick-add-walk')));
    await tap(tester, find.byKey(const ValueKey('walk-minutes-30')));
    var walk = (await activities(
      tester,
    )).firstWhere((a) => a.scheduledDate == today);
    expect(walk.reminderAt, DateTime(2026, 8, 26, 7, 30));
    expect(find.text('Alle 07:30'), findsOneWidget);

    // Stessa logica del salvataggio dal foglio «Orario fisso».
    final changed = (await tester.runAsync(
      () => TrainingTimes.applyToFuture(
        repository: repo(),
        profileId: profileId,
        today: today,
        previous: const TrainingTimes(
          workoutMinutes: 18 * 60,
          walkMinutes: 7 * 60 + 30,
        ),
        next: const TrainingTimes(
          workoutMinutes: 18 * 60,
          walkMinutes: 19 * 60,
        ),
        now: fixedNow,
      ),
    ))!.length;
    expect(changed, 1);
    final all = await activities(tester);
    walk = all.firstWhere((a) => a.scheduledDate == today);
    expect(walk.reminderAt, DateTime(2026, 8, 26, 19));
    expect(
      all
          .firstWhere((a) => a.scheduledDate == DateTime(2026, 8, 28))
          .reminderAt,
      custom,
    );
    await dispose(tester);
  });

  testWidgets('orario di un solo giorno: torna all\'orario fisso o si toglie', (
    tester,
  ) async {
    await tester.runAsync(
      () => TrainingTimes.save(
        database.appSettingsDao,
        const TrainingTimes(walkMinutes: 8 * 60),
      ),
    );
    await tester.runAsync(
      () => repo().addPlannedActivity(
        PlannedActivity(
          profileId: profileId,
          scheduledDate: today,
          type: PlannedActivityType.walk,
          plannedDurationMinutes: 20,
          origin: PlannedActivityOrigin.user,
          reminderAt: DateTime(2026, 8, 26, 21),
        ),
      ),
    );
    await openPage(tester);
    expect(find.text('Alle 21:00'), findsOneWidget);

    await tap(tester, find.byKey(const ValueKey('activity-time')));
    await tap(tester, find.byKey(const ValueKey('time-fixed')));
    expect(
      (await activities(tester)).single.reminderAt,
      DateTime(2026, 8, 26, 8),
    );
    expect(find.text('Alle 08:00'), findsOneWidget);
    // Lascia sparire l'avviso prima di riaprire il foglio.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();

    await tap(tester, find.byKey(const ValueKey('activity-time')));
    await tap(tester, find.byKey(const ValueKey('time-none')));
    expect((await activities(tester)).single.reminderAt, isNull);
    expect(find.text('Orario'), findsOneWidget);
    await dispose(tester);
  });

  testWidgets('foglio Orario fisso: togliere la camminata e salvare', (
    tester,
  ) async {
    await tester.runAsync(
      () => TrainingTimes.save(
        database.appSettingsDao,
        const TrainingTimes(workoutMinutes: 18 * 60, walkMinutes: 8 * 60),
      ),
    );
    await tester.runAsync(
      () => repo().addPlannedActivity(
        PlannedActivity(
          profileId: profileId,
          scheduledDate: today,
          type: PlannedActivityType.walk,
          plannedDurationMinutes: 20,
          origin: PlannedActivityOrigin.user,
          reminderAt: DateTime(2026, 8, 26, 8),
        ),
      ),
    );
    await openPage(tester);
    await tap(tester, find.byKey(const ValueKey('fixed-times-edit')));
    expect(find.text('Alle 18:00'), findsOneWidget);
    await tap(tester, find.byTooltip('Togli orario').last);
    expect(find.text('Nessun orario'), findsOneWidget);
    await tap(tester, find.byKey(const ValueKey('fixed-times-save')));

    expect(find.text('Allenamento alle 18:00'), findsOneWidget);
    expect((await activities(tester)).single.reminderAt, isNull);
    final saved = (await tester.runAsync(
      () => TrainingTimes.load(database.appSettingsDao),
    ))!;
    expect(saved.workoutMinutes, 18 * 60);
    expect(saved.walkMinutes, isNull);
    await dispose(tester);
  });

  testWidgets('schermo piccolo e testo grande: nessun overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 560);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await openPage(tester);
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('quick-add-walk')),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(tester, find.byKey(const ValueKey('quick-add-walk')));
    await tap(tester, find.byKey(const ValueKey('walk-minutes-20')));
    expect(tester.takeException(), isNull);
    await dispose(tester);
  });
}

class _FixedClock implements Clock {
  const _FixedClock(this._now);

  final DateTime _now;

  @override
  DateTime now() => _now;
}
