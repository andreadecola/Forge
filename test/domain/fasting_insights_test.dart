import 'package:flutter_test/flutter_test.dart';
import 'package:forge/domain/entities/fasting_session.dart';
import 'package:forge/domain/services/fasting_insights.dart';

FastingSession _fast({
  required DateTime start,
  int hours = 16,
  DateTime? end,
}) => FastingSession(
  id: 1,
  profileId: 1,
  startedAt: start,
  targetMinutes: hours * 60,
  protocol: FastingProtocol.p16_8,
  endedAt: end,
);

void main() {
  final now = DateTime(2026, 12, 13, 12);

  test('avanzamento, obiettivo e fine prevista di un digiuno in corso', () {
    final fast = _fast(start: DateTime(2026, 12, 12, 20));
    expect(fast.isActive, isTrue);
    expect(fast.elapsed(now), const Duration(hours: 16));
    expect(fast.reachedTarget(now), isTrue);
    expect(fast.progress(now), 1.0);
    expect(fast.targetEndAt, DateTime(2026, 12, 13, 12));

    final half = _fast(start: DateTime(2026, 12, 13, 4));
    expect(half.progress(now), 0.5);
    expect(half.reachedTarget(now), isFalse);
  });

  test('regole di validità: durata, futuro, fine prima dell\'inizio', () {
    String? check(DateTime start, int minutes, [DateTime? end]) =>
        FastingSession.validate(
          startedAt: start,
          targetMinutes: minutes,
          endedAt: end,
          now: now,
        );

    expect(check(DateTime(2026, 12, 13, 8), 16 * 60), isNull);
    expect(check(DateTime(2026, 12, 13, 8), 30), isNotNull);
    expect(check(DateTime(2026, 12, 13, 8), 8 * 24 * 60), isNotNull);
    expect(check(DateTime(2026, 12, 13, 14), 16 * 60), isNotNull);
    expect(
      check(DateTime(2026, 12, 13, 8), 16 * 60, DateTime(2026, 12, 13, 7)),
      isNotNull,
    );
  });

  test('protocollo sconosciuto diventa personalizzato', () {
    expect(FastingProtocol.fromCode('16_8'), FastingProtocol.p16_8);
    expect(FastingProtocol.fromCode('XYZ'), FastingProtocol.custom);
  });

  test('fasi indicative in base alle ore trascorse', () {
    expect(FastingStages.current(const Duration(hours: 1)).fromHours, 0);
    expect(FastingStages.current(const Duration(hours: 13)).fromHours, 12);
    expect(FastingStages.current(const Duration(hours: 30)).fromHours, 18);
  });

  test('riepilogo: completati, media, più lungo e giorni di fila', () {
    final sessions = [
      // Completato, finito oggi.
      _fast(start: DateTime(2026, 12, 12, 19), end: DateTime(2026, 12, 13, 11)),
      // Completato, finito ieri.
      _fast(start: DateTime(2026, 12, 11, 19), end: DateTime(2026, 12, 12, 11)),
      // Interrotto dopo 10 ore, l'altro ieri.
      _fast(start: DateTime(2026, 12, 10, 20), end: DateTime(2026, 12, 11, 6)),
      // In corso: escluso dal riepilogo.
      _fast(start: DateTime(2026, 12, 13, 11)),
    ];
    final summary = FastingSummary.from(sessions, now);
    expect(summary.totalCount, 3);
    expect(summary.completedCount, 2);
    expect(summary.longestMinutes, 16 * 60);
    expect(summary.averageMinutes, 14 * 60);
    expect(summary.currentStreakDays, 2);
  });

  test('riepilogo vuoto senza digiuni conclusi', () {
    final summary = FastingSummary.from(const [], now);
    expect(summary.totalCount, 0);
    expect(summary.currentStreakDays, 0);
  });

  test('formato della durata', () {
    expect(formatFastingDuration(const Duration(minutes: 45)), '45 min');
    expect(
      formatFastingDuration(const Duration(hours: 16, minutes: 5)),
      '16 h 05 min',
    );
  });

  test('digiuno e peso: ore per giorno e variazione nel periodo', () {
    final trend = FastingWeightTrend.build(
      sessions: [
        // 16 h completato, finito oggi.
        _fast(
          start: DateTime(2026, 12, 12, 20),
          end: DateTime(2026, 12, 13, 12),
        ),
        // 10 h interrotto, finito ieri.
        _fast(
          start: DateTime(2026, 12, 12, 0),
          end: DateTime(2026, 12, 12, 10),
        ),
        // Fuori dai 30 giorni.
        _fast(start: DateTime(2026, 10, 1, 20), end: DateTime(2026, 10, 2, 12)),
        // In corso: non conta.
        _fast(start: DateTime(2026, 12, 13, 11)),
      ],
      weights: [
        (DateTime(2026, 12, 12, 8), 79.0),
        (DateTime(2026, 11, 20, 8), 80.5),
        (DateTime(2026, 9, 1, 8), 90.0),
      ],
      now: now,
    );
    expect(trend.days, hasLength(30));
    expect(trend.days.last.minutes, 16 * 60);
    expect(trend.days.last.completed, isTrue);
    expect(trend.days[28].minutes, 10 * 60);
    expect(trend.days[28].completed, isFalse);
    expect(trend.fastingDays, 2);
    expect(trend.completedDays, 1);
    expect(trend.averageHoursOnFastingDays, 13);
    expect(trend.weightChangeKg, closeTo(-1.5, 0.001));
  });

  test('digiuno e peso: con una sola pesata nessuna variazione', () {
    final trend = FastingWeightTrend.build(
      sessions: const [],
      weights: [(DateTime(2026, 12, 12), 79.0)],
      now: now,
    );
    expect(trend.fastingDays, 0);
    expect(trend.weightChangeKg, isNull);
  });
}
