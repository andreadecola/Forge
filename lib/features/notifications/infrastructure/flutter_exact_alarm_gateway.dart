import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../domain/exact_alarm_gateway.dart';

class FlutterExactAlarmGateway implements ExactAlarmGateway {
  const FlutterExactAlarmGateway({required this.plugin});

  final FlutterLocalNotificationsPlugin plugin;

  AndroidFlutterLocalNotificationsPlugin? get _android => plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<bool?> canScheduleExact() async {
    try {
      return await _android?.canScheduleExactNotifications();
    } on Object {
      return null;
    }
  }

  @override
  Future<void> requestExact() async {
    try {
      await _android?.requestExactAlarmsPermission();
    } on Object {
      // La schermata di sistema può non esistere su alcuni dispositivi.
    }
  }
}
