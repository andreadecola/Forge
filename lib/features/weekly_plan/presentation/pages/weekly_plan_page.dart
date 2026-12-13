import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/motion/motion_prefs.dart';
import '../../../../core/motion/motion_widgets.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/utils/italian_date_formatter.dart';
import '../../../../data/repositories/forge_providers.dart' show clockProvider;
import '../../../../data/repositories/repository_providers.dart';
import '../../../../domain/entities/planned_activity.dart';
import '../../../../domain/entities/planned_activity_enums.dart';
import '../../../../domain/entities/weekly_plan_summary.dart';
import '../../../../domain/services/training_path.dart';
import '../../../../domain/services/weekly_planning_date_service.dart';
import '../../../dashboard/presentation/widgets/today_planned_activities_card.dart';
import '../../application/planned_activity_providers.dart';
import '../../application/training_path_providers.dart';
import '../../application/training_path_service.dart';
import '../planned_activity_presentation.dart';
import '../widgets/fixed_times_card.dart';
import '../widgets/planned_activity_form.dart';
import '../widgets/training_path_card.dart';
import '../widgets/weekly_forge_generation_sheet.dart';
import '../widgets/workout_picker_sheet.dart';

const _weekdayNames = [
  'Lunedì',
  'Martedì',
  'Mercoledì',
  'Giovedì',
  'Venerdì',
  'Sabato',
  'Domenica',
];
const _weekdayLetters = ['L', 'M', 'M', 'G', 'V', 'S', 'D'];

/// La mia settimana: percorso a step in alto, striscia dei 7 giorni, sotto
/// il giorno scelto con ciò che c'è da fare o i pulsanti per aggiungerlo.
/// Una sola attività al giorno.
class WeeklyPlanPage extends ConsumerStatefulWidget {
  const WeeklyPlanPage({super.key});

  @override
  ConsumerState<WeeklyPlanPage> createState() => _WeeklyPlanPageState();
}

class _WeeklyPlanPageState extends ConsumerState<WeeklyPlanPage> {
  late DateTime _weekStart;
  late DateTime _selectedDay;
  bool _dayForward = true;

  DateTime get _today =>
      WeeklyPlanningDateService.atMidnight(ref.read(clockProvider).now());

  @override
  void initState() {
    super.initState();
    // Di domenica si propone già la settimana successiva.
    _weekStart = WeeklyPlanningDateService.weekStart(
      WeeklyPlanningDateService.initialPlanningWeek(_today),
    );
    _selectedDay = _today.isBefore(_weekStart) ? _weekStart : _today;
  }

  void _showWeek(DateTime weekStart) {
    setState(() {
      _weekStart = WeeklyPlanningDateService.weekStart(weekStart);
      final today = _today;
      final containsToday =
          !today.isBefore(_weekStart) &&
          today.isBefore(_weekStart.add(const Duration(days: 7)));
      _selectedDay = containsToday ? today : _weekStart;
    });
  }

