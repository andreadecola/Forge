import '../backup_date_codec.dart';
import '../backup_json_helpers.dart';

/// Riga di `digiuni`. Estensione opzionale del formato v1: i backup
/// precedenti, senza `fastingSessions`, restano validi e importabili.
class BackupFastingSession {
  const BackupFastingSession({
    required this.localId,
    required this.profileLocalId,
    required this.startedAt,
    required this.targetMinutes,
    required this.endedAt,
    required this.protocol,
    required this.notes,
  });

  final int localId;
  final int profileLocalId;
  final DateTime startedAt;
  final int targetMinutes;
  final DateTime? endedAt;
  final String protocol;
  final String? notes;

  Map<String, dynamic> toJson() => {
    'localId': localId,
    'profileLocalId': profileLocalId,
    'startedAt': BackupDateCodec.encodeTimestamp(startedAt),
    'targetMinutes': targetMinutes,
    'endedAt': endedAt == null
        ? null
        : BackupDateCodec.encodeTimestamp(endedAt!),
    'protocol': protocol,
    'notes': notes,
  };

  static BackupFastingSession fromJson(Map<String, dynamic> json, String path) {
    final endedAt = optionalString(json, 'endedAt', path);
    return BackupFastingSession(
      localId: requireInt(json, 'localId', path),
      profileLocalId: requireInt(json, 'profileLocalId', path),
      startedAt: BackupDateCodec.decodeTimestamp(
        requireString(json, 'startedAt', path),
      ),
      targetMinutes: requireInt(json, 'targetMinutes', path),
      endedAt: endedAt == null
          ? null
          : BackupDateCodec.decodeTimestamp(endedAt),
      protocol: requireString(json, 'protocol', path),
      notes: optionalString(json, 'notes', path),
    );
  }
}
