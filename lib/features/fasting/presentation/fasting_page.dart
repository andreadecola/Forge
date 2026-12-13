import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories/forge_providers.dart' show clockProvider;
import '../../../data/repositories/repository_providers.dart';
import '../../../domain/entities/fasting_session.dart';
import '../../../domain/services/fasting_insights.dart';
import '../application/fasting_providers.dart';
import 'fasting_actions.dart';
import 'fasting_ring.dart';
import 'fasting_ticker.dart';

/// Pagina del digiuno: stato attuale o avvio, fasi indicative, riepilogo e
/// storico modificabile.
class FastingPage extends ConsumerWidget {
  const FastingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text('Digiuno')),
      body: profile?.id == null
          ? const Center(child: CircularProgressIndicator())
          : _FastingBody(profileId: profile!.id!),
    );
  }
}

class _FastingBody extends ConsumerWidget {
  const _FastingBody({required this.profileId});

  final int profileId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(activeFastProvider(profileId)).valueOrNull;
    final history =
        ref.watch(fastingHistoryProvider(profileId)).valueOrNull ?? const [];
    return FastingTicker(
      active: active != null,
      builder: (context) {
        final now = ref.read(clockProvider).now();
        return ListView(
          key: const ValueKey('fasting-page-list'),
          padding: const EdgeInsets.all(16),
          children: [
            if (active != null)
              _ActiveFast(session: active, now: now)
            else
              _StartFast(profileId: profileId),
            const SizedBox(height: 16),
            _Stages(elapsed: active?.elapsed(now)),
            const SizedBox(height: 16),
            _StartReminderCard(profileId: profileId),
            const SizedBox(height: 16),
            _Summary(summary: FastingSummary.from(history, now)),
            const SizedBox(height: 16),
            _History(
              sessions: history.where((s) => !s.isActive).toList(),
              now: now,
            ),
          ],
        );
      },
    );
  }
}

class _ActiveFast extends ConsumerWidget {
  const _ActiveFast({required this.session, required this.now});

  final FastingSession session;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(
              'Digiuno ${session.protocol.label}',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            FastingRing(session: session, now: now, size: 200),
            const SizedBox(height: 16),
            ListTile(
              key: const ValueKey('fasting-edit-start'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.play_circle_outline),
              title: const Text('Iniziato'),
              subtitle: Text(
                FastingActions.formatClock(session.startedAt, now),
              ),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () async {
                final value = await FastingActions.pickPastTime(
                  context,
                  ref,
                  initial: session.startedAt,
                  helpText: 'Quando hai iniziato il digiuno?',
                );
                if (value == null || !context.mounted) return;
                await _save(context, ref, session.copyWith(startedAt: value));
              },
            ),
            ListTile(
              key: const ValueKey('fasting-edit-target'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.flag_outlined),
              title: Text(
                'Obiettivo ${formatFastingDuration(Duration(minutes: session.targetMinutes))}',
              ),
              subtitle: Text(
                'Fine prevista ${FastingActions.formatClock(session.targetEndAt, now)}',
              ),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () async {
                final choice = await showModalBottomSheet<_ProtocolChoice>(
                  context: context,
                  isScrollControlled: true,
                  builder: (context) => _ProtocolSheet(
                    initialProtocol: session.protocol,
                    initialMinutes: session.targetMinutes,
                  ),
                );
                if (choice == null || !context.mounted) return;
                await _save(
                  context,
                  ref,
                  session.copyWith(
                    protocol: choice.protocol,
                    targetMinutes: choice.minutes,
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              key: const ValueKey('fasting-page-end'),
              onPressed: () => FastingActions.end(context, ref, session),
              icon: const Icon(Icons.restaurant_outlined),
              label: const Text('Termina digiuno'),
            ),
            TextButton(
              key: const ValueKey('fasting-cancel'),
              onPressed: () => _confirmDelete(
                context,
                ref,
                session,
                title: 'Annullare il digiuno?',
                message:
                    'Il digiuno in corso verrà eliminato, senza salvarlo '
                    'nello storico.',
              ),
              child: const Text('Annulla digiuno'),
            ),
          ],
        ),
      ),
    );
  }
}

class _StartFast extends ConsumerStatefulWidget {
  const _StartFast({required this.profileId});

  final int profileId;

  @override
  ConsumerState<_StartFast> createState() => _StartFastState();
}

