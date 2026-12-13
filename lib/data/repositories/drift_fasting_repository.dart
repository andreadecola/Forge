import 'package:drift/drift.dart';

import '../../domain/entities/fasting_session.dart';
import '../../domain/repositories/fasting_repository.dart';
import '../database/app_database.dart';
import '../database/daos/digiuni_dao.dart';

class DriftFastingRepository implements FastingRepository {
  DriftFastingRepository(this._dao);

  final DigiuniDao _dao;

  @override
  Future<int> start(FastingSession session) async {
    if (await _dao.getActive(session.profileId) != null) {
      throw StateError('C\'è già un digiuno in corso.');
    }
    return _dao.insertFast(_toCompanion(session));
  }

  @override
  Future<void> update(FastingSession session) =>
      _dao.updateFast(_toCompanion(session, includeId: true));

  @override
  Future<void> delete(int id) => _dao.deleteFast(id);

  @override
  Future<FastingSession?> getById(int id) async {
    final row = await _dao.getById(id);
    return row == null ? null : toEntity(row);
  }

  @override
  Future<FastingSession?> getActive(int profileId) async {
    final row = await _dao.getActive(profileId);
    return row == null ? null : toEntity(row);
  }

  @override
  Stream<FastingSession?> watchActive(int profileId) => _dao
      .watchActive(profileId)
      .map((row) => row == null ? null : toEntity(row));

  @override
  Future<List<FastingSession>> getAllForProfile(int profileId) async =>
      (await _dao.getAllForProfile(profileId)).map(toEntity).toList();

  @override
  Stream<List<FastingSession>> watchAllForProfile(int profileId) => _dao
      .watchAllForProfile(profileId)
      .map((rows) => rows.map(toEntity).toList());

  DigiuniTableCompanion _toCompanion(
    FastingSession s, {
    bool includeId = false,
  }) {
    return DigiuniTableCompanion(
      id: includeId ? Value(s.id!) : const Value.absent(),
      idProfilo: Value(s.profileId),
      iniziatoIl: Value(s.startedAt),
      durataObiettivoMinuti: Value(s.targetMinutes),
      terminatoIl: Value(s.endedAt),
      protocollo: Value(s.protocol.code),
      note: Value(s.notes),
    );
  }

  static FastingSession toEntity(DigiuniTableData row) => FastingSession(
    id: row.id,
    profileId: row.idProfilo,
    startedAt: row.iniziatoIl,
    targetMinutes: row.durataObiettivoMinuti,
    protocol: FastingProtocol.fromCode(row.protocollo),
    endedAt: row.terminatoIl,
    notes: row.note,
  );
}