  @override
  Widget build(BuildContext context) {
    final profileId = ref.watch(currentProfileProvider).valueOrNull?.id;
    if (profileId == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('La mia settimana')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final path = ref.watch(trainingPathStateProvider(profileId)).valueOrNull;
    final weekEnd = WeeklyPlanningDateService.weekEnd(_weekStart);
    final isPastWeek = weekEnd.isBefore(_today);
    final activities =
        ref
            .watch(
              plannedActivitiesForWeekProvider((
                profileId: profileId,
                weekReference: _weekStart,
              )),
            )
            .valueOrNull ??
        const <PlannedActivity>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('La mia settimana'),
        actions: [
          PopupMenuButton<_WeekMenu>(
            key: const ValueKey('week-menu'),
            tooltip: 'Altre azioni',
            onSelected: (action) =>
                _onMenu(action, profileId, activities, isPastWeek),
            itemBuilder: (context) => [
              if (!isPastWeek)
                const PopupMenuItem(
                  value: _WeekMenu.copyLastWeek,
                  child: Text('Copia dalla settimana scorsa'),
                ),
              if (!isPastWeek)
                const PopupMenuItem(
                  value: _WeekMenu.clearWeek,
                  child: Text('Svuota i giorni da fare'),
                ),
              if (path == null && !isPastWeek)
                const PopupMenuItem(
                  value: _WeekMenu.forge,
                  child: Text('Genera la settimana con Forge'),
                ),
            ],
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TrainingPathCard(profileId: profileId),
            const SizedBox(height: 12),
            FixedTimesCard(profileId: profileId),
            const SizedBox(height: 12),
            _WeekHeader(
              weekStart: _weekStart,
              weekEnd: weekEnd,
              isCurrentWeek:
                  _weekStart == WeeklyPlanningDateService.weekStart(_today),
              onPrevious: () =>
                  _showWeek(_weekStart.subtract(const Duration(days: 7))),
              onNext: () => _showWeek(_weekStart.add(const Duration(days: 7))),
              onToday: () => _showWeek(_today),
            ),
            const SizedBox(height: 8),
            _DayStrip(
              weekStart: _weekStart,
              today: _today,
              selected: _selectedDay,
              activities: activities,
              onSelect: (day) => setState(() {
                _dayForward = !day.isBefore(_selectedDay);
                _selectedDay = day;
              }),
            ),
            const SizedBox(height: 12),
            SlideSwitcher(
              contentKey: _selectedDay,
              forward: _dayForward,
              child: _DayPanel(
                profileId: profileId,
                day: _selectedDay,
                today: _today,
                weekStart: _weekStart,
                weekActivities: activities,
                path: path,
              ),
            ),
            const SizedBox(height: 12),
            _WeeklySummaryCard(
              profileId: profileId,
              weekReference: _weekStart,
              weekStart: _weekStart,
              weekEnd: weekEnd,
              today: _today,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _onMenu(
    _WeekMenu action,
    int profileId,
    List<PlannedActivity> activities,
    bool isPastWeek,
  ) async {
    switch (action) {
      case _WeekMenu.forge:
        await showWeeklyForgeGenerationSheet(
          context,
          profileId: profileId,
          weekReference: _weekStart,
        );
      case _WeekMenu.copyLastWeek:
        await _copyLastWeek(profileId, activities);
      case _WeekMenu.clearWeek:
        await _clearWeek(activities);
    }
  }

  Future<void> _copyLastWeek(
    int profileId,
    List<PlannedActivity> current,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final previousStart = _weekStart.subtract(const Duration(days: 7));
    final previous = await ref
        .read(plannedActivityRepositoryProvider)
        .getForWeek(
          profileId: profileId,
          weekStart: previousStart,
          weekEnd: WeeklyPlanningDateService.weekEnd(previousStart),
        );
    final busy = current.map((a) => a.scheduledDate).toSet();
    final controller = ref.read(plannedActivityControllerProvider);
    final times = await ref.read(trainingTimesProvider.future);
    var copied = 0;
    for (final a in previous) {
      final day = WeeklyPlanningDateService.atMidnight(
        a.scheduledDate.add(const Duration(days: 7)),
      );
      if (day.isBefore(_today) || busy.contains(day)) continue;
      try {
        await controller.addPlannedActivity(
          PlannedActivity(
            profileId: profileId,
            scheduledDate: day,
            type: a.type,
            workoutId: a.workoutId,
            plannedDurationMinutes: a.plannedDurationMinutes,
            origin: PlannedActivityOrigin.user,
            notes: a.notes,
            // Un orario scelto a mano si ricopia; altrimenti vale
            // l'orario fisso.
            reminderAt:
                a.reminderAt == null ||
                    a.reminderAt == times.at(a.type, a.scheduledDate)
                ? null
                : DateTime(
                    day.year,
                    day.month,
                    day.day,
                    a.reminderAt!.hour,
                    a.reminderAt!.minute,
                  ),
          ),
        );
        busy.add(day);
        copied++;
      } on ArgumentError {
        // Attività non più valida (es. scheda eliminata): si salta.
      }
    }
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            copied == 0
                ? 'Niente da copiare nei giorni liberi'
                : copied == 1
                ? '1 attività copiata'
                : '$copied attività copiate',
          ),
        ),
      );
  }

  Future<void> _clearWeek(List<PlannedActivity> activities) async {
    final removable = activities
        .where(
          (a) =>
              !a.scheduledDate.isBefore(_today) &&
              a.workoutSessionId == null &&
              a.walkingSessionId == null,
        )
        .toList();
    final messenger = ScaffoldMessenger.of(context);
    if (removable.isEmpty) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('Nessuna attività da togliere')),
        );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Svuotare i giorni da fare?'),
        content: Text(
          'Verranno tolte ${removable.length} attività da oggi in poi. '
          'Quelle già fatte o in corso restano.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annulla'),
          ),
          TextButton(
            key: const ValueKey('clear-week-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Svuota'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final controller = ref.read(plannedActivityControllerProvider);
    for (final a in removable) {
      try {
        await controller.deletePlannedActivity(a.id!);
      } on ArgumentError {
        // Una sessione appena collegata: resta.
      }
    }
    messenger
      ..clearSnackBars()
      ..showSnackBar(const SnackBar(content: Text('Settimana svuotata')));
  }
}

enum _WeekMenu { copyLastWeek, clearWeek, forge }

class _WeekHeader extends StatelessWidget {
  const _WeekHeader({
    required this.weekStart,
    required this.weekEnd,
    required this.isCurrentWeek,
    required this.onPrevious,
    required this.onNext,
    required this.onToday,
  });

