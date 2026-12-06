import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories/repository_providers.dart';
import '../../../domain/entities/notification_settings.dart';
import '../domain/notification_permission_status.dart';
import 'notification_providers.dart';
import 'notification_settings_controller.dart';

final notificationSettingsProvider = FutureProvider<NotificationSettings>((
  ref,
) {
  return ref.watch(settingsRepositoryProvider).getNotificationSettings();
});

final notificationPermissionStatusProvider =
    FutureProvider<NotificationPermissionStatus>((ref) {
      return ref
          .watch(notificationPermissionGatewayProvider)
          .getPermissionStatus();
    });

/// `false` solo se Android richiede il permesso "Sveglie e promemoria" e non
/// è stato concesso; `null` quando non è applicabile.
final exactAlarmsAllowedProvider = FutureProvider<bool?>((ref) {
  return ref.watch(exactAlarmGatewayProvider).canScheduleExact();
});

final notificationSettingsControllerProvider =
    Provider<NotificationSettingsController>(
      (ref) => NotificationSettingsController(ref),
    );
