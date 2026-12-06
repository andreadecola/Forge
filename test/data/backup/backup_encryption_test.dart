import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge/data/backup/backup_encryption.dart';
import 'package:forge/data/backup/backup_file_reader.dart';
import 'package:forge/data/backup/backup_read_result.dart';
import 'package:forge/data/backup/backup_restore_result.dart';
import 'package:forge/data/backup/backup_restore_service.dart';
import 'package:forge/data/backup/import_external_backup.dart';

// Iterazioni ridotte: la sicurezza del KDF non è l'oggetto di questi test.
const _fast = BackupEncryption(iterations: 1000);

class _Reader implements BackupFileReader {
  _Reader(this.content);
  final String content;

  @override
  Future<BackupReadResult> pickAndReadBackup() async =>
      BackupReadResult.success(content);
}

class _RecordingRestore implements BackupRestoreService {
  String? received;

  @override
  Future<BackupRestoreResult> restore(String content) async {
    received = content;
    return BackupRestoreResult.cancelled();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const plain = '{"metadata":{"app":"forge"},"peso":"151,0 kg"}';

  test('cifra e decifra con la stessa password', () async {
    final encrypted = await _fast.encrypt(plain, 'password-lunga');
    expect(BackupEncryption.isEncrypted(encrypted), isTrue);
    expect(await _fast.decrypt(encrypted, 'password-lunga'), plain);
  });

  test('i dati personali non compaiono in chiaro nel file cifrato', () async {
    final encrypted = await _fast.encrypt(plain, 'password-lunga');
    expect(encrypted, isNot(contains('151')));
    expect(encrypted, isNot(contains('metadata')));
    final envelope = jsonDecode(encrypted) as Map<String, dynamic>;
    expect(envelope['format'], BackupEncryption.formatId);
    expect(envelope['iterations'], 1000);
  });

  test('due cifrature dello stesso testo sono diverse (sale e nonce)', () async {
    final a = await _fast.encrypt(plain, 'password-lunga');
    final b = await _fast.encrypt(plain, 'password-lunga');
    expect(a, isNot(b));
  });

  test('password errata: errore dedicato, nessun contenuto', () async {
    final encrypted = await _fast.encrypt(plain, 'password-lunga');
    await expectLater(
      _fast.decrypt(encrypted, 'password-sbagliata'),
      throwsA(isA<BackupWrongPasswordException>()),
    );
  });

  test('contenuto alterato: rifiutato come password errata', () async {
    final encrypted = await _fast.encrypt(plain, 'password-lunga');
    final envelope = jsonDecode(encrypted) as Map<String, dynamic>;
    final bytes = base64Decode(envelope['ciphertext'] as String);
    bytes[0] ^= 0xff;
    envelope['ciphertext'] = base64Encode(bytes);
    await expectLater(
      _fast.decrypt(jsonEncode(envelope), 'password-lunga'),
      throwsA(isA<BackupWrongPasswordException>()),
    );
  });

  test('un backup JSON normale non è riconosciuto come cifrato', () {
    expect(BackupEncryption.isEncrypted(plain), isFalse);
    expect(BackupEncryption.isEncrypted('non è json'), isFalse);
    expect(BackupEncryption.isEncrypted('[]'), isFalse);
  });

  test('busta danneggiata o non supportata: errore di formato', () async {
    final encrypted = await _fast.encrypt(plain, 'password-lunga');
    final envelope = jsonDecode(encrypted) as Map<String, dynamic>;
    await expectLater(
      _fast.decrypt(
        jsonEncode({...envelope, 'version': 99}),
        'password-lunga',
      ),
      throwsA(isA<BackupEncryptionFormatException>()),
    );
    await expectLater(
      _fast.decrypt(
        jsonEncode({...envelope, 'iterations': 999999999}),
        'password-lunga',
      ),
      throwsA(isA<BackupEncryptionFormatException>()),
    );
    await expectLater(
      _fast.decrypt(
        jsonEncode({...envelope, 'salt': 'non-base64!!'}),
        'password-lunga',
      ),
      throwsA(isA<BackupEncryptionFormatException>()),
    );
  });

  test('password vuota rifiutata in cifratura', () async {
    await expectLater(_fast.encrypt(plain, ''), throwsArgumentError);
  });

  group('ImportExternalBackup con backup cifrato', () {
    late _RecordingRestore restore;

    setUp(() => restore = _RecordingRestore());

    ImportExternalBackup importer(String content) => ImportExternalBackup(
      fileReader: _Reader(content),
      restoreService: restore,
    );

    test('password corretta: al restore arriva il JSON in chiaro', () async {
      final encrypted = await _fast.encrypt(plain, 'password-lunga');
      await importer(encrypted).call(
        requestPassword: () async => 'password-lunga',
        encryption: _fast,
      );
      expect(restore.received, plain);
    });

    test('password errata: fallimento, il restore non parte', () async {
      final encrypted = await _fast.encrypt(plain, 'password-lunga');
      final result = await importer(encrypted).call(
        requestPassword: () async => 'altra-password',
        encryption: _fast,
      );
      expect(result.isFailure, isTrue);
      expect(result.failureReason, BackupRestoreFailureReason.wrongPassword);
      expect(restore.received, isNull);
    });

    test('password annullata: importazione annullata', () async {
      final encrypted = await _fast.encrypt(plain, 'password-lunga');
      final result = await importer(
        encrypted,
      ).call(requestPassword: () async => null, encryption: _fast);
      expect(result.isCancelled, isTrue);
      expect(restore.received, isNull);
    });

    test('senza modo di chiedere la password: password richiesta', () async {
      final encrypted = await _fast.encrypt(plain, 'password-lunga');
      final result = await importer(encrypted).call();
      expect(result.failureReason, BackupRestoreFailureReason.passwordRequired);
      expect(restore.received, isNull);
    });

    test('un backup non cifrato non chiede mai la password', () async {
      var asked = false;
      await importer(plain).call(
        requestPassword: () async {
          asked = true;
          return 'x';
        },
      );
      expect(asked, isFalse);
      expect(restore.received, plain);
    });
  });
}