  final DateTime weekStart;
  final DateTime weekEnd;
  final bool isCurrentWeek;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          icon: const Icon(Icons.chevron_left),
          tooltip: 'Settimana precedente',
          onPressed: onPrevious,
        ),
        Expanded(
          child: Column(
            children: [
              Text(
                formatItalianWeekRange(weekStart, weekEnd),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (!isCurrentWeek)
                TextButton(
                  key: const ValueKey('week-today'),
                  onPressed: onToday,
                  child: const Text('Torna a questa settimana'),
                ),
            ],
          ),
        ),
        IconButton(
          icon: const Icon(Icons.chevron_right),
          tooltip: 'Settimana successiva',
          onPressed: onNext,
        ),
      ],
    );
  }
}

/// Sette pallini, uno per giorno, con l'icona di cosa è previsto.
class _DayStrip extends ConsumerWidget {
  const _DayStrip({
    required this.weekStart,
    required this.today,
    required this.selected,
    required this.activities,
    required this.onSelect,
  });

  final DateTime weekStart;
  final DateTime today;
  final DateTime selected;
  final List<PlannedActivity> activities;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Builder(
              builder: (context) {
                final day = WeeklyPlanningDateService.atMidnight(
                  DateTime(weekStart.year, weekStart.month, weekStart.day + i),
                );
                final dayActivities = activities
                    .where((a) => a.scheduledDate == day)
                    .toList();
                final activity = dayActivities.firstOrNull;
                final state = activity == null
                    ? null
                    : PlannedActivityPresentation.displayState(ref, activity);
                final isSelected = day == selected;
                final isToday = day == today;
                final done = state == PlannedActivityDisplayState.completed;
                final skipped =
                    state == PlannedActivityDisplayState.skipped ||
                    state == PlannedActivityDisplayState.postponed;
                return Semantics(
                  button: true,
                  selected: isSelected,
                  label:
                      '${_weekdayNames[i]} ${day.day}'
                      '${activity == null ? ', libero' : ', ${PlannedActivityPresentation.title(activity.type)}'}'
                      '${done ? ', fatto' : ''}',
                  child: InkWell(
                    key: ValueKey('day-${i + 1}'),
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      ForgeHaptics.tap(context);
                      onSelect(day);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        children: [
                          Text(
                            _weekdayLetters[i],
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  fontWeight: isToday
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                  color: isToday ? scheme.primary : null,
                                ),
                          ),
                          const SizedBox(height: 4),
                          AnimatedScale(
                            scale: isSelected ? 1.12 : 1,
                            duration: MotionPrefs.animate(context)
                                ? MotionDurations.quick
                                : Duration.zero,
                            curve: Curves.easeOutBack,
                            child: AnimatedContainer(
                              duration: MotionPrefs.animate(context)
                                  ? MotionDurations.quick
                                  : Duration.zero,
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isSelected
                                    ? scheme.primary
                                    : done
                                    ? scheme.secondaryContainer
                                    : scheme.surfaceContainerHighest,
                                border: isToday && !isSelected
                                    ? Border.all(
                                        color: scheme.primary,
                                        width: 2,
                                      )
                                    : null,
                              ),
                              child: Center(
                                child: activity == null
                                    ? Text(
                                        '${day.day}',
                                        style: TextStyle(
                                          color: isSelected
                                              ? scheme.onPrimary
                                              : scheme.onSurfaceVariant,
                                        ),
                                      )
                                    : Icon(
                                        done
                                            ? Icons.check
                                            : PlannedActivityPresentation.icon(
                                                activity.type,
                                              ),
                                        size: 20,
                                        color: isSelected
                                            ? scheme.onPrimary
                                            : skipped
                                            ? scheme.outline
                                            : scheme.onSurface,
                                      ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            activity == null ? '' : '${day.day}',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

/// Il giorno scelto: cosa c'è da fare e le azioni, oppure i pulsanti per
/// aggiungere un'attività.
class _DayPanel extends ConsumerWidget {
  const _DayPanel({
    required this.profileId,
    required this.day,
    required this.today,
    required this.weekStart,
    required this.weekActivities,
    required this.path,
  });

  final int profileId;
  final DateTime day;
  final DateTime today;
  final DateTime weekStart;
  final List<PlannedActivity> weekActivities;
  final TrainingPathState? path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dayActivities = weekActivities
        .where((a) => a.scheduledDate == day)
        .toList();
    final isToday = day == today;
    final isPast = day.isBefore(today);
    final restByPath =
        path != null &&
        TrainingPath.layout(
              path!.trainingStep,
              path!.preferredDays,
            )[day.weekday]!.kind ==
            TrainingDayKind.rest;

    return Card(
      key: const ValueKey('day-panel'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${_weekdayNames[day.weekday - 1]} ${formatItalianDate(day)}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (isToday)
                  const Chip(
                    label: Text('Oggi'),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (dayActivities.isEmpty) ...[
              if (isPast)
                const Text('Nessuna attività in questo giorno.')
              else ...[
                Text(
                  restByPath
                      ? 'Giorno di riposo nel tuo percorso. Se vuoi, aggiungi '
                            'comunque qualcosa:'
                      : 'Giorno libero. Cosa vuoi fare?',
                  key: const ValueKey('day-empty'),
                ),
                const SizedBox(height: 12),
                _QuickAdd(profileId: profileId, day: day),
              ],
            ] else
              for (final activity in dayActivities)
                _ActivityView(
                  profileId: profileId,
                  activity: activity,
                  isToday: isToday,
                  weekStart: weekStart,
                  weekActivities: weekActivities,
                  today: today,
                ),
          ],
        ),
      ),
    );
  }
}

class _QuickAdd extends ConsumerWidget {
  const _QuickAdd({required this.profileId, required this.day});

  final int profileId;
  final DateTime day;

  Future<void> _add(
    BuildContext context,
    WidgetRef ref,
    PlannedActivity activity,
    String message,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(plannedActivityControllerProvider)
          .addPlannedActivity(activity);
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(message)));
    } on ArgumentError catch (e) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(e.message.toString())));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    PlannedActivity base(PlannedActivityType type) => PlannedActivity(
      profileId: profileId,
      scheduledDate: day,
      type: type,
      origin: PlannedActivityOrigin.user,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _BigButton(
                key: const ValueKey('quick-add-workout'),
                icon: Icons.fitness_center,
                label: 'Allenamento',
                onTap: () async {
                  final workout = await showWorkoutPickerSheet(
                    context,
                    profileId: profileId,
                  );
                  if (workout == null || !context.mounted) return;
                  await _add(
                    context,
                    ref,
                    PlannedActivity(
                      profileId: profileId,
                      scheduledDate: day,
                      type: PlannedActivityType.workout,
                      workoutId: workout.id,
                      origin: PlannedActivityOrigin.user,
                    ),
                    '«${workout.name}» aggiunto',
                  );
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _BigButton(
                key: const ValueKey('quick-add-walk'),
                icon: Icons.directions_walk,
                label: 'Camminata',
                onTap: () async {
                  final minutes = await _pickWalkMinutes(context);
                  if (minutes == null || !context.mounted) return;
                  await _add(
                    context,
                    ref,
                    PlannedActivity(
                      profileId: profileId,
                      scheduledDate: day,
                      type: PlannedActivityType.walk,
                      plannedDurationMinutes: minutes,
                      origin: PlannedActivityOrigin.user,
                    ),
                    'Camminata da $minutes minuti aggiunta',
                  );
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _BigButton(
                key: const ValueKey('quick-add-recovery'),
                icon: Icons.self_improvement,
                label: 'Riposo',
                onTap: () => _add(
                  context,
                  ref,
                  base(PlannedActivityType.recovery),
                  'Giorno di riposo segnato',
                ),
              ),
            ),
          ],
        ),
        TextButton(
          onPressed: () => context.push(AppRoutes.workoutReady),
          child: const Text('Ti serve una scheda? Guarda le schede pronte'),
        ),
      ],
    );
  }
}

Future<int?> _pickWalkMinutes(BuildContext context) {
  return showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    builder: (context) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Quanto vuoi camminare?',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in const [15, 20, 30, 45, 60])
                ActionChip(
                  key: ValueKey('walk-minutes-$m'),
                  label: Text('$m min'),
                  onPressed: () => Navigator.of(context).pop(m),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _BigButton extends StatelessWidget {
  const _BigButton({
    required this.icon,
    required this.label,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.secondaryContainer,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
          child: Column(
            children: [
              Icon(icon, color: scheme.onSecondaryContainer),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSecondaryContainer),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Un'attività del giorno con le sue azioni.
class _ActivityView extends ConsumerWidget {
  const _ActivityView({
    required this.profileId,
    required this.activity,
    required this.isToday,
    required this.weekStart,
    required this.weekActivities,
    required this.today,
  });

  final int profileId;
  final PlannedActivity activity;
  final bool isToday;
  final DateTime weekStart;
  final List<PlannedActivity> weekActivities;
  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = PlannedActivityPresentation.displayState(ref, activity);
    final started =
        state == PlannedActivityDisplayState.active ||
        state == PlannedActivityDisplayState.completed;
    final skipped =
        state == PlannedActivityDisplayState.skipped ||
        state == PlannedActivityDisplayState.postponed;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isToday && !skipped)
          PlannedActivityActionTile(
            profileId: profileId,
            activity: activity,
            prominent: true,
          )
        else
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(PlannedActivityPresentation.icon(activity.type)),
            title: Text(PlannedActivityPresentation.title(activity.type)),
            subtitle: PlannedActivityPresentation.subtitle(ref, activity),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            if (!started && activity.type != PlannedActivityType.recovery)
              TextButton.icon(
                key: const ValueKey('activity-time'),
                icon: const Icon(Icons.schedule),
                label: Text(
                  activity.reminderAt == null
                      ? 'Orario'
                      : 'Alle ${formatItalianTime(activity.reminderAt!)}',
                ),
                onPressed: () => _time(context, ref),
              ),
            if (!started)
              TextButton.icon(
                key: const ValueKey('activity-move'),
                icon: const Icon(Icons.swap_horiz),
                label: const Text('Sposta'),
                onPressed: () => _move(context, ref),
              ),
            if (!started && !skipped)
              TextButton.icon(
                key: const ValueKey('activity-skip'),
                icon: const Icon(Icons.redo),
                label: const Text('Salta'),
                onPressed: () => _status(
                  context,
                  ref,
                  'Attività saltata',
                  () => ref
                      .read(plannedActivityControllerProvider)
                      .skipPlannedActivity(activity.id!),
                ),
              ),
            if (skipped)
              TextButton.icon(
                key: const ValueKey('activity-restore'),
                icon: const Icon(Icons.undo),
                label: const Text('Rimetti nel piano'),
                onPressed: () => _status(
                  context,
                  ref,
                  'Attività rimessa nel piano',
                  () => ref
                      .read(plannedActivityControllerProvider)
                      .restorePlannedActivity(activity.id!),
                ),
              ),
            if (!started)
              TextButton.icon(
                key: const ValueKey('activity-edit'),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Cambia'),
                onPressed: () => showPlannedActivityForm(
                  context,
                  profileId: profileId,
                  initialDate: activity.scheduledDate,
                  existing: activity,
                ),
              ),
            TextButton.icon(
              key: const ValueKey('activity-delete'),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Togli'),
              onPressed: () => _delete(context, ref),
            ),
          ],
        ),
      ],
    );
  }

  /// Orario di questo solo giorno: scelto a mano, quello fisso o nessuno.
  Future<void> _time(BuildContext context, WidgetRef ref) async {
    final times = await ref.read(trainingTimesProvider.future);
    if (!context.mounted) return;
    final fixed = times.at(activity.type, activity.scheduledDate);
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('time-pick'),
              leading: const Icon(Icons.schedule),
              title: const Text('Scegli un orario per questo giorno'),
              onTap: () => Navigator.of(sheetContext).pop('pick'),
            ),
            if (fixed != null && fixed != activity.reminderAt)
              ListTile(
                key: const ValueKey('time-fixed'),
                leading: const Icon(Icons.repeat),
                title: Text(
                  'Usa l\'orario fisso (${formatItalianTime(fixed)})',
                ),
                onTap: () => Navigator.of(sheetContext).pop('fixed'),
              ),
            if (activity.reminderAt != null)
              ListTile(
                key: const ValueKey('time-none'),
                leading: const Icon(Icons.close),
                title: const Text('Nessun orario'),
                onTap: () => Navigator.of(sheetContext).pop('none'),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    DateTime? at;
    if (choice == 'fixed') at = fixed;
    if (choice == 'pick') {
      final start = activity.reminderAt ?? fixed;
      final picked = await showTimePicker(
        context: context,
        initialTime: start == null
            ? const TimeOfDay(hour: 18, minute: 0)
            : TimeOfDay.fromDateTime(start),
        helpText: 'A che ora?',
      );
      if (picked == null || !context.mounted) return;
      final d = activity.scheduledDate;
      at = DateTime(d.year, d.month, d.day, picked.hour, picked.minute);
    }
    final label = at == null
        ? 'Orario tolto'
        : 'Orario: ${formatItalianTime(at)}';
    await _status(
      context,
      ref,
      label,
      () => ref
          .read(plannedActivityControllerProvider)
          .updatePlannedActivity(activity.copyWith(reminderAt: () => at)),
    );
  }

  Future<void> _status(
    BuildContext context,
    WidgetRef ref,
    String message,
    Future<void> Function() action,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(message)));
    } on ArgumentError catch (e) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(e.message.toString())));
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Togliere questa attività?'),
        content: const Text('Il giorno tornerà libero.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annulla'),
          ),
          TextButton(
            key: const ValueKey('activity-delete-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Togli'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await _status(
      context,
      ref,
      'Attività tolta',
      () => ref
          .read(plannedActivityControllerProvider)
          .deletePlannedActivity(activity.id!),
    );
  }

  /// Sposta su un giorno libero della settimana (o un'altra data).
  Future<void> _move(BuildContext context, WidgetRef ref) async {
    final busy = weekActivities.map((a) => a.scheduledDate).toSet();
    final freeDays = [
      for (var i = 0; i < 7; i++)
        WeeklyPlanningDateService.atMidnight(
          DateTime(weekStart.year, weekStart.month, weekStart.day + i),
        ),
    ].where((d) => !d.isBefore(today) && !busy.contains(d)).toList();

    final picked = await showModalBottomSheet<DateTime>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sposta in un giorno libero',
              style: Theme.of(sheetContext).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            if (freeDays.isEmpty)
              const Text('Questa settimana non ci sono altri giorni liberi.')
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final d in freeDays)
                    ActionChip(
                      key: ValueKey('move-to-${d.weekday}'),
                      label: Text('${_weekdayNames[d.weekday - 1]} ${d.day}'),
                      onPressed: () => Navigator.of(sheetContext).pop(d),
                    ),
                ],
              ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.calendar_month),
              label: const Text('Scegli un\'altra data'),
              onPressed: () async {
                final date = await showDatePicker(
                  context: sheetContext,
                  initialDate: activity.scheduledDate.isBefore(today)
                      ? today
                      : activity.scheduledDate,
                  firstDate: today,
                  lastDate: today.add(const Duration(days: 365)),
                );
                if (date != null && sheetContext.mounted) {
                  Navigator.of(
                    sheetContext,
                  ).pop(WeeklyPlanningDateService.atMidnight(date));
                }
              },
            ),
          ],
        ),
      ),
    );
    if (picked == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final sameDay = await ref
        .read(plannedActivityRepositoryProvider)
        .getForWeek(profileId: profileId, weekStart: picked, weekEnd: picked);
    if (sameDay.any((a) => a.id != activity.id)) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'In quel giorno c\'è già un\'attività: una al giorno.',
            ),
          ),
        );
      return;
    }
    if (!context.mounted) return;
    await _status(
      context,
      ref,
      'Spostata a ${_weekdayNames[picked.weekday - 1].toLowerCase()} ${picked.day}',
      () => ref
          .read(plannedActivityControllerProvider)
          .movePlannedActivity(activity: activity, newScheduledDate: picked),
    );
  }
}

