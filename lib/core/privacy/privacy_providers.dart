import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

import '../../data/database/daos/app_settings_dao.dart';
import '../../data/database/database_provider.dart';

/// Chiavi delle preferenze di privacy, salvate in `app_settings`.
///
/// Sono preferenze **del dispositivo**: non fanno parte del backup JSON e il
/// ripristino di un backup non le modifica (così un backup importato non può
/// disattivare il blocco né imporne uno).
abstract final class PrivacyKeys {
  static const appLockEnabled = 'appLockEnabled';
  static const hideSensitiveValues = 'hideSensitiveValues';
}

/// Un'inattività in background più breve di questa non richiede lo sblocco
/// (es. si passa a un'altra app per un istante).
const Duration kAppLockGracePeriod = Duration(minutes: 1);

/// Blocco all'avvio attivo?
final appLockEnabledProvider = StreamProvider<bool>((ref) {
  return ref
      .watch(databaseProvider)
      .appSettingsDao
      .watchValue(PrivacyKeys.appLockEnabled)
      .map((value) => value == '1');
});

/// Valori sensibili (peso, BMI, pressione…) nascosti nella Home? Di default
/// sì: l'utente li mostra con l'icona a forma di occhio.
final hideSensitiveValuesProvider = StreamProvider<bool>((ref) {
  return ref
      .watch(databaseProvider)
      .appSettingsDao
      .watchValue(PrivacyKeys.hideSensitiveValues)
      .map((value) => value != '0');
});

/// `true` finché l'app è bloccata. `main()` lo imposta prima del primo
/// frame se il blocco è attivo, così nessun dato compare prima dello sblocco.
final appLockedProvider = StateProvider<bool>((ref) => false);

class PrivacySettingsService {
  const PrivacySettingsService(this._dao);

  final AppSettingsDao _dao;

  Future<bool> isAppLockEnabled() async =>
      await _dao.getValue(PrivacyKeys.appLockEnabled) == '1';

  Future<void> setAppLockEnabled(bool value) =>
      _dao.setValue(PrivacyKeys.appLockEnabled, value ? '1' : '0');

  Future<void> setHideSensitiveValues(bool value) =>
      _dao.setValue(PrivacyKeys.hideSensitiveValues, value ? '1' : '0');
}

final privacySettingsServiceProvider = Provider<PrivacySettingsService>((ref) {
  return PrivacySettingsService(ref.watch(databaseProvider).appSettingsDao);
});

/// Autenticazione del proprietario del telefono (impronta, volto, PIN,
/// sequenza o password di sblocco): Forge non gestisce password proprie.
abstract class DeviceAuthenticator {
  /// Il telefono ha un blocco schermo o un biometrico configurato?
  Future<bool> isAvailable();

  /// `true` solo se l'utente si è autenticato.
  Future<bool> authenticate(String reason);
}

class LocalAuthDeviceAuthenticator implements DeviceAuthenticator {
  LocalAuthDeviceAuthenticator([LocalAuthentication? auth])
    : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<bool> isAvailable() async {
    try {
      return await _auth.isDeviceSupported();
    } on Object {
      return false;
    }
  }

  @override
  Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(localizedReason: reason);
    } on Object {
      return false;
    }
  }
}

final deviceAuthenticatorProvider = Provider<DeviceAuthenticator>(
  (ref) => LocalAuthDeviceAuthenticator(),
);
