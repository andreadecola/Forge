import 'backup_encryption.dart';
import 'backup_file_reader.dart';
import 'backup_restore_result.dart';
import 'backup_restore_service.dart';

/// Orchestratore applicativo simmetrico a [CreateExternalBackup]
/// (Backup.3): `pickAndReadBackup() → restore(content)`. Nessuna logica
/// propria oltre alla composizione (Backup.4, sezione 16 applicato al
/// percorso di import).
class ImportExternalBackup {
  const ImportExternalBackup({
    required this.fileReader,
    required this.restoreService,
  });

  final BackupFileReader fileReader;
  final BackupRestoreService restoreService;

  /// [requestPassword] viene chiamata solo se il file è cifrato e restituisce
  /// la password scelta dall'utente (`null` = annullato). I backup non
  /// cifrati non la usano mai.
  Future<BackupRestoreResult> call({
    Future<String?> Function()? requestPassword,
    BackupEncryption encryption = const BackupEncryption(),
  }) async {
    final readResult = await fileReader.pickAndReadBackup();
    if (readResult.isCancelled) {
      return BackupRestoreResult.cancelled();
    }
    if (readResult.isFailure) {
      return BackupRestoreResult.failure(
        BackupRestoreFailureReason.readFailure,
        readResult.errorMessage!,
      );
    }
    var content = readResult.content!;
    if (BackupEncryption.isEncrypted(content)) {
      final password = requestPassword == null ? null : await requestPassword();
      if (password == null) {
        return requestPassword == null
            ? BackupRestoreResult.failure(
                BackupRestoreFailureReason.passwordRequired,
                'Il backup è protetto da password.',
              )
            : BackupRestoreResult.cancelled();
      }
      try {
        content = await encryption.decrypt(content, password);
      } on BackupWrongPasswordException {
        return BackupRestoreResult.failure(
          BackupRestoreFailureReason.wrongPassword,
          'Password errata o backup danneggiato.',
        );
      } on BackupEncryptionFormatException catch (e) {
        return BackupRestoreResult.failure(
          BackupRestoreFailureReason.invalidBackup,
          e.message,
        );
      }
    }
    return restoreService.restore(content);
  }
}