/// Riepilogo derivato della settimana (Milestone 8.7): risponde solo a
/// "com'è andata questa settimana rispetto a quello che era previsto?" —
/// mai un giudizio, un adattamento o una modifica del piano (sezione 2/3).
/// Un `FutureProvider` proprio (sezione 53): un eventuale errore nel
/// calcolo del riepilogo non deve rompere il resto di `WeeklyPlanPage`.
class _WeeklySummaryCard extends ConsumerWidget {
  const _WeeklySummaryCard({
    required this.profileId,
    required this.weekReference,
    required this.weekStart,
    required this.weekEnd,
    required this.today,
  });

  final int profileId;
  final DateTime weekReference;
  final DateTime weekStart;
  final DateTime weekEnd;
  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(
      weeklyPlanSummaryProvider((
        profileId: profileId,
        weekReference: weekReference,
      )),
    );
    return summaryAsync.when(
      // Settimana vuota (sezione 37): le 7 card giorno sottostanti già
      // mostrano "Nessuna attività pianificata" — nessuna card riepilogo
      // ridondante, mai uno "0%" vistoso.
      data: (summary) => summary.total == 0
          ? const SizedBox.shrink()
          : Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _titleFor(
                        weekStart: weekStart,
                        weekEnd: weekEnd,
                        today: today,
                      ),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _descriptionFor(
                        summary,
                        weekStart: weekStart,
                        today: today,
                      ),
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            ),
      // Nessuno spinner invadente per un riepilogo secondario: la card
      // resta assente finché non è pronta, il piano sottostante non
      // aspetta.
      loading: () => const SizedBox.shrink(),
      error: (error, _) => const SizedBox.shrink(),
    );
  }

  /// "Questa settimana" se contiene oggi, "Riepilogo" se interamente
  /// passata, "Piano della settimana" se interamente futura (sezione
  /// 34/35/36).
  static String _titleFor({
    required DateTime weekStart,
    required DateTime weekEnd,
    required DateTime today,
  }) {
    if (weekEnd.isBefore(today)) return 'Riepilogo';
    if (weekStart.isAfter(today)) return 'Piano della settimana';
    return 'Questa settimana';
  }

  static String _descriptionFor(
    WeeklyPlanSummary summary, {
    required DateTime weekStart,
    required DateTime today,
  }) {
    // Settimana futura (sezione 16/36): solo il piano previsto, mai una
    // percentuale di completamento — non c'è ancora nulla di "maturo" da
    // valutare.
    if (weekStart.isAfter(today)) {
      return '${summary.total} attività pianificate '
          '(${summary.workoutCount} allenamenti, ${summary.walkCount} '
          'camminate, ${summary.recoveryCount} recuperi)';
    }

    // Settimana corrente parziale o passata (sezione 14/15/17/39): la
    // percentuale considera solo le attività "mature" (data <= oggi) —
    // mai le attività future trattate come non completate.
    final rate = summary.matureCompletionRate;
    final buffer = StringBuffer();
    if (rate != null) {
      buffer.write(
        'Completate ${summary.matureCompleted} su ${summary.matureTotal} '
        'considerate',
      );
    } else {
      buffer.write('${summary.total} attività pianificate');
    }
    final details = <String>[
      if (summary.active > 0) '${summary.active} in corso',
      if (summary.skipped > 0) '${summary.skipped} saltate',
      if (summary.postponed > 0) '${summary.postponed} rinviate',
      if (summary.plannedRemaining > 0) '${summary.plannedRemaining} da fare',
    ];
    if (details.isNotEmpty) {
      buffer.write(' · ${details.join(', ')}');
    }
    return buffer.toString();
  }
}
