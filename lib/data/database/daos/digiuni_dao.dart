import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables/digiuni_table.dart';

part 'digiuni_dao.g.dart';

@DriftAccessor(tables: [DigiuniTable])
class DigiuniDao extends DatabaseAccessor<AppDatabase> with _$DigiuniDaoMixin {
  DigiuniDao(super.db);

  Future<int> insertFast(DigiuniTableCompanion row) =>
      into(digiuniTable).insert(row);

  Future<bool> updateFast(DigiuniTableCompanion row) =>
      update(digiuniTable).replace(row);

  Future<int> deleteFast(int id) =>
      (delete(digiuniTable)..where((t) => t.id.equals(id))).go();

  Future<DigiuniTableData?> getById(int id) =>
      (select(digiuniTable)..where((t) => t.id.equals(id))).getSingleOrNull();

  SimpleSelectStatement<$DigiuniTableTable, DigiuniTableData> _active(
    int profileId,
  ) {
    return select(digiuniTable)
      ..where((t) => t.idProfilo.equals(profileId) & t.terminatoIl.isNull())
      ..orderBy([(t) => OrderingTerm.desc(t.iniziatoIl)])
      ..limit(1);
  }

  Future<DigiuniTableData?> getActive(int profileId) =>
      _active(profileId).getSingleOrNull();

  Stream<DigiuniTableData?> watchActive(int profileId) =>
      _active(profileId).watchSingleOrNull();

  SimpleSelectStatement<$DigiuniTableTable, DigiuniTableData> _all(
    int profileId,
  ) {
    return select(digiuniTable)
      ..where((t) => t.idProfilo.equals(profileId))
      ..orderBy([
        (t) => OrderingTerm.desc(t.iniziatoIl),
        (t) => OrderingTerm.desc(t.id),
      ]);
  }

  Future<List<DigiuniTableData>> getAllForProfile(int profileId) =>
      _all(profileId).get();

  Stream<List<DigiuniTableData>> watchAllForProfile(int profileId) =>
      _all(profileId).watch();
}
