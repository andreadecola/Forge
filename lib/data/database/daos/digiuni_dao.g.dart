// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'digiuni_dao.dart';

// ignore_for_file: type=lint
mixin _$DigiuniDaoMixin on DatabaseAccessor<AppDatabase> {
  $UserProfilesTableTable get userProfilesTable =>
      attachedDatabase.userProfilesTable;
  $DigiuniTableTable get digiuniTable => attachedDatabase.digiuniTable;
  DigiuniDaoManager get managers => DigiuniDaoManager(this);
}

class DigiuniDaoManager {
  final _$DigiuniDaoMixin _db;
  DigiuniDaoManager(this._db);
  $$UserProfilesTableTableTableManager get userProfilesTable =>
      $$UserProfilesTableTableTableManager(
        _db.attachedDatabase,
        _db.userProfilesTable,
      );
  $$DigiuniTableTableTableManager get digiuniTable =>
      $$DigiuniTableTableTableManager(_db.attachedDatabase, _db.digiuniTable);
}
