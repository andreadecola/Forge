/// Protocolli di digiuno intermittente proposti da Forge.
///
/// Le ore indicano la finestra di digiuno; il resto della giornata è la
/// finestra in cui si mangia. `custom` lascia scegliere la durata.
enum FastingProtocol {
  p12_12('12_12', '12:12', 12, 'Per iniziare'),
  p14_10('14_10', '14:10', 14, 'Passo successivo'),
  p16_8('16_8', '16:8', 16, 'Il più diffuso'),
  p18_6('18_6', '18:6', 18, 'Più impegnativo'),
  p20_4('20_4', '20:4', 20, 'Avanzato'),
  omad('OMAD', 'Un pasto al giorno', 23, 'Avanzato'),
  custom('CUSTOM', 'Personalizzato', null, 'Scegli tu le ore');

  const FastingProtocol(this.code, this.label, this.fastingHours, this.hint);

  final String code;
  final String label;

  /// `null` solo per [custom].
  final int? fastingHours;
  final String hint;

  static FastingProtocol fromCode(String code) => FastingProtocol.values
      .firstWhere((p) => p.code == code, orElse: () => FastingProtocol.custom);
}

/// Un digiuno: in corso finché [endedAt] è `null`.
class FastingSession {
  const FastingSession({
    this.id,
    required this.profileId,
    required this.startedAt,
    required this.targetMinutes,
    required this.protocol,
    this.endedAt,
    this.notes,
  });

  /// Limite di durata accettato (7 giorni): oltre è quasi certamente un
  /// errore di inserimento.
  static const int maxTargetMinutes = 7 * 24 * 60;

  /// Oltre questa durata Forge mostra un avviso morbido.
  static const int longFastWarningMinutes = 24 * 60;

  final int? id;
  final int profileId;
  final DateTime startedAt;
  final int targetMinutes;
  final FastingProtocol protocol;
  final DateTime? endedAt;
  final String? notes;

  bool get isActive => endedAt == null;

  DateTime get targetEndAt => startedAt.add(Duration(minutes: targetMinutes));

  /// Durata effettiva (fino ad ora se ancora in corso).
  Duration elapsed(DateTime now) {
    final end = endedAt ?? now;
    final value = end.difference(startedAt);
    return value.isNegative ? Duration.zero : value;
  }

  /// Obiettivo raggiunto (per un digiuno concluso, o in corso oltre l'ora).
  bool reachedTarget(DateTime now) => elapsed(now).inMinutes >= targetMinutes;

  /// Avanzamento 0..1 rispetto all'obiettivo.
  double progress(DateTime now) {
    if (targetMinutes <= 0) return 0;
    final value = elapsed(now).inSeconds / (targetMinutes * 60);
    return value.clamp(0.0, 1.0);
  }

  FastingSession copyWith({
    DateTime? startedAt,
    int? targetMinutes,
    FastingProtocol? protocol,
    DateTime? Function()? endedAt,
    String? Function()? notes,
  }) {
    return FastingSession(
      id: id,
      profileId: profileId,
      startedAt: startedAt ?? this.startedAt,
      targetMinutes: targetMinutes ?? this.targetMinutes,
      protocol: protocol ?? this.protocol,
      endedAt: endedAt == null ? this.endedAt : endedAt(),
      notes: notes == null ? this.notes : notes(),
    );
  }

  /// Regole comuni a inserimento, modifica e ripristino da backup.
  /// Restituisce il messaggio d'errore, oppure `null` se valido.
  static String? validate({
    required DateTime startedAt,
    required int targetMinutes,
    DateTime? endedAt,
    required DateTime now,
  }) {
    if (targetMinutes < 60) {
      return 'La durata del digiuno deve essere di almeno 1 ora.';
    }
    if (targetMinutes > maxTargetMinutes) {
      return 'La durata del digiuno non può superare 7 giorni.';
    }
    if (startedAt.isAfter(now.add(const Duration(minutes: 1)))) {
      return 'L\'inizio del digiuno non può essere nel futuro.';
    }
    if (endedAt != null) {
      if (endedAt.isBefore(startedAt)) {
        return 'La fine non può precedere l\'inizio.';
      }
      if (endedAt.isAfter(now.add(const Duration(minutes: 1)))) {
        return 'La fine del digiuno non può essere nel futuro.';
      }
    }
    return null;
  }
}
