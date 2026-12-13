import '../entities/workout_enums.dart';

/// Uno step del percorso: quanto ci si allena in una settimana tipo.
/// Si sale di step quando le settimane vengono completate con costanza.
class TrainingStep {
  const TrainingStep({
    required this.number,
    required this.name,
    required this.summary,
    required this.workoutTypes,
    required this.workoutMinutes,
    required this.levels,
    required this.walksPerWeek,
    required this.walkMinutes,
    this.minWeeks = 2,
  });

  final int number;
  final String name;
  final String summary;

  /// Un allenamento per elemento, nell'ordine della settimana. Tipi uguali
  /// condividono la stessa scheda.
  final List<WorkoutType> workoutTypes;
  final int workoutMinutes;
  final Set<int> levels;
  final int walksPerWeek;
  final int walkMinutes;

  /// Settimane intere minime prima di poter salire.
  final int minWeeks;

  int get workoutsPerWeek => workoutTypes.length;
  int get activeDays => workoutsPerWeek + walksPerWeek;
  int get restDays => DateTime.daysPerWeek - activeDays;
  List<WorkoutType> get distinctTypes => workoutTypes.toSet().toList();
}

/// Cosa c'è in un giorno della settimana tipo.
enum TrainingDayKind { workout, walk, rest }

class TrainingDay {
  const TrainingDay(this.kind, {this.workoutType});

  final TrainingDayKind kind;
  final WorkoutType? workoutType;
}

/// Consiglio sullo step, calcolato sulle settimane intere già passate.
enum StepAdviceKind {
  /// Troppo presto per giudicare, o andamento nella media: si continua.
  keepGoing,

  /// Settimane completate con costanza: si può salire.
  readyToAdvance,

  /// Molte attività non fatte: meglio uno step più leggero.
  considerEasier,
}

class StepAdvice {
  const StepAdvice({
    required this.kind,
    required this.fullWeeks,
    required this.recentCompletion,
  });

  final StepAdviceKind kind;

  /// Settimane intere trascorse nello step (con almeno un'attività).
  final int fullWeeks;

  /// Quota di attività fatte nelle ultime 2 settimane (0–1), `null` se
  /// non ci sono ancora settimane intere.
  final double? recentCompletion;
}

/// Bilancio di una settimana: attività previste e fatte.
typedef WeekOutcome = ({int planned, int done});

abstract final class TrainingPath {
  /// Soglia per salire: almeno l'80% delle attività fatte.
  static const advanceThreshold = 0.8;

  /// Sotto il 40% per due settimane si consiglia di scendere.
  static const easierThreshold = 0.4;

  static const steps = <TrainingStep>[
    TrainingStep(
      number: 1,
      name: 'Partenza',
      summary: 'Si prende l\'abitudine: due allenamenti brevi e due camminate.',
      workoutTypes: [WorkoutType.fullBody, WorkoutType.fullBody],
      workoutMinutes: 20,
      levels: {1},
      walksPerWeek: 2,
      walkMinutes: 20,
    ),
    TrainingStep(
      number: 2,
      name: 'Ritmo',
      summary: 'Tre allenamenti e camminate un po\' più lunghe.',
      workoutTypes: [
        WorkoutType.fullBody,
        WorkoutType.mobility,
        WorkoutType.fullBody,
      ],
      workoutMinutes: 25,
      levels: {1, 2},
      walksPerWeek: 2,
      walkMinutes: 30,
    ),
    TrainingStep(
      number: 3,
      name: 'Costanza',
      summary: 'Gambe e parte alta in giorni diversi, tre camminate.',
      workoutTypes: [
        WorkoutType.lowerBody,
        WorkoutType.upperBody,
        WorkoutType.fullBody,
      ],
      workoutMinutes: 30,
      levels: {2},
      walksPerWeek: 3,
      walkMinutes: 30,
    ),
    TrainingStep(
      number: 4,
      name: 'Forza',
      summary: 'Allenamenti più lunghi e impegnativi, camminate da 40 minuti.',
      workoutTypes: [
        WorkoutType.lowerBody,
        WorkoutType.upperBody,
        WorkoutType.fullBody,
      ],
      workoutMinutes: 35,
      levels: {2, 3},
      walksPerWeek: 3,
      walkMinutes: 40,
    ),
    TrainingStep(
      number: 5,
      name: 'Avanzato',
      summary: 'Quattro allenamenti con una seduta cardio e due camminate.',
      workoutTypes: [
        WorkoutType.lowerBody,
        WorkoutType.upperBody,
        WorkoutType.cardio,
        WorkoutType.fullBody,
      ],
      workoutMinutes: 40,
      levels: {3},
      walksPerWeek: 2,
      walkMinutes: 45,
    ),
  ];

