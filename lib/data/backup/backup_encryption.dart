import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

/// Password errata o file cifrato alterato: i due casi non sono
/// distinguibili (AES-GCM autentica il contenuto), quindi un solo errore.
class BackupWrongPasswordException implements Exception {
  const BackupWrongPasswordException();

  @override
  String toString() => 'Password errata o backup danneggiato.';
}

/// File cifrato non riconoscibile o con parametri non supportati.
class BackupEncryptionFormatException implements Exception {
  const BackupEncryptionFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Cifratura facoltativa del file di backup con una password scelta
/// dall'utente: PBKDF2-HMAC-SHA256 per derivare la chiave e AES-256-GCM per
/// cifrare e autenticare il JSON. Il risultato resta un file `.json`, ma il
/// contenuto è una busta con le sole informazioni necessarie alla
/// decifratura (sale, nonce, iterazioni); i dati personali non compaiono in
/// chiaro. Un backup non cifrato resta valido e leggibile come prima.
///
/// Le iterazioni sono scritte nella busta: potranno aumentare in futuro senza
/// rendere illeggibili i file già creati.
class BackupEncryption {
  const BackupEncryption({this.iterations = defaultIterations});

  static const int defaultIterations = 120000;
  static const String formatId = 'forge-backup-encrypted';
  static const int _formatVersion = 1;
  static const int _maxIterations = 5000000;

  final int iterations;

  /// `true` se [content] è una busta cifrata di Forge.
  static bool isEncrypted(String content) {
    final trimmed = content.trimLeft();
    if (!trimmed.startsWith('{') || !trimmed.contains(formatId)) return false;
    try {
      final decoded = jsonDecode(content);
      return decoded is Map<String, dynamic> && decoded['format'] == formatId;
    } on FormatException {
      return false;
    }
  }

  Future<String> encrypt(String plaintext, String password) async {
    if (password.isEmpty) {
      throw ArgumentError.value(password, 'password', 'Password vuota.');
    }
    final random = Random.secure();
    final salt = List<int>.generate(16, (_) => random.nextInt(256));
    final key = await _deriveKey(password, salt, iterations);
    final box = await AesGcm.with256bits().encrypt(
      utf8.encode(plaintext),
      secretKey: key,
    );
    return jsonEncode({
      'format': formatId,
      'version': _formatVersion,
      'kdf': 'PBKDF2-HMAC-SHA256',
      'iterations': iterations,
      'cipher': 'AES-256-GCM',
      'salt': base64Encode(salt),
      'nonce': base64Encode(box.nonce),
      'ciphertext': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    });
  }

  Future<String> decrypt(String content, String password) async {
    final Map<String, dynamic> envelope;
    final List<int> salt;
    final List<int> nonce;
    final List<int> cipherText;
    final List<int> mac;
    final int iterations;
    try {
      final decoded = jsonDecode(content);
      if (decoded is! Map<String, dynamic> || decoded['format'] != formatId) {
        throw const BackupEncryptionFormatException(
          'File non riconosciuto come backup cifrato Forge.',
        );
      }
      envelope = decoded;
      if (envelope['version'] != _formatVersion ||
          envelope['kdf'] != 'PBKDF2-HMAC-SHA256' ||
          envelope['cipher'] != 'AES-256-GCM') {
        throw const BackupEncryptionFormatException(
          'Versione di cifratura non supportata da questa app.',
        );
      }
      final rawIterations = envelope['iterations'];
      if (rawIterations is! int ||
          rawIterations <= 0 ||
          rawIterations > _maxIterations) {
        throw const BackupEncryptionFormatException(
          'Parametri di cifratura non validi.',
        );
      }
      iterations = rawIterations;
      salt = base64Decode(envelope['salt'] as String);
      nonce = base64Decode(envelope['nonce'] as String);
      cipherText = base64Decode(envelope['ciphertext'] as String);
      mac = base64Decode(envelope['mac'] as String);
    } on BackupEncryptionFormatException {
      rethrow;
    } on Object {
      throw const BackupEncryptionFormatException(
        'Il file di backup cifrato è danneggiato.',
      );
    }

    final key = await _deriveKey(password, salt, iterations);
    try {
      final clear = await AesGcm.with256bits().decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
        secretKey: key,
      );
      return utf8.decode(clear);
    } on SecretBoxAuthenticationError {
      throw const BackupWrongPasswordException();
    } on FormatException {
      throw const BackupWrongPasswordException();
    }
  }

  static Future<SecretKey> _deriveKey(
    String password,
    List<int> salt,
    int iterations,
  ) {
    return Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    ).deriveKeyFromPassword(password: password, nonce: salt);
  }
}
