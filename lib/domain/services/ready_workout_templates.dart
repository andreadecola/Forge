import '../entities/workout_enums.dart';

/// Attrezzatura richiesta da una scheda pronta, per filtrare l'elenco.
enum ReadyWorkoutEquipment {
  none('Senza attrezzi'),
  band('Elastico'),
  dumbbell('Manubri');

  const ReadyWorkoutEquipment(this.label);

  final String label;
}

/// Una riga di scheda pronta: esercizio del catalogo per codice stabile.
/// Serve sempre [repetitions] oppure [durationSeconds].
class ReadyWorkoutItem {
  const ReadyWorkoutItem(
    this.exerciseCode, {
    this.sets = 1,
    this.repetitions,
    this.durationSeconds,
    this.restSeconds = 30,
  }) : assert(repetitions != null || durationSeconds != null);

  final String exerciseCode;
  final int sets;
  final int? repetitions;
  final int? durationSeconds;
  final int restSeconds;

  /// Stima: ~4 secondi a ripetizione.
  int get estimatedSeconds =>
      sets * ((durationSeconds ?? (repetitions! * 4)) + restSeconds);
}

class ReadyWorkoutTemplate {
  const ReadyWorkoutTemplate({
    required this.code,
    required this.name,
    required this.description,
    required this.type,
    required this.level,
    required this.equipment,
    required this.goal,
    required this.items,
  });

  final String code;
  final String name;
  final String description;
  final WorkoutType type;
  final int level;
  final ReadyWorkoutEquipment equipment;

  /// Etichetta breve: "Mobilità", "Forza", "Cardio"...
  final String goal;
  final List<ReadyWorkoutItem> items;

  /// Minuti stimati, comprese le transizioni tra esercizi.
  int get estimatedMinutes {
    final seconds = items.fold<int>(
      0,
      (sum, item) => sum + item.estimatedSeconds + 20,
    );
    return (seconds / 60).ceil();
  }
}

