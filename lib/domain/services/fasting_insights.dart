import '../entities/fasting_session.dart';

/// Fase indicativa del digiuno. Gli orari sono medie generali tratte dalla
/// divulgazione: variano da persona a persona e non sono misurati da Forge.
class FastingStage {
  const FastingStage({
    required this.fromHours,
    required this.title,
    required this.description,
  });

  final int fromHours;
  final String title;
  final String description;
}

abstract final class FastingStages {
  static const List<FastingStage> all = [
    FastingStage(
      fromHours: 0,
      title: 'Digestione',
      description: 'Il corpo usa l\'energia dell\'ultimo pasto.',
    ),
    FastingStage(
      fromHours: 4,
      title: 'Zuccheri in calo',
      description: 'Glicemia e insulina tornano verso i valori di base.',
    ),
    FastingStage(
      fromHours: 12,
      title: 'Più grassi come energia',
      description:
          'Le riserve di zuccheri si riducono e aumenta l\'uso dei grassi.',
    ),
    FastingStage(
      fromHours: 18,
      title: 'Chetosi lieve',
      description:
          'In alcune persone compaiono i chetoni; dipende molto da dieta '
          'e attività.',
    ),
  ];

  static const String disclaimer =
      'Fasi indicative: gli orari cambiano da persona a persona e non sono '
      'misurati dall\'app.';

  /// Fase corrente per le ore trascorse.
  static FastingStage current(Duration elapsed) {
    var result = all.first;
    for (final stage in all) {
      if (elapsed.inMinutes >= stage.fromHours * 60) result = stage;
    }
    return result;
  }
}

/// Riepilogo dello storico dei digiuni conclusi.
class FastingSummary {
  const FastingSummary({
    required this.completedCount,
    required this.totalCount,
    required this.averageMinutes,
    required this.longestMinutes,
    required this.currentStreakDays,
  });

  /// Digiuni conclusi che hanno raggiunto l'obiettivo.
  final int completedCount;

  /// Digiuni conclusi, raggiunti o interrotti.
  final int totalCount;
  final int averageMinutes;
  final int longestMinutes;

  /// Giorni consecutivi, fino a oggi o ieri, con almeno un digiuno
  /// completato (conta il giorno in cui il digiuno è terminato).
  final int currentStreakDays;

  static FastingSummary from(List<FastingSession> sessions, DateTime now) {
    final finished = sessions.where((s) => !s.isActive).toList();
    if (finished.isEmpty) {
      return const FastingSummary(
        completedCount: 0,
        totalCount: 0,
        averageMinutes: 0,
        longestMinutes: 0,
        currentStreakDays: 0,
      );
    }
    final durations = finished.map((s) => s.elapsed(now).inMinutes).toList();
    final completed = finished.where((s) => s.reachedTarget(now)).toList();

    DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);
    final completedDays = completed.map((s) => day(s.endedAt!)).toSet();
    var cursor = day(now);
    if (!completedDays.contains(cursor)) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    var streak = 0;
    while (completedDays.contains(cursor)) {
      streak++;
      cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
    }

    return FastingSummary(
      completedCount: completed.length,
      totalCount: finished.length,
      averageMinutes: (durations.reduce((a, b) => a + b) / durations.length)
          .round(),
      longestMinutes: durations.reduce((a, b) => a > b ? a : b),
      currentStreakDays: streak,
    );
  }
}

/// Ore di digiuno di un giorno (conta il giorno in cui il digiuno finisce).
class FastingDay {
  const FastingDay({
    required this.date,
    required this.minutes,
    required this.completed,
  });

  final DateTime date;
  final int minutes;

  /// Almeno un digiuno del giorno ha raggiunto l'obiettivo.
  final bool completed;
}

/// Digiuno e peso nello stesso periodo, per confrontarli a colpo d'occhio.
/// Nessuna correlazione calcolata: troppi fattori in gioco per affermarla.
class FastingWeightTrend {
  const FastingWeightTrend({
    required this.days,
    required this.firstWeightKg,
    required this.lastWeightKg,
  });

  final List<FastingDay> days;
  final double? firstWeightKg;
  final double? lastWeightKg;

  int get fastingDays => days.where((d) => d.minutes > 0).length;
  int get completedDays => days.where((d) => d.completed).length;

  double get averageHoursOnFastingDays {
    final active = days.where((d) => d.minutes > 0).toList();
    if (active.isEmpty) return 0;
    return active.map((d) => d.minutes).reduce((a, b) => a + b) /
        active.length /
        60;
  }

  double? get weightChangeKg => firstWeightKg == null || lastWeightKg == null
      ? null
      : lastWeightKg! - firstWeightKg!;

  /// [weights]: coppie (data, kg) in qualsiasi ordine.
  static FastingWeightTrend build({
    required List<FastingSession> sessions,
    required List<(DateTime, double)> weights,
    required DateTime now,
    int days = 30,
  }) {
    DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);
    final today = day(now);
    final first = DateTime(today.year, today.month, today.day - (days - 1));
    final minutesByDay = <DateTime, int>{};
    final completedByDay = <DateTime>{};
    for (final s in sessions) {
      if (s.isActive) continue;
      final d = day(s.endedAt!);
      if (d.isBefore(first) || d.isAfter(today)) continue;
      minutesByDay[d] = (minutesByDay[d] ?? 0) + s.elapsed(now).inMinutes;
      if (s.reachedTarget(now)) completedByDay.add(d);
    }
    final result = [
      for (var i = 0; i < days; i++)
        () {
          final d = DateTime(first.year, first.month, first.day + i);
          return FastingDay(
            date: d,
            minutes: minutesByDay[d] ?? 0,
            completed: completedByDay.contains(d),
          );
        }(),
    ];

    final inRange =
        weights
            .where(
              (w) => !day(w.$1).isBefore(first) && !day(w.$1).isAfter(today),
            )
            .toList()
          ..sort((a, b) => a.$1.compareTo(b.$1));
    return FastingWeightTrend(
      days: result,
      firstWeightKg: inRange.isEmpty ? null : inRange.first.$2,
      lastWeightKg: inRange.length < 2 ? null : inRange.last.$2,
    );
  }
}

/// "16 h 05 min", "45 min".
String formatFastingDuration(Duration duration) {
  final totalMinutes = duration.inMinutes;
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;
  if (hours == 0) return '$minutes min';
  return '$hours h ${minutes.toString().padLeft(2, '0')} min';
}
