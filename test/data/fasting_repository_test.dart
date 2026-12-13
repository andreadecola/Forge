import 'package:flutter_test/flutter_test.dart';
import 'package:forge/data/database/app_database.dart';
import 'package:forge/data/repositories/drift_fasting_repository.dart';
import 'package:forge/data/repositories/profile_repository_impl.dart';
import 'package:forge/data/repositories/settings_repository_impl.dart';
import 'package:forge/domain/entities/fasting_session.dart';
import 'package:forge/domain/services/clock.dart';
import 'package:forge/features/fasting/application/fasting_reminder_service.dart';
import 'package:forge/features/notifications/application/notification_constants.dart';
import 'package:forge/features/notifications/domain/local_notification_gateway.dart';
import 'package:forge/features/notifications/domain/notification_payload.dart';
import 'package:forge/features/notifications/domain/notification_permission_gateway.dart';
import 'package:forge/features/notifications/domain/notification_permission_status.dart';
import 'package:forge/features/notifications/domain/notification_tap_event.dart';
import 'package:forge/features/notifications/domain/pending_local_notification.dart';
import 'package:forge/features/notifications/domain/pending_local_notification_reader.dart';
import 'package:forge/features/notifications/domain/scheduled_local_notification.dart';

import '../features/exercise_test_fixtures.dart';

class _Clock implements Clock {
  DateTime current = DateTime(2026, 12, 13, 8);

  @override
  DateTime now() => current;
}

class _Permission implements NotificationPermissionGateway {
  NotificationPermissionStatus status = NotificationPermissionStatus.granted;

  @override
  Future<NotificationPermissionStatus> getPermissionStatus() async => status;

  @override
  Future<NotificationPermissionStatus> requestPermission() async => status;
}

class _Gateway
    implements LocalNotificationGateway, PendingLocalNotificationReader {
  final scheduled = <int, ScheduledLocalNotification>{};

  /// Notifiche di altre funzioni, che il digiuno non deve mai toccare.
  final others = <PendingLocalNotification>[];

  @override
  Future<void> initialize({
    required Future<void> Function(NotificationTapEvent) onNotificationTap,
  }) async {}

  @override
  Future<void> schedule(ScheduledLocalNotification n) async =>
      scheduled[n.id] = n;

  @override
  Future<void> cancel(int id) async {
    scheduled.remove(id);
    others.removeWhere((o) => o.id == id);
  }

  @override
  Future<void> cancelAll() async => scheduled.clear();

  @override
  Future<List<PendingLocalNotification>> pending() async => [
    ...others,
    for (final n in scheduled.values)
      PendingLocalNotification(id: n.id, payload: n.payload),
  ];
}

void main() {
  late AppDatabase db;
  late DriftFastingRepository repository;
  late SettingsRepositoryImpl settings;
  late _Clock clock;
  late _Permission permission;
  late _Gateway gateway;
  late FastingReminderService reminders;
  late int profileId;

  setUp(() async {
    db = memoryDatabase();
    await seedAppWith(db);
    profileId = (await ProfileRepositoryImpl(
      db.userProfileDao,
    ).getCurrentProfile())!.id!;
    repository = DriftFastingRepository(db.digiuniDao);
    settings = SettingsRepositoryImpl(db.appSettingsDao);
    await settings.setNotificationsEnabled(true);
    clock = _Clock();
    permission = _Permission();
    gateway = _Gateway();
    reminders = FastingReminderService(
      fastingRepository: repository,
      settingsRepository: settings,
      permissionGateway: permission,
      notificationGateway: gateway,
      clock: clock,
      ensureReady: () async => true,
    );
  });

  tearDown(() => db.close());

  FastingSession fast({DateTime? start, DateTime? end}) => FastingSession(
    profileId: profileId,
    startedAt: start ?? DateTime(2026, 12, 13, 7),
    targetMinutes: 16 * 60,
    protocol: FastingProtocol.p16_8,
    endedAt: end,
  );

  test('un solo digiuno in corso per volta, storico dal più recente', () async {
    final first = await repository.start(
      fast(start: DateTime(2026, 12, 11, 20), end: DateTime(2026, 12, 12, 12)),
    );
    final active = await repository.start(fast());
    expect(() => repository.start(fast()), throwsStateError);

    expect((await repository.getActive(profileId))!.id, active);
    final history = await repository.getAllForProfile(profileId);
    expect(history.map((s) => s.id), [active, first]);
    expect(history.first.protocol, FastingProtocol.p16_8);

    final running = (await repository.getById(active))!;
    await repository.update(
      running.copyWith(endedAt: () => DateTime(2026, 12, 13, 8)),
    );
    expect(await repository.getActive(profileId), isNull);
  });

  test(
    'notifica "digiuno completato" all\'ora di fine, senza Rinvia',
    () async {
      final id = await repository.start(fast());
      await reminders.sync(profileId);

      final notification =
          gateway.scheduled[FastingReminderService.notificationIdFor(id)]!;
      expect(notification.scheduledAt, DateTime(2026, 12, 13, 23));
      expect(notification.title, 'Digiuno completato');
      expect(notification.showSnoozeAction, isFalse);
      expect(
        NotificationPayloadCodec.tryDecode(notification.payload)!.type,
        NotificationPayloadTypes.fasting,
      );
    },
  );

  test('nessuna notifica con notifiche spente o permesso negato', () async {
    await repository.start(fast());
    await settings.setNotificationsEnabled(false);
    await reminders.sync(profileId);
    expect(gateway.scheduled, isEmpty);

    await settings.setNotificationsEnabled(true);
    permission.status = NotificationPermissionStatus.denied;
    await reminders.sync(profileId);
    expect(gateway.scheduled, isEmpty);
  });

  test('a digiuno concluso la notifica sparisce, le altre restano', () async {
    gateway.others.add(
      PendingLocalNotification(
        id: 42,
        payload: NotificationPayloadCodec.encode(
          const NotificationPayload(
            type: NotificationPayloadTypes.plannedActivity,
            entityId: 7,
          ),
        ),
      ),
    );
    final id = await repository.start(fast());
    await reminders.sync(profileId);
    expect(gateway.scheduled, hasLength(1));

    final running = (await repository.getById(id))!;
    await repository.update(
      running.copyWith(endedAt: () => DateTime(2026, 12, 13, 8)),
    );
    await reminders.sync(profileId);
    expect(gateway.scheduled, isEmpty);
    expect(gateway.others.map((o) => o.id), [42]);
  });

  test('obiettivo già superato: nessuna notifica nel passato', () async {
    await repository.start(fast(start: DateTime(2026, 12, 12, 8)));
    await reminders.sync(profileId);
    expect(gateway.scheduled, isEmpty);
  });

  test(
    'promemoria serale: alle 20 senza digiuno, sparisce se avviato',
    () async {
      final withReminder = FastingReminderService(
        fastingRepository: repository,
        settingsRepository: settings,
        permissionGateway: permission,
        notificationGateway: gateway,
        clock: clock,
        ensureReady: () async => true,
        startReminderMinutes: () async => 20 * 60,
      );
      await withReminder.sync(profileId);
      final reminder = gateway
          .scheduled[FastingReminderService.startReminderIdFor(profileId)]!;
      expect(reminder.scheduledAt, DateTime(2026, 12, 13, 20));
      expect(reminder.showSnoozeAction, isFalse);

      await repository.start(fast());
      await withReminder.sync(profileId);
      expect(gateway.scheduled.keys, [
        FastingReminderService.notificationIdFor(
          (await repository.getActive(profileId))!.id!,
        ),
      ]);
    },
  );
}
