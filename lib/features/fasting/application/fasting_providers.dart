import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/database/app_database.dart';
import '../../../data/database/database_provider.dart';
import '../../../data/repositories/forge_providers.dart' show clockProvider;
import '../../../data/repositories/repository_providers.dart';
import '../../../domain/entities/fasting_session.dart';
import '../../notifications/application/notification_providers.dart';
import 'fasting_reminder_service.dart';

/// Digiuno in corso del profilo, `null` se non ce n'è.
final activeFastProvider = StreamProvider.family<FastingSession?, int>((
  ref,
  profileId,
) {
  return ref.watch(fastingRepositoryProvider).watchActive(profileId);
});

/// Tutti i digiuni del profilo, dal più recente.
final fastingHistoryProvider = StreamProvider.family<List<FastingSession>, int>(
  (ref, profileId) {
    return ref.watch(fastingRepositoryProvider).watchAllForProfile(profileId);
  },
);

/// Ultimo protocollo scelto, per proporlo al prossimo avvio.
final lastFastingProtocolProvider = FutureProvider<FastingPreferences>((ref) {
  // Legge direttamente il database: dipendere dallo store creerebbe un
  // ciclo, perché lo store invalida proprio questo provider.
  return FastingPreferencesStore.loadFrom(ref.watch(databaseProvider));
});

final fastingReminderServiceProvider = Provider<FastingReminderService>((ref) {
  return FastingReminderService(
    fastingRepository: ref.watch(fastingRepositoryProvider),
    settingsRepository: ref.watch(settingsRepositoryProvider),
    permissionGateway: ref.watch(notificationPermissionGatewayProvider),
    notificationGateway: ref.watch(notificationGatewayProvider),
    clock: ref.watch(clockProvider),
    ensureReady: () async =>
        (await ref.read(notificationBootstrapProvider.future)).isReady,
    startReminderMinutes: () async =>
        (await ref.read(fastingPreferencesStoreProvider).load())
            .startReminderMinutes,
  );
});

final fastingPreferencesStoreProvider = Provider<FastingPreferencesStore>((
  ref,
) {
  return FastingPreferencesStore(ref);
});

final fastingControllerProvider = Provider<FastingController>(
  (ref) => FastingController(ref),
);

/// Preferenze del digiuno, salvate nelle impostazioni dell'app.
class FastingPreferences {
  const FastingPreferences({
    required this.protocol,
    required this.customMinutes,
    required this.safetyNoticeAccepted,
    this.startReminderMinutes,
  });

  final FastingProtocol protocol;
  final int customMinutes;
  final bool safetyNoticeAccepted;

  /// Promemoria serale per iniziare, minuti dalla mezzanotte; `null` = spento.
  final int? startReminderMinutes;

  int get targetMinutes => protocol.fastingHours == null
      ? customMinutes
      : protocol.fastingHours! * 60;
}

abstract final class FastingKeys {
  static const protocol = 'fastingProtocol';
  static const customMinutes = 'fastingCustomMinutes';
  static const safetyNoticeAccepted = 'fastingSafetyNoticeAccepted';
  static const startReminderMinutes = 'fastingStartReminderMinutes';
}

class FastingPreferencesStore {
  FastingPreferencesStore(this._ref);

  final Ref _ref;

  Future<FastingPreferences> load() => loadFrom(_ref.read(databaseProvider));

  static Future<FastingPreferences> loadFrom(AppDatabase database) async {
    final dao = database.appSettingsDao;
    final protocol = await dao.getValue(FastingKeys.protocol);
    final custom = int.tryParse(
      await dao.getValue(FastingKeys.customMinutes) ?? '',
    );
    final accepted = await dao.getValue(FastingKeys.safetyNoticeAccepted);
    final reminder = int.tryParse(
      await dao.getValue(FastingKeys.startReminderMinutes) ?? '',
    );
    return FastingPreferences(
      protocol: protocol == null
          ? FastingProtocol.p16_8
          : FastingProtocol.fromCode(protocol),
      customMinutes: custom ?? 16 * 60,
      safetyNoticeAccepted: accepted == '1',
      startReminderMinutes: reminder != null && reminder >= 0 ? reminder : null,
    );
  }

  Future<void> saveProtocol(FastingProtocol protocol, int customMinutes) async {
    final dao = _ref.read(databaseProvider).appSettingsDao;
    await dao.setValue(FastingKeys.protocol, protocol.code);
    await dao.setValue(FastingKeys.customMinutes, '$customMinutes');
    _ref.invalidate(lastFastingProtocolProvider);
  }

  Future<void> acceptSafetyNotice() async {
    await _ref
        .read(databaseProvider)
        .appSettingsDao
        .setValue(FastingKeys.safetyNoticeAccepted, '1');
    _ref.invalidate(lastFastingProtocolProvider);
  }

  /// `null` spegne il promemoria serale (salvato come -1).
  Future<void> setStartReminder(int? minutes) async {
    await _ref
        .read(databaseProvider)
        .appSettingsDao
        .setValue(FastingKeys.startReminderMinutes, '${minutes ?? -1}');
    _ref.invalidate(lastFastingProtocolProvider);
  }
}

class FastingController {
  FastingController(this._ref);

  final Ref _ref;

  DateTime get _now => _ref.read(clockProvider).now();

  /// Avvia un digiuno da adesso (o da [startedAt], se già iniziato).
  Future<FastingSession> start({
    required int profileId,
    required FastingProtocol protocol,
    required int targetMinutes,
    DateTime? startedAt,
  }) async {
    final start = startedAt ?? _now;
    final error = FastingSession.validate(
      startedAt: start,
      targetMinutes: targetMinutes,
      now: _now,
    );
    if (error != null) throw ArgumentError(error);
    final session = FastingSession(
      profileId: profileId,
      startedAt: start,
      targetMinutes: targetMinutes,
      protocol: protocol,
    );
    final repository = _ref.read(fastingRepositoryProvider);
    final id = await repository.start(session);
    await _ref
        .read(fastingPreferencesStoreProvider)
        .saveProtocol(protocol, targetMinutes);
    await _ref.read(fastingReminderServiceProvider).sync(profileId);
    return (await repository.getById(id))!;
  }

  /// Termina il digiuno adesso (o a [endedAt]).
  Future<void> end(FastingSession session, {DateTime? endedAt}) async {
    final end = endedAt ?? _now;
    await save(session.copyWith(endedAt: () => end));
  }

  /// Salva modifiche a orari, durata o note, con le stesse regole
  /// dell'inserimento.
  Future<void> save(FastingSession session) async {
    final error = FastingSession.validate(
      startedAt: session.startedAt,
      targetMinutes: session.targetMinutes,
      endedAt: session.endedAt,
      now: _now,
    );
    if (error != null) throw ArgumentError(error);
    await _ref.read(fastingRepositoryProvider).update(session);
    final reminders = _ref.read(fastingReminderServiceProvider);
    if (!session.isActive) await reminders.cancelFor(session.id!);
    await reminders.sync(session.profileId);
  }

  Future<void> delete(FastingSession session) async {
    await _ref.read(fastingRepositoryProvider).delete(session.id!);
    final reminders = _ref.read(fastingReminderServiceProvider);
    await reminders.cancelFor(session.id!);
    await reminders.sync(session.profileId);
  }
}
