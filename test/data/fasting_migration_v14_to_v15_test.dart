import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/data/database/app_database.dart';
import 'package:forge/data/repositories/drift_fasting_repository.dart';
import 'package:forge/data/repositories/profile_repository_impl.dart';
import 'package:forge/domain/entities/fasting_session.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import '../features/exercise_test_fixtures.dart';

/// Chi aggiorna dall'APK con schema 14 deve ritrovare i propri dati e la
/// nuova tabella dei digiuni, con il suo indice, senza errori all'avvio.
void main() {
  test(
    'migrazione 14 → 15: tabella digiuni e indice creati una volta',
    () async {
      final directory = Directory.systemTemp.createTempSync('forge_v15_');
      final file = File('${directory.path}/forge.sqlite');
      var database = AppDatabase(NativeDatabase(file));
      await seedAppWith(database);
      final profileId = (await ProfileRepositoryImpl(
        database.userProfileDao,
      ).getCurrentProfile())!.id!;
      await database.close();

      final raw = sqlite.sqlite3.open(file.path);
      raw.execute('DROP TABLE digiuni');
      raw.execute('PRAGMA user_version=14');
      raw.close();

      database = AppDatabase(NativeDatabase(file));
      try {
        expect(database.schemaVersion, 15);
        final profile = await ProfileRepositoryImpl(
          database.userProfileDao,
        ).getCurrentProfile();
        expect(profile!.id, profileId);

        final indexes = await database
            .customSelect(
              "SELECT name FROM sqlite_master WHERE type = 'index' "
              "AND tbl_name = 'digiuni'",
            )
            .get();
        expect(
          indexes.map((r) => r.read<String>('name')),
          contains('idx_digiuni_profilo_inizio'),
        );

        final id = await DriftFastingRepository(database.digiuniDao).start(
          FastingSession(
            profileId: profileId,
            startedAt: DateTime(2026, 12, 13, 20),
            targetMinutes: 16 * 60,
            protocol: FastingProtocol.p16_8,
          ),
        );
        expect(id, greaterThan(0));
      } finally {
        await database.close();
        directory.deleteSync(recursive: true);
      }
    },
  );
}
