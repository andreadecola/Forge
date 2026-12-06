import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/data/database/app_database.dart';
import 'package:forge/data/repositories/repository_providers.dart';
import 'package:forge/data/repositories/settings_repository_impl.dart';
import 'package:forge/features/notifications/application/notification_providers.dart';
import 'package:forge/features/notifications/domain/exact_alarm_gateway.dart';
import 'package:forge/features/notifications/domain/notification_permission_gateway.dart';
import 'package:forge/features/notifications/domain/notification_permission_status.dart';
import 'package:forge/features/notifications/presentation/widgets/notification_settings_section.dart';

class _FakePermissionGateway implements NotificationPermissionGateway {
  _FakePermissionGateway(this.status);

  NotificationPermissionStatus status;
  int requestCount = 0;

  @override
  Future<NotificationPermissionStatus> getPermissionStatus() async => status;

  @override
  Future<NotificationPermissionStatus> requestPermission() async {
    requestCount++;
    return status;
  }
}

class _FakeExactAlarmGateway implements ExactAlarmGateway {
  _FakeExactAlarmGateway(this.allowed);

  bool? allowed;
  int requestCount = 0;

  @override
  Future<bool?> canScheduleExact() async => allowed;

  @override
  Future<void> requestExact() async => requestCount++;
}

void main() {
  late AppDatabase database;
  late SettingsRepositoryImpl settingsRepository;
  late _FakePermissionGateway permissionGateway;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    settingsRepository = SettingsRepositoryImpl(database.appSettingsDao);
    await settingsRepository.setPlannedActivityReminderTimeMinutes(510);
    await settingsRepository.setPlannedActivityRemindersEnabled(true);
    permissionGateway = _FakePermissionGateway(
      NotificationPermissionStatus.granted,
    );
  });

  tearDown(() => database.close());

  testWidgets('attivazione master richiede il permesso solo dopo il tap', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(settingsRepository),
          notificationPermissionGatewayProvider.overrideWithValue(
            permissionGateway,
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: NotificationSettingsSection(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(permissionGateway.requestCount, 0);
    expect(find.byType(SwitchListTile), findsOneWidget);
    expect(
      find.byKey(const ValueKey('planned-activity-reminders-switch')),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('notifications-master-switch')));
    await tester.pumpAndSettle();

    expect(permissionGateway.requestCount, 1);
    expect(await settingsRepository.getNotificationsEnabled(), isTrue);
    expect(find.text('Promemoria attività attivi.'), findsOneWidget);
  });

  testWidgets('permesso negato non blocca Forge e mostra stato controllato', (
    tester,
  ) async {
    permissionGateway.status = NotificationPermissionStatus.denied;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(settingsRepository),
          notificationPermissionGatewayProvider.overrideWithValue(
            permissionGateway,
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: NotificationSettingsSection()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('notifications-master-switch')));
    await tester.pumpAndSettle();

    expect(permissionGateway.requestCount, 1);
    expect(await settingsRepository.getNotificationsEnabled(), isTrue);
    expect(
      find.byKey(const ValueKey('notifications-permission-denied')),
      findsOneWidget,
    );
  });

  testWidgets('senza permesso allarmi esatti propone di concederlo', (
    tester,
  ) async {
    await settingsRepository.setNotificationsEnabled(true);
    final exact = _FakeExactAlarmGateway(false);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(settingsRepository),
          notificationPermissionGatewayProvider.overrideWithValue(
            permissionGateway,
          ),
          exactAlarmGatewayProvider.overrideWithValue(exact),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: NotificationSettingsSection()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('notifications-exact-alarm-tile')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey('notifications-exact-alarm-allow')),
    );
    expect(exact.requestCount, 1);

    exact.allowed = true;
  });

  testWidgets('con permesso allarmi esatti la voce non compare', (
    tester,
  ) async {
    await settingsRepository.setNotificationsEnabled(true);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(settingsRepository),
          notificationPermissionGatewayProvider.overrideWithValue(
            permissionGateway,
          ),
          exactAlarmGatewayProvider.overrideWithValue(
            _FakeExactAlarmGateway(true),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: NotificationSettingsSection()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('notifications-exact-alarm-tile')),
      findsNothing,
    );
    expect(find.text('Promemoria attività attivi.'), findsOneWidget);
  });
}