  static TrainingStep step(int number) =>
      steps[(number.clamp(1, steps.length)) - 1];

  /// Settimana tipo dello step: allenamenti nei giorni preferiti (1 = lunedì),
  /// camminate distribuite negli altri giorni, il resto riposo.
  static Map<int, TrainingDay> layout(
    TrainingStep step,
    Set<int> preferredDays,
  ) {
    final allDays = [for (var d = 1; d <= 7; d++) d];
    final preferred = allDays.where(preferredDays.contains).toList();
    List<int> workoutDays;
    if (preferred.length >= step.workoutsPerWeek) {
      workoutDays = _spread(preferred, step.workoutsPerWeek);
    } else {
      final extra = _spread(
        allDays.where((d) => !preferred.contains(d)).toList(),
        step.workoutsPerWeek - preferred.length,
      );
      workoutDays = [...preferred, ...extra]..sort();
    }
    final others = allDays.where((d) => !workoutDays.contains(d)).toList();
    final walkDays = _spread(others, step.walksPerWeek);

    final result = <int, TrainingDay>{};
    var w = 0;
    for (final d in allDays) {
      if (workoutDays.contains(d)) {
        result[d] = TrainingDay(
          TrainingDayKind.workout,
          workoutType: step.workoutTypes[w++],
        );
      } else if (walkDays.contains(d)) {
        result[d] = const TrainingDay(TrainingDayKind.walk);
      } else {
        result[d] = const TrainingDay(TrainingDayKind.rest);
      }
    }
    return result;
  }

  /// [count] elementi di [items] distribuiti il più possibile a distanza.
  static List<int> _spread(List<int> items, int count) {
    if (count <= 0 || items.isEmpty) return const [];
    if (count >= items.length) return List.of(items);
    return [
      for (var i = 0; i < count; i++)
        items[((i * items.length) / count + items.length / count / 2)
            .floor()
            .clamp(0, items.length - 1)],
    ];
  }

  /// [weeks]: settimane intere dello step, dalla più vecchia alla più recente.
  static StepAdvice evaluate({
    required TrainingStep step,
    required List<WeekOutcome> weeks,
  }) {
    final counted = weeks.where((w) => w.planned > 0).toList();
    if (counted.isEmpty) {
      return const StepAdvice(
        kind: StepAdviceKind.keepGoing,
        fullWeeks: 0,
        recentCompletion: null,
      );
    }
    final recent = counted.length >= 2
        ? counted.sublist(counted.length - 2)
        : counted;
    final planned = recent.fold<int>(0, (s, w) => s + w.planned);
    final done = recent.fold<int>(0, (s, w) => s + w.done);
    final rate = done / planned;

    var kind = StepAdviceKind.keepGoing;
    if (counted.length >= step.minWeeks &&
        rate >= advanceThreshold &&
        step.number < steps.length) {
      kind = StepAdviceKind.readyToAdvance;
    } else if (counted.length >= 2 &&
        rate < easierThreshold &&
        step.number > 1) {
      kind = StepAdviceKind.considerEasier;
    }
    return StepAdvice(
      kind: kind,
      fullWeeks: counted.length,
      recentCompletion: rate,
    );
  }
}
