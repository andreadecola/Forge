import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../application/notification_constants.dart';
import '../application/notification_operation.dart';
import '../domain/local_notification_gateway.dart';
import '../domain/notification_payload.dart';
import '../domain/notification_tap_event.dart';
import '../domain/pending_local_notification.dart';
import '../domain/pending_local_notification_reader.dart';
import '../domain/scheduled_local_notification.dart';
import 'notification_timezone_service.dart';

class FlutterLocalNotificationGateway
    implements LocalNotificationGateway, PendingLocalNotificationReader {
  /// Modalità di ripiego quando il permesso "Sveglie e promemoria" manca:
  /// il promemoria arriva comunque, ma Android può ritardarlo.
  static const androidScheduleMode = AndroidScheduleMode.inexactAllowWhileIdle;

  /// Con il permesso concesso il promemoria scatta all'ora esatta anche con
  /// risparmio energetico e Doze attivi.
  static const exactAndroidScheduleMode =
      AndroidScheduleMode.exactAllowWhileIdle;

  static const notificationDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      NotificationChannelConfig.id,
      NotificationChannelConfig.name,
      channelDescription: NotificationChannelConfig.description,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      actions: [
        AndroidNotificationAction('snooze', 'Rinvia', showsUserInterface: true),
      ],
    ),
  );

  /// Stesso canale, senza il pulsante "Rinvia" (es. fine del digiuno).
  static const plainNotificationDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      NotificationChannelConfig.id,
      NotificationChannelConfig.name,
      channelDescription: NotificationChannelConfig.description,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    ),
  );

  FlutterLocalNotificationGateway({
    required this.plugin,
    required this.timezoneInitializer,
    required this.toLocalWallClock,
  });

  final FlutterLocalNotificationsPlugin plugin;
  final NotificationTimezoneInitializer timezoneInitializer;
  final tz.TZDateTime Function(DateTime scheduledAt) toLocalWallClock;
  bool _initialized = false;

  @override
  Future<void> initialize({
    required Future<void> Function(NotificationTapEvent event)
    onNotificationTap,
  }) async {
    if (_initialized) {
      return;
    }

    final timezoneReady = await timezoneInitializer.initialize();
    if (!timezoneReady) {
      throw const NotificationGatewayException(
        NotificationOperationFailure.timezoneUnavailable,
      );
    }

    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_stat_forge'),
      ),
      onDidReceiveNotificationResponse: (response) async {
        await onNotificationTap(
          _eventFromRawPayload(response.payload, response.actionId),
        );
      },
    );

    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        NotificationChannelConfig.id,
        NotificationChannelConfig.name,
        description: NotificationChannelConfig.description,
        importance: Importance.defaultImportance,
      ),
    );

    final launchDetails = await plugin.getNotificationAppLaunchDetails();
    if (launchDetails?.didNotificationLaunchApp ?? false) {
      final payload = launchDetails?.notificationResponse?.payload;
      await onNotificationTap(
        _eventFromRawPayload(
          payload,
          launchDetails?.notificationResponse?.actionId,
        ),
      );
    }

    _initialized = true;
  }

  @override
  Future<void> schedule(ScheduledLocalNotification notification) async {
    if (!_initialized) {
      throw const NotificationGatewayException(
        NotificationOperationFailure.pluginFailure,
      );
    }

    final scheduledDate = toLocalWallClock(notification.scheduledAt);
    await plugin.zonedSchedule(
      id: notification.id,
      title: notification.title,
      body: notification.body,
      scheduledDate: scheduledDate,
      notificationDetails: notification.showSnoozeAction
          ? notificationDetails
          : plainNotificationDetails,
      androidScheduleMode: await _resolveScheduleMode(),
      payload: notification.payload,
    );
  }

  Future<AndroidScheduleMode> _resolveScheduleMode() async {
    try {
      final android = plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (await android?.canScheduleExactNotifications() ?? false) {
        return exactAndroidScheduleMode;
      }
    } on Object {
      // Senza informazioni certe si resta sulla modalità sempre ammessa.
    }
    return androidScheduleMode;
  }

  @override
  Future<void> cancel(int id) => plugin.cancel(id: id);

  @override
  Future<List<PendingLocalNotification>> pending() async {
    final requests = await plugin.pendingNotificationRequests();
    return requests
        .map(
          (request) => PendingLocalNotification(
            id: request.id,
            payload: request.payload,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<void> cancelAll() => plugin.cancelAll();

  NotificationTapEvent _eventFromRawPayload(
    String? rawPayload, [
    String? actionId,
  ]) {
    return NotificationTapEvent(
      rawPayload: rawPayload,
      actionId: actionId,
      payload: NotificationPayloadCodec.tryDecode(rawPayload),
    );
  }
}