/// Schede pronte costruite sul catalogo esercizi v1: esercizi a basso
/// impatto, da casa, con sedia/muro ed eventualmente elastico o manubri.
abstract final class ReadyWorkoutTemplates {
  static const all = <ReadyWorkoutTemplate>[
    ReadyWorkoutTemplate(
      code: 'RISVEGLIO',
      name: 'Risveglio dolce',
      description:
          'Mobilità da seduti per sciogliere collo, spalle e caviglie. '
          'Ideale al mattino o nei giorni di riposo.',
      type: WorkoutType.mobility,
      level: 1,
      equipment: ReadyWorkoutEquipment.none,
      goal: 'Mobilità',
      items: [
        ReadyWorkoutItem('MOB-001', durationSeconds: 60, restSeconds: 15),
        ReadyWorkoutItem('MOB-011', durationSeconds: 30, restSeconds: 15),
        ReadyWorkoutItem('MOB-007', repetitions: 10, restSeconds: 15),
        ReadyWorkoutItem('MOB-008', repetitions: 10, restSeconds: 15),
        ReadyWorkoutItem('MOB-009', sets: 2, repetitions: 6, restSeconds: 15),
        ReadyWorkoutItem('MOB-003', repetitions: 10, restSeconds: 15),
        ReadyWorkoutItem('MOB-004', repetitions: 12, restSeconds: 15),
        ReadyWorkoutItem('MOB-002', durationSeconds: 45, restSeconds: 15),
        ReadyWorkoutItem('STR-014', durationSeconds: 60, restSeconds: 0),
      ],
    ),
    ReadyWorkoutTemplate(
      code: 'TB_PRINCIPIANTE',
      name: 'Total body principiante',
      description:
          'Il primo allenamento completo: gambe, spinta, spalle e core con '
          'sedia e muro come appoggio.',
      type: WorkoutType.fullBody,
      level: 1,
      equipment: ReadyWorkoutEquipment.none,
      goal: 'Forza',
      items: [
        ReadyWorkoutItem('MOB-015', durationSeconds: 45),
        ReadyWorkoutItem('MOB-007', repetitions: 10),
        ReadyWorkoutItem('LEG-001', sets: 2, repetitions: 8, restSeconds: 60),
        ReadyWorkoutItem('PUSH-001', sets: 2, repetitions: 10, restSeconds: 60),
        ReadyWorkoutItem('LEG-014', sets: 2, repetitions: 10, restSeconds: 45),
        ReadyWorkoutItem('SHO-001', sets: 2, repetitions: 10, restSeconds: 45),
        ReadyWorkoutItem('LEG-012', sets: 2, repetitions: 12, restSeconds: 45),
        ReadyWorkoutItem('CORE-005', sets: 2, durationSeconds: 20),
        ReadyWorkoutItem('STR-001', durationSeconds: 30, restSeconds: 10),
        ReadyWorkoutItem('STR-002', durationSeconds: 30, restSeconds: 0),
      ],
    ),
    ReadyWorkoutTemplate(
      code: 'TB_CORPO_LIBERO',
      name: 'Total body a corpo libero',
      description:
          'Un passo avanti senza attrezzi: squat alla sedia, piegamenti '
          'inclinati, hip hinge e plank su supporto.',
      type: WorkoutType.fullBody,
      level: 2,
      equipment: ReadyWorkoutEquipment.none,
      goal: 'Forza',
      items: [
        ReadyWorkoutItem('CARD-003', durationSeconds: 60),
        ReadyWorkoutItem('MOB-013', repetitions: 8),
        ReadyWorkoutItem('LEG-004', sets: 3, repetitions: 10, restSeconds: 60),
        ReadyWorkoutItem('PUSH-002', sets: 3, repetitions: 10, restSeconds: 60),
        ReadyWorkoutItem('LEG-009', sets: 3, repetitions: 10, restSeconds: 45),
        ReadyWorkoutItem('SHO-003', sets: 2, repetitions: 10, restSeconds: 45),
        ReadyWorkoutItem('LEG-013', sets: 2, repetitions: 15, restSeconds: 45),
        ReadyWorkoutItem('CORE-006', sets: 3, durationSeconds: 20),
        ReadyWorkoutItem('BAL-004', sets: 2, durationSeconds: 20),
        ReadyWorkoutItem('STR-005', durationSeconds: 30, restSeconds: 10),
        ReadyWorkoutItem('STR-006', durationSeconds: 30, restSeconds: 0),
      ],
    ),
    ReadyWorkoutTemplate(
      code: 'TB_ELASTICO',
      name: 'Total body con elastico',
      description:
          'Tutto il corpo con un solo elastico: tirate, spinte, glutei e '
          'stabilità del tronco.',
      type: WorkoutType.fullBody,
      level: 2,
      equipment: ReadyWorkoutEquipment.band,
      goal: 'Forza',
      items: [
        ReadyWorkoutItem('MOB-007', repetitions: 10),
        ReadyWorkoutItem('BACK-001', repetitions: 12),
        ReadyWorkoutItem('BACK-003', sets: 3, repetitions: 12, restSeconds: 60),
        ReadyWorkoutItem('PUSH-006', sets: 3, repetitions: 12, restSeconds: 60),
        ReadyWorkoutItem('LEG-015', sets: 3, repetitions: 12, restSeconds: 45),
        ReadyWorkoutItem('BACK-007', sets: 2, repetitions: 12, restSeconds: 45),
        ReadyWorkoutItem('LEG-017', sets: 2, repetitions: 12, restSeconds: 45),
        ReadyWorkoutItem('CORE-004', sets: 3, repetitions: 10, restSeconds: 45),
        ReadyWorkoutItem('SHO-008', sets: 2, repetitions: 12, restSeconds: 45),
        ReadyWorkoutItem('STR-004', durationSeconds: 30, restSeconds: 0),
      ],
    ),
    ReadyWorkoutTemplate(
      code: 'TB_MANUBRI',
      name: 'Total body con manubri',
      description:
          'Goblet squat, stacco rumeno, rematore e spinte con manubri '
          'leggeri. Scegli un peso che ti lasci 2–3 ripetizioni di margine.',
      type: WorkoutType.fullBody,
      level: 3,
      equipment: ReadyWorkoutEquipment.dumbbell,
      goal: 'Forza',
      items: [
        ReadyWorkoutItem('CARD-004', durationSeconds: 60),
        ReadyWorkoutItem('MOB-013', repetitions: 8),
        ReadyWorkoutItem('LEG-007', sets: 3, repetitions: 10, restSeconds: 75),
        ReadyWorkoutItem('BACK-006', sets: 3, repetitions: 10, restSeconds: 75),
        ReadyWorkoutItem('LEG-010', sets: 3, repetitions: 10, restSeconds: 75),
        ReadyWorkoutItem('PUSH-008', sets: 3, repetitions: 10, restSeconds: 60),
        ReadyWorkoutItem('SHO-002', sets: 2, repetitions: 10, restSeconds: 60),
        ReadyWorkoutItem('ARM-004', sets: 2, repetitions: 12, restSeconds: 45),
        ReadyWorkoutItem('CORE-011', sets: 3, durationSeconds: 20),
        ReadyWorkoutItem('STR-002', durationSeconds: 30, restSeconds: 10),
        ReadyWorkoutItem('STR-006', durationSeconds: 30, restSeconds: 0),
      ],
    ),
    ReadyWorkoutTemplate(
      code: 'GAMBE_GLUTEI',
      name: 'Gambe e glutei',
      description:
          'Squat alla sedia, hip hinge, estensioni e abduzioni d\'anca, '
          'polpacci ed equilibrio su una gamba con appoggio.',
      type: WorkoutType.lowerBody,
      level: 2,
      equipment: ReadyWorkoutEquipment.none,
      goal: 'Forza',
      items: [
        ReadyWorkoutItem('MOB-015', durationSeconds: 45),
        ReadyWorkoutItem('MOB-014', repetitions: 10),
        ReadyWorkoutItem('LEG-004', sets: 3, repetitions: 12, restSeconds: 60),
        ReadyWorkoutItem('LEG-009', sets: 3, repetitions: 12, restSeconds: 60),
        ReadyWorkoutItem('LEG-016', sets: 3, repetitions: 10, restSeconds: 45),
        ReadyWorkoutItem('LEG-014', sets: 3, repetitions: 10, restSeconds: 45),
        ReadyWorkoutItem('LEG-013', sets: 3, repetitions: 15, restSeconds: 45),
        ReadyWorkoutItem('BAL-006', sets: 2, durationSeconds: 15),
        ReadyWorkoutItem('STR-005', durationSeconds: 30, restSeconds: 10),
        ReadyWorkoutItem('STR-007', durationSeconds: 30, restSeconds: 0),
      ],
    ),
    ReadyWorkoutTemplate(
      code: 'PARTE_ALTA',
      name: 'Parte alta con manubri',
      description:
          'Spalle, schiena, petto e braccia con manubri leggeri, da seduti '
          'o con appoggio.',
      type: WorkoutType.upperBody,
      level: 2,
      equipment: ReadyWorkoutEquipment.dumbbell,
      goal: 'Forza',
      items: [
        ReadyWorkoutItem('MOB-007', repetitions: 10),
        ReadyWorkoutItem('MOB-008', repetitions: 10),
        ReadyWorkoutItem('SHO-002', sets: 3, repetitions: 10, restSeconds: 60),
        ReadyWorkoutItem('BACK-004', sets: 3, repetitions: 10, restSeconds: 60),
        ReadyWorkoutItem('PUSH-008', sets: 3, repetitions: 10, restSeconds: 60),
        ReadyWorkoutItem('SHO-006', sets: 2, repetitions: 12, restSeconds: 45),
        ReadyWorkoutItem('ARM-003', sets: 2, repetitions: 12, restSeconds: 45),
        ReadyWorkoutItem('ARM-006', sets: 2, repetitions: 12, restSeconds: 45),
        ReadyWorkoutItem('STR-002', durationSeconds: 30, restSeconds: 10),
        ReadyWorkoutItem('STR-003', durationSeconds: 30, restSeconds: 0),
      ],
    ),
    ReadyWorkoutTemplate(
      code: 'CARDIO_SOFT',
      name: 'Cardio a basso impatto',
      description:
          'Marcia, step touch e camminata a intervalli in casa: si suda '
          'senza salti.',
      type: WorkoutType.cardio,
      level: 2,
      equipment: ReadyWorkoutEquipment.none,
      goal: 'Cardio',
      items: [
        ReadyWorkoutItem('CARD-003', durationSeconds: 120, restSeconds: 30),
        ReadyWorkoutItem('CARD-004', sets: 3, durationSeconds: 60),
        ReadyWorkoutItem('CARD-005', durationSeconds: 300, restSeconds: 60),
        ReadyWorkoutItem('CARD-007', sets: 2, durationSeconds: 120),
        ReadyWorkoutItem('CARD-003', durationSeconds: 60, restSeconds: 15),
        ReadyWorkoutItem('STR-001', durationSeconds: 30, restSeconds: 10),
        ReadyWorkoutItem('STR-014', durationSeconds: 60, restSeconds: 0),
      ],
    ),
    ReadyWorkoutTemplate(
      code: 'CORE_EQUILIBRIO',
      name: 'Core ed equilibrio',
      description:
          'Addome, schiena ed equilibrio con sedia e muro: utile anche per '
          'la postura e per prevenire le cadute.',
      type: WorkoutType.fullBody,
      level: 2,
      equipment: ReadyWorkoutEquipment.none,
      goal: 'Stabilità',
      items: [
        ReadyWorkoutItem('MOB-001', durationSeconds: 60, restSeconds: 15),
        ReadyWorkoutItem('CORE-001', sets: 3, durationSeconds: 10),
        ReadyWorkoutItem('CORE-002', sets: 2, repetitions: 10),
        ReadyWorkoutItem('CORE-005', sets: 3, durationSeconds: 20),
        ReadyWorkoutItem('CORE-006', sets: 2, durationSeconds: 20),
        ReadyWorkoutItem('BAL-002', sets: 2, repetitions: 10),
        ReadyWorkoutItem('BAL-004', sets: 3, durationSeconds: 20),
        ReadyWorkoutItem('BAL-003', durationSeconds: 30),
        ReadyWorkoutItem('STR-011', durationSeconds: 30, restSeconds: 0),
      ],
    ),
    ReadyWorkoutTemplate(
      code: 'STRETCH_SERA',
      name: 'Stretching serale',
      description:
          'Allungamento lento di tutto il corpo e respirazione: per chiudere '
          'la giornata o dopo una camminata.',
      type: WorkoutType.recovery,
      level: 1,
      equipment: ReadyWorkoutEquipment.none,
      goal: 'Recupero',
      items: [
        ReadyWorkoutItem('STR-014', durationSeconds: 60, restSeconds: 10),
        ReadyWorkoutItem(
          'STR-011',
          sets: 2,
          durationSeconds: 30,
          restSeconds: 10,
        ),
        ReadyWorkoutItem('STR-010', durationSeconds: 30, restSeconds: 10),
        ReadyWorkoutItem(
          'STR-009',
          sets: 2,
          durationSeconds: 30,
          restSeconds: 10,
        ),
        ReadyWorkoutItem('STR-002', durationSeconds: 30, restSeconds: 10),
        ReadyWorkoutItem('STR-004', durationSeconds: 30, restSeconds: 10),
        ReadyWorkoutItem(
          'STR-006',
          sets: 2,
          durationSeconds: 30,
          restSeconds: 10,
        ),
        ReadyWorkoutItem('STR-001', durationSeconds: 30, restSeconds: 10),
        ReadyWorkoutItem('STR-008', durationSeconds: 30, restSeconds: 10),
        ReadyWorkoutItem('MOB-001', durationSeconds: 60, restSeconds: 0),
      ],
    ),
  ];

  static ReadyWorkoutTemplate? byCode(String code) {
    for (final t in all) {
      if (t.code == code) return t;
    }
    return null;
  }
}
