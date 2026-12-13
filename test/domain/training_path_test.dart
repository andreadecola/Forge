import 'package:flutter_test/flutter_test.dart';
import 'package:forge/domain/services/training_path.dart';

void main() {
  test('ogni step sta in una settimana con una attività al giorno', () {
    for (final step in TrainingPath.steps) {
      expect(step.activeDays, lessThanOrEqualTo(7), reason: step.name);
      expect(step.restDays, greaterThanOrEqualTo(1), reason: step.name);
    }
    // Si sale davvero: minuti di allenamento e camminata non calano mai.
    for (var i = 1; i < TrainingPath.steps.length; i++) {
      final a = TrainingPath.steps[i - 1];
      final b = TrainingPath.steps[i];
      expect(b.workoutMinutes, greaterThan(a.workoutMinutes));
      expect(b.walkMinutes, greaterThanOrEqualTo(a.walkMinutes));
    }
  });

  test('settimana tipo: allenamenti nei giorni preferiti, camminate negli '
      'altri', () {
    final step = TrainingPath.step(2); // 3 allenamenti, 2 camminate
    final layout = TrainingPath.layout(step, {1, 3, 5});
    final workoutDays = [
      for (final e in layout.entries)
        if (e.value.kind == TrainingDayKind.workout) e.key,
    ];
    final walkDays = [
      for (final e in layout.entries)
        if (e.value.kind == TrainingDayKind.walk) e.key,
    ];
    expect(workoutDays, [1, 3, 5]);
    expect(walkDays, hasLength(2));
    expect(walkDays.toSet().intersection({1, 3, 5}), isEmpty);
    expect([
      for (final d in workoutDays) layout[d]!.workoutType,
    ], step.workoutTypes);
  });

  test('giorni preferiti insufficienti: aggiunge i mancanti; troppi: '
      'sceglie i più distanziati', () {
    final step = TrainingPath.step(3); // 3 allenamenti
    final few = TrainingPath.layout(step, {2});
    expect(
      few.values.where((d) => d.kind == TrainingDayKind.workout),
      hasLength(3),
    );
    expect(few[2]!.kind, TrainingDayKind.workout);

    final many = TrainingPath.layout(TrainingPath.step(1), {1, 2, 3, 4, 5});
    final days = [
      for (final e in many.entries)
        if (e.value.kind == TrainingDayKind.workout) e.key,
    ];
    expect(days, hasLength(2));
    expect(days.last - days.first, greaterThanOrEqualTo(2));
  });

  group('consiglio sullo step', () {
    final step2 = TrainingPath.step(2);

    test('troppo presto: si continua', () {
      final advice = TrainingPath.evaluate(
        step: step2,
        weeks: const [(planned: 5, done: 5)],
      );
      expect(advice.kind, StepAdviceKind.keepGoing);
      expect(advice.fullWeeks, 1);
    });

    test('due settimane all\'80% o più: pronto a salire', () {
      final advice = TrainingPath.evaluate(
        step: step2,
        weeks: const [(planned: 5, done: 4), (planned: 5, done: 5)],
      );
      expect(advice.kind, StepAdviceKind.readyToAdvance);
      expect(advice.recentCompletion, closeTo(0.9, 0.001));
    });

    test('contano solo le ultime due settimane', () {
      final advice = TrainingPath.evaluate(
        step: step2,
        weeks: const [
          (planned: 5, done: 5),
          (planned: 5, done: 5),
          (planned: 5, done: 2),
        ],
      );
      expect(advice.kind, StepAdviceKind.keepGoing);
    });

    test('settimane dure: consiglia di scendere, mai sotto lo step 1', () {
      const hard = [(planned: 5, done: 1), (planned: 5, done: 1)];
      expect(
        TrainingPath.evaluate(step: step2, weeks: hard).kind,
        StepAdviceKind.considerEasier,
      );
      expect(
        TrainingPath.evaluate(step: TrainingPath.step(1), weeks: hard).kind,
        StepAdviceKind.keepGoing,
      );
    });

    test('ultimo step: non propone di salire; settimane vuote ignorate', () {
      final last = TrainingPath.steps.last;
      expect(
        TrainingPath.evaluate(
          step: last,
          weeks: const [(planned: 6, done: 6), (planned: 6, done: 6)],
        ).kind,
        StepAdviceKind.keepGoing,
      );
      expect(
        TrainingPath.evaluate(
          step: step2,
          weeks: const [(planned: 0, done: 0), (planned: 5, done: 5)],
        ).fullWeeks,
        1,
      );
    });
  });
}
