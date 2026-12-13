class ScheduledLocalNotification {
  const ScheduledLocalNotification({
    required this.id,
    required this.scheduledAt,
    required this.title,
    required this.body,
    this.payload,
    this.showSnoozeAction = true,
  });

  final int id;
  final DateTime scheduledAt;
  final String title;
  final String body;
  final String? payload;

  /// Pulsante "Rinvia": utile per i promemoria delle attività, non per la
  /// fine di un digiuno.
  final bool showSnoozeAction;
}
