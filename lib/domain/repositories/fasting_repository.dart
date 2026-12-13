import '../entities/fasting_session.dart';

abstract class FastingRepository {
  /// Avvia un digiuno. Lancia [StateError] se ne esiste già uno in corso.
  Future<int> start(FastingSession session);

  Future<void> update(FastingSession session);

  Future<void> delete(int id);

  Future<FastingSession?> getById(int id);

  Future<FastingSession?> getActive(int profileId);

  Stream<FastingSession?> watchActive(int profileId);

  /// Tutti i digiuni del profilo, dal più recente.
  Future<List<FastingSession>> getAllForProfile(int profileId);

  Stream<List<FastingSession>> watchAllForProfile(int profileId);
}
