/// Permesso Android "Sveglie e promemoria": serve perché il promemoria
/// scatti all'ora esatta anche con risparmio energetico o Doze attivi.
abstract interface class ExactAlarmGateway {
  /// `true` se gli allarmi esatti sono consentiti; `null` se la piattaforma
  /// non li prevede (iOS, test) o non è possibile saperlo.
  Future<bool?> canScheduleExact();

  /// Apre la schermata di sistema in cui l'utente concede il permesso.
  Future<void> requestExact();
}