class _StartFastState extends ConsumerState<_StartFast> {
  FastingProtocol? _protocol;
  int? _customMinutes;

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(lastFastingProtocolProvider).valueOrNull;
    final protocol = _protocol ?? prefs?.protocol ?? FastingProtocol.p16_8;
    final customMinutes = _customMinutes ?? prefs?.customMinutes ?? 16 * 60;
    final minutes = protocol.fastingHours == null
        ? customMinutes
        : protocol.fastingHours! * 60;
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Inizia un digiuno', style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            _ProtocolPicker(
              protocol: protocol,
              customMinutes: customMinutes,
              onChanged: (p, m) => setState(() {
                _protocol = p;
                _customMinutes = m;
              }),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const ValueKey('fasting-page-start'),
              onPressed: () => FastingActions.start(
                context,
                ref,
                profileId: widget.profileId,
                protocol: protocol,
                targetMinutes: minutes,
              ),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(
                'Inizia ora (${formatFastingDuration(Duration(minutes: minutes))})',
              ),
            ),
            TextButton.icon(
              key: const ValueKey('fasting-page-start-earlier'),
              onPressed: () async {
                final now = ref.read(clockProvider).now();
                final startedAt = await FastingActions.pickPastTime(
                  context,
                  ref,
                  initial: now,
                  helpText: 'Quando hai iniziato il digiuno?',
                );
                if (startedAt == null || !context.mounted) return;
                await FastingActions.start(
                  context,
                  ref,
                  profileId: widget.profileId,
                  protocol: protocol,
                  targetMinutes: minutes,
                  startedAt: startedAt,
                );
              },
              icon: const Icon(Icons.history),
              label: const Text('Ho già iniziato…'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProtocolChoice {
  const _ProtocolChoice(this.protocol, this.minutes);

  final FastingProtocol protocol;
  final int minutes;
}

/// Scelta del protocollo con durata personalizzata (1–72 ore).
class _ProtocolPicker extends StatelessWidget {
  const _ProtocolPicker({
    required this.protocol,
    required this.customMinutes,
    required this.onChanged,
  });

  final FastingProtocol protocol;
  final int customMinutes;
  final void Function(FastingProtocol protocol, int customMinutes) onChanged;

  @override
  Widget build(BuildContext context) {
    final customHours = (customMinutes / 60).round().clamp(1, 72);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in FastingProtocol.values)
              ChoiceChip(
                key: ValueKey('fasting-protocol-${p.code}'),
                label: Text(p.label),
                selected: p == protocol,
                onSelected: (_) => onChanged(p, customMinutes),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(protocol.hint, style: Theme.of(context).textTheme.bodySmall),
        if (protocol == FastingProtocol.custom) ...[
          const SizedBox(height: 8),
          Text('Durata: $customHours ore'),
          Slider(
            key: const ValueKey('fasting-custom-hours'),
            value: customHours.toDouble(),
            min: 1,
            max: 72,
            divisions: 71,
            label: '$customHours h',
            onChanged: (value) => onChanged(protocol, value.round() * 60),
          ),
        ],
      ],
    );
  }
}

class _ProtocolSheet extends StatefulWidget {
  const _ProtocolSheet({
    required this.initialProtocol,
    required this.initialMinutes,
  });

  final FastingProtocol initialProtocol;
  final int initialMinutes;

  @override
  State<_ProtocolSheet> createState() => _ProtocolSheetState();
}

class _ProtocolSheetState extends State<_ProtocolSheet> {
  late FastingProtocol _protocol = widget.initialProtocol;
  late int _customMinutes = widget.initialMinutes;

  @override
  Widget build(BuildContext context) {
    final minutes = _protocol.fastingHours == null
        ? _customMinutes
        : _protocol.fastingHours! * 60;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Cambia obiettivo',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            _ProtocolPicker(
              protocol: _protocol,
              customMinutes: _customMinutes,
              onChanged: (p, m) => setState(() {
                _protocol = p;
                _customMinutes = m;
              }),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.of(
                context,
              ).pop(_ProtocolChoice(_protocol, minutes)),
              child: const Text('Salva'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stages extends StatelessWidget {
  const _Stages({required this.elapsed});

  /// `null` se nessun digiuno è in corso.
  final Duration? elapsed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = elapsed == null ? null : FastingStages.current(elapsed!);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Fasi del digiuno', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              FastingStages.disclaimer,
              key: const ValueKey('fasting-stages-disclaimer'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            for (final stage in FastingStages.all)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: Icon(
                  identical(stage, current)
                      ? Icons.radio_button_checked
                      : (elapsed != null &&
                                elapsed!.inMinutes >= stage.fromHours * 60
                            ? Icons.check_circle_outline
                            : Icons.radio_button_unchecked),
                  color: identical(stage, current)
                      ? theme.colorScheme.primary
                      : null,
                ),
                title: Text('Da circa ${stage.fromHours} h · ${stage.title}'),
                subtitle: Text(stage.description),
              ),
          ],
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.summary});

