class NotificationChannelConfig {
  const NotificationChannelConfig._();

  static const id = 'forge_reminders';
  static const name = 'Promemoria Forge';
  static const description = 'Promemoria locali di Forge';
  static const importance = NotificationChannelImportance.defaultImportance;
}

abstract final class NotificationPayloadTypes {
  static const plannedActivity = 'planned_activity';
  static const fasting = 'fasting';
}

enum NotificationChannelImportance { defaultImportance }
