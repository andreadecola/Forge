import '../../../data/database/daos/app_settings_dao.dart';
import '../../../domain/entities/planned_activity.dart';
import '../../../domain/entities/planned_activity_enums.dart';
import '../../../domain/repositories/planned_activity_repository.dart';

/// Orario fisso di allenamenti e camminate, minuti dalla mezzanotte.
/// Ogni nuova attività lo prende da sola; un giorno può avere un orario
/// diverso scelto a mano.
class TrainingTimes {
  const TrainingTimes({this.workoutMinutes, this.walkMinutes});

  static const workoutKey = 'fixedWorkoutTimeMinutes';
  static const walkKey = 'fixedWalkTimeMinutes';

  final int? workoutMinutes;
  final int? walkMinutes;

  bool get isEmpty => workoutMinutes == null && walkMinutes == null;

  int? minutesFor(PlannedActivityType type) => switch (type) {
    PlannedActivityType.workout => workoutMinutes,
    PlannedActivityType.walk => walkMinutes,
    PlannedActivityType.recovery => null,
  };

  /// Orario dell'attività di [type] nel giorno [day], se fissato.
  DateTime? at(PlannedActivityType type, DateTime day) =>
      atMinutes(day, minutesFor(type));

  static DateTime? atMinutes(DateTime day, int? minutes) => minutes == null
      ? null
      : DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);

  static String label(int minutes) =>
      '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
      '${(minutes % 60).toString().padLeft(2, '0')}';

  static Future<TrainingTimes> load(AppSettingsDao dao) async {
    int? read(String? raw) {
      final value = int.tryParse(raw ?? '');
      return value != null && value >= 0 && value < 1440 ? value : null;
    }

    return TrainingTimes(
      workoutMinutes: read(await dao.getValue(workoutKey)),
      walkMinutes: read(await dao.getValue(walkKey)),
    );
  }

  static Future<void> save(AppSettingsDao dao, TrainingTimes times) async {
    await dao.setValue(workoutKey, '${times.workoutMinutes ?? -1}');
    await dao.setValue(walkKey, '${times.walkMinutes ?? -1}');
  }

  /// Applica il nuovo orario fisso alle attività da [today] in poi non
  /// ancora iniziate che non avevano un orario diverso scelto a mano
  /// (nessun orario, o quello fisso precedente). Ritorna gli id cambiati.
  static Future<List<int>> applyToFuture({
    required PlannedActivityRepository repository,
    required int profileId,
    required DateTime today,
    required TrainingTimes previous,
    required TrainingTimes next,
    required DateTime now,
  }) async {
    final changed = <int>[];
    final all = await repository.getAllForProfile(profileId: profileId);
    for (final PlannedActivity a in all) {
      if (a.type == PlannedActivityType.recovery ||
          a.scheduledDate.isBefore(today) ||
          a.workoutSessionId != null ||
          a.walkingSessionId != null ||
          a.status != PlannedActivityStatus.planned) {
        continue;
      }
      final old = previous.at(a.type, a.scheduledDate);
      final followsFixed = a.reminderAt == null || a.reminderAt == old;
      if (!followsFixed) continue;
      final updated = next.at(a.type, a.scheduledDate);
      if (updated == a.reminderAt) continue;
      await repository.updatePlannedActivity(
        a.copyWith(reminderAt: () => updated, updatedAt: now),
      );
      changed.add(a.id!);
    }
    return changed;
  }
}