  final FastingSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget tile(String label, String value, Key key) => Expanded(
      child: Column(
        children: [
          Text(
            value,
            key: key,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(label, style: theme.textTheme.bodySmall),
        ],
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Riepilogo', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            Row(
              children: [
                tile(
                  'completati',
                  '${summary.completedCount}/${summary.totalCount}',
                  const ValueKey('fasting-summary-completed'),
                ),
                tile(
                  'giorni di fila',
                  '${summary.currentStreakDays}',
                  const ValueKey('fasting-summary-streak'),
                ),
                tile(
                  'media',
                  summary.totalCount == 0
                      ? '–'
                      : '${(summary.averageMinutes / 60).toStringAsFixed(1)} h',
                  const ValueKey('fasting-summary-average'),
                ),
                tile(
                  'il più lungo',
                  summary.totalCount == 0
                      ? '–'
                      : '${(summary.longestMinutes / 60).toStringAsFixed(1)} h',
                  const ValueKey('fasting-summary-longest'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _History extends ConsumerWidget {
  const _History({required this.sessions, required this.now});

  final List<FastingSession> sessions;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Storico', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            if (sessions.isEmpty)
              const Text(
                'Qui compariranno i digiuni conclusi.',
                key: ValueKey('fasting-history-empty'),
              )
            else
              for (final s in sessions.take(60))
                ListTile(
                  key: ValueKey('fasting-history-${s.id}'),
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    s.reachedTarget(now)
                        ? Icons.check_circle
                        : Icons.timelapse_outlined,
                    color: s.reachedTarget(now) ? Colors.green : null,
                  ),
                  title: Text(
                    '${formatFastingDuration(s.elapsed(now))} su '
                    '${formatFastingDuration(Duration(minutes: s.targetMinutes))}',
                  ),
                  subtitle: Text(
                    '${s.reachedTarget(now) ? 'Completato' : 'Interrotto'} · '
                    'finito ${FastingActions.formatClock(s.endedAt!, now)}',
                  ),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () => _editFinished(context, ref, s),
                ),
          ],
        ),
      ),
    );
  }

  Future<void> _editFinished(
    BuildContext context,
    WidgetRef ref,
    FastingSession session,
  ) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.play_circle_outline),
              title: const Text('Modifica inizio'),
              onTap: () => Navigator.of(context).pop('start'),
            ),
            ListTile(
              leading: const Icon(Icons.stop_circle_outlined),
              title: const Text('Modifica fine'),
              onTap: () => Navigator.of(context).pop('end'),
            ),
            ListTile(
              key: const ValueKey('fasting-history-delete'),
              leading: const Icon(Icons.delete_outline),
              title: const Text('Elimina'),
              onTap: () => Navigator.of(context).pop('delete'),
            ),
          ],
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    switch (action) {
      case 'start':
        final value = await FastingActions.pickPastTime(
          context,
          ref,
          initial: session.startedAt,
          helpText: 'Quando è iniziato?',
        );
        if (value == null || !context.mounted) return;
        await _save(context, ref, session.copyWith(startedAt: value));
      case 'end':
        final value = await FastingActions.pickPastTime(
          context,
          ref,
          initial: session.endedAt!,
          helpText: 'Quando è finito?',
        );
        if (value == null || !context.mounted) return;
        await _save(context, ref, session.copyWith(endedAt: () => value));
      case 'delete':
        await _confirmDelete(
          context,
          ref,
          session,
          title: 'Eliminare il digiuno?',
          message: 'Verrà tolto dallo storico.',
        );
    }
  }
}

Future<void> _save(
  BuildContext context,
  WidgetRef ref,
  FastingSession session,
) async {
  try {
    await ref.read(fastingControllerProvider).save(session);
  } on ArgumentError catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(error.message?.toString() ?? 'Valore non valido.'),
      ),
    );
  }
}

Future<void> _confirmDelete(
  BuildContext context,
  WidgetRef ref,
  FastingSession session, {
  required String title,
  required String message,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('No'),
        ),
        FilledButton(
          key: const ValueKey('fasting-delete-confirm'),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Sì, elimina'),
        ),
      ],
    ),
  );
  if (ok != true) return;
  await ref.read(fastingControllerProvider).delete(session);
}

/// Promemoria serale facoltativo per iniziare il digiuno.
class _StartReminderCard extends ConsumerWidget {
  const _StartReminderCard({required this.profileId});

  final int profileId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final minutes = ref
        .watch(lastFastingProtocolProvider)
        .valueOrNull
        ?.startReminderMinutes;
    final enabled = minutes != null;
    String label(int m) =>
        '${(m ~/ 60).toString().padLeft(2, '0')}:'
        '${(m % 60).toString().padLeft(2, '0')}';

    Future<void> save(int? value) async {
      await ref.read(fastingPreferencesStoreProvider).setStartReminder(value);
      await ref.read(fastingReminderServiceProvider).sync(profileId);
    }

    Future<void> pick() async {
      final initial = minutes ?? 20 * 60;
      final picked = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: initial ~/ 60, minute: initial % 60),
        helpText: 'Quando ricordarti di iniziare?',
      );
      if (picked == null) return;
      await save(picked.hour * 60 + picked.minute);
    }

    return Card(
      child: Column(
        children: [
          SwitchListTile(
            key: const ValueKey('fasting-start-reminder-switch'),
            title: const Text('Promemoria per iniziare'),
            subtitle: const Text(
              'Una notifica la sera, nei giorni senza digiuno in corso. '
              'Richiede le notifiche di Forge attive.',
            ),
            value: enabled,
            onChanged: (value) => value ? pick() : save(null),
          ),
          if (enabled)
            ListTile(
              key: const ValueKey('fasting-start-reminder-time'),
              leading: const Icon(Icons.access_time),
              title: const Text('Orario'),
              subtitle: Text(label(minutes)),
              trailing: const Icon(Icons.edit_outlined),
              onTap: pick,
            ),
        ],
      ),
    );
  }
}
