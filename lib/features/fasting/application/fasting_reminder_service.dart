import '../../../domain/repositories/fasting_repository.dart';
import '../../../domain/repositories/settings_repository.dart';
import '../../../domain/services/clock.dart';
import '../../notifications/application/notification_constants.dart';
import '../../notifications/application/notification_ids.dart';
import '../../notifications/application/notification_scheduler.dart';
import '../../notifications/domain/local_notification_gateway.dart';
import '../../notifications/domain/notification_payload.dart';
import '../../notifications/domain/notification_permission_gateway.dart';
import '../../notifications/domain/notification_permission_status.dart';
import '../../notifications/domain/pending_local_notification_reader.dart';
import '../../notifications/domain/scheduled_local_notification.dart';

/// Proietta il digiuno in corso sulla notifica "digiuno completato".
///
/// Come per i promemoria delle attività, il database resta la fonte di
/// verità: la notifica si ricostruisce da lì a ogni modifica, all'avvio e
/// dopo un ripristino. Le altre notifiche non vengono mai toccate.
class FastingReminderService {
  FastingReminderService({
    required this.fastingRepository,
    required this.settingsRepository,
    required this.permissionGateway,
    required this.notificationGateway,
    required this.clock,
    required this.ensureReady,
    this.startReminderMinutes = _noStartReminder,
  }) : scheduler = NotificationScheduler(
         gateway: notificationGateway,
         clock: clock,
       );

  static const namespace = 'fasting';

  final FastingRepository fastingRepository;
  final SettingsRepository settingsRepository;
  final NotificationPermissionGateway permissionGateway;
  final LocalNotificationGateway notificationGateway;
  final Clock clock;

  /// `true` quando plugin e fuso orario sono pronti.
  final Future<bool> Function() ensureReady;

  /// Orario del promemoria serale in minuti dalla mezzanotte, `null` se spento.
  final Future<int?> Function() startReminderMinutes;

  static Future<int?> _noStartReminder() async => null;
  final NotificationScheduler scheduler;

  static int notificationIdFor(int fastId) =>
      NotificationIdGenerator.forEntity(namespace: namespace, entityId: fastId);

  /// Promemoria serale "inizia il digiuno", uno per profilo.
  static int startReminderIdFor(int profileId) =>
      NotificationIdGenerator.forEntity(
        namespace: startNamespace,
        entityId: profileId,
      );

  static const startNamespace = 'fasting_start';

  /// Non lancia mai: un problema di notifiche non deve bloccare il digiuno.
  ///
  /// - digiuno in corso: notifica "Digiuno completato" all'ora di fine;
  /// - nessun digiuno e promemoria serale attivo: notifica "Inizia il
  ///   digiuno" alla prossima occorrenza dell'orario scelto. Si riprogramma
  ///   a ogni apertura dell'app e a ogni digiuno concluso.
  Future<void> sync(int profileId) async {
    try {
      if (!await ensureReady()) return;
      final active = await fastingRepository.getActive(profileId);
      final settings = await settingsRepository.getNotificationSettings();
      final permission = settings.notificationsEnabled
          ? await permissionGateway.getPermissionStatus()
          : null;
      final allowed =
          settings.notificationsEnabled &&
          permission == NotificationPermissionStatus.granted;
      final now = clock.now();

      ScheduledLocalNotification? desired;
      if (active != null) {
        final endAt = active.targetEndAt;
        if (allowed && endAt.isAfter(now)) {
          final hours = active.targetMinutes ~/ 60;
          final minutes = active.targetMinutes % 60;
          final target = minutes == 0 ? '$hours ore' : '$hours h $minutes min';
          desired = ScheduledLocalNotification(
            id: notificationIdFor(active.id!),
            scheduledAt: endAt,
            title: 'Digiuno completato',
            body: 'Hai raggiunto le $target di digiuno. Puoi mangiare.',
            showSnoozeAction: false,
            payload: NotificationPayloadCodec.encode(
              NotificationPayload(
                type: NotificationPayloadTypes.fasting,
                entityId: active.id!,
              ),
            ),
          );
        }
      } else {
        final minutes = await startReminderMinutes();
        if (allowed && minutes != null && minutes >= 0 && minutes < 1440) {
          var at = DateTime(
            now.year,
            now.month,
            now.day,
            minutes ~/ 60,
            minutes % 60,
          );
          if (!at.isAfter(now)) {
            at = DateTime(
              now.year,
              now.month,
              now.day + 1,
              minutes ~/ 60,
              minutes % 60,
            );
          }
          desired = ScheduledLocalNotification(
            id: startReminderIdFor(profileId),
            scheduledAt: at,
            title: 'Ora di iniziare il digiuno',
            body: 'Se te la senti, avvia il digiuno in Forge.',
            showSnoozeAction: false,
            payload: NotificationPayloadCodec.encode(
              NotificationPayload(
                type: NotificationPayloadTypes.fasting,
                entityId: profileId,
              ),
            ),
          );
        }
      }

      await _cancelOthers(desired?.id);
      if (desired == null) return;
      await scheduler.cancel(desired.id);
      await scheduler.schedule(desired);
    } on Object {
      // Alla prossima modifica, ripresa o avvio si riprova.
    }
  }

  /// Annulla subito la notifica di un digiuno concluso o eliminato.
  Future<void> cancelFor(int fastId) async {
    try {
      await scheduler.cancel(notificationIdFor(fastId));
    } on Object {
      // Nessuna conseguenza sui dati.
    }
  }

  Future<void> _cancelOthers(int? keepId) async {
    final gateway = notificationGateway;
    if (gateway is! PendingLocalNotificationReader) return;
    final reader = gateway as PendingLocalNotificationReader;
    for (final request in await reader.pending()) {
      final payload = NotificationPayloadCodec.tryDecode(request.payload);
      if (payload?.type == NotificationPayloadTypes.fasting &&
          request.id != keepId) {
        await scheduler.cancel(request.id);
      }
    }
  }
}
