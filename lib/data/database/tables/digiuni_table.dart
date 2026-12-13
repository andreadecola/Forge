import 'package:drift/drift.dart';

import 'user_profiles_table.dart';

/// Digiuni intermittenti (schema 15). Un digiuno è in corso finché
/// `terminato_il` è NULL; la fine prevista è derivata da inizio + durata.
@TableIndex(
  name: 'idx_digiuni_profilo_inizio',
  columns: {#idProfilo, #iniziatoIl},
)
class DigiuniTable extends Table {
  @override
  String get tableName => 'digiuni';

  IntColumn get id => integer().autoIncrement()();
  IntColumn get idProfilo => integer().references(UserProfilesTable, #id)();
  DateTimeColumn get iniziatoIl => dateTime()();

  /// Durata obiettivo in minuti (1 ora .. 7 giorni, validata dal dominio).
  IntColumn get durataObiettivoMinuti => integer()();

  DateTimeColumn get terminatoIl => dateTime().nullable()();

  /// Codice stabile di `FastingProtocol`.
  TextColumn get protocollo => text()();

  TextColumn get note => text().nullable()();
}
