import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/motion/confetti_burst.dart';
import '../../../../core/motion/motion_widgets.dart';
import '../../../../core/motion/motion_prefs.dart';
import '../../../../domain/services/training_path.dart';
import '../../application/training_path_providers.dart';
import '../../application/training_path_service.dart';
import '../../application/training_times.dart';
import 'fixed_times_card.dart';

const _dayShort = ['Lun', 'Mar', 'Mer', 'Gio', 'Ven', 'Sab', 'Dom'];

/// Card del percorso a step in cima alla settimana.
class TrainingPathCard extends ConsumerWidget {
  const TrainingPathCard({required this.profileId, super.key});

  final int profileId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stateAsync = ref.watch(trainingPathStateProvider(profileId));
    if (stateAsync.isLoading && !stateAsync.hasValue) {
      return const SizedBox(height: 4, child: LinearProgressIndicator());
    }
    final state = stateAsync.valueOrNull;
    if (state == null) return _IntroCard(profileId: profileId);
    return _ActiveCard(profileId: profileId, state: state);
  }
}

class _IntroCard extends StatelessWidget {
  const _IntroCard({required this.profileId});

  final int profileId;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      key: const ValueKey('path-intro'),
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.stairs_outlined, color: scheme.onPrimaryContainer),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Percorso a step',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Scegli i giorni e Forge riempie ogni settimana da solo. '
              'Quando completi le attività con costanza sali di step: '
              'allenamenti più lunghi e impegnativi, camminate più lunghe.',
              style: TextStyle(color: scheme.onPrimaryContainer),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const ValueKey('path-start'),
              icon: const Icon(Icons.play_arrow),
              label: const Text('Inizia il percorso'),
              onPressed: () => _showStartSheet(context, profileId),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActiveCard extends ConsumerWidget {
  const _ActiveCard({required this.profileId, required this.state});

  final int profileId;
  final TrainingPathState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final step = state.trainingStep;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final advice = ref.watch(trainingPathAdviceProvider(profileId)).valueOrNull;
    final total = TrainingPath.steps.length;

    return Card(
      key: const ValueKey('path-card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Step ${step.number} di $total · ${step.name}',
              key: const ValueKey('path-step-title'),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (var i = 1; i <= total; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      // I segmenti fatti si riempiono uno dopo l'altro.
                      child: AnimatedFraction(
                        value: i <= step.number ? 1 : 0,
                        duration: Duration(milliseconds: 300 + i * 120),
                        builder: (context, v) => ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: v,
                            minHeight: 6,
                            color: scheme.primary,
                            backgroundColor: scheme.surfaceContainerHighest,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Ogni settimana: ${step.workoutsPerWeek} allenamenti da '
              '${step.workoutMinutes} min e ${step.walksPerWeek} camminate da '
              '${step.walkMinutes} min.',
            ),
            Text(
              'Giorni di allenamento preferiti: '
              '${(state.preferredDays.toList()..sort()).map((d) => _dayShort[d - 1]).join(', ')}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            if (advice != null)
              _AdviceBox(profileId: profileId, step: step, advice: advice),
            const SizedBox(height: 4),
            Wrap(
              spacing: 4,
              children: [
                TextButton.icon(
                  key: const ValueKey('path-days'),
                  icon: const Icon(Icons.event_repeat),
                  label: const Text('Giorni'),
                  onPressed: () =>
                      _showDaysSheet(context, ref, profileId, state),
                ),
                TextButton.icon(
                  key: const ValueKey('path-change-step'),
                  icon: const Icon(Icons.stairs_outlined),
                  label: const Text('Cambia step'),
                  onPressed: () =>
                      _showStepSheet(context, ref, profileId, state),
                ),
                TextButton.icon(
                  key: const ValueKey('path-stop'),
                  icon: const Icon(Icons.stop_circle_outlined),
                  label: const Text('Interrompi'),
                  onPressed: () => _confirmStop(context, ref, profileId),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AdviceBox extends ConsumerWidget {
  const _AdviceBox({
    required this.profileId,
    required this.step,
    required this.advice,
  });

  final int profileId;
  final TrainingStep step;
  final StepAdvice advice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final percent = advice.recentCompletion == null
        ? null
        : (advice.recentCompletion! * 100).round();
    switch (advice.kind) {
      case StepAdviceKind.readyToAdvance:
        final next = TrainingPath.step(step.number + 1);
        return _Box(
          color: scheme.tertiaryContainer,
          onColor: scheme.onTertiaryContainer,
          icon: Icons.trending_up,
          text:
              'Ottimo lavoro: $percent% delle attività fatte nelle ultime '
              'settimane. Sei pronto per lo step ${next.number} «${next.name}».',
          action: FilledButton(
            key: const ValueKey('path-advance'),
            onPressed: () => _changeStep(
              context,
              ref,
              profileId,
              next.number,
              levelUp: true,
            ),
            child: Text('Passa allo step ${next.number}'),
          ),
        );
      case StepAdviceKind.considerEasier:
        final previous = TrainingPath.step(step.number - 1);
        return _Box(
          color: scheme.surfaceContainerHighest,
          onColor: scheme.onSurfaceVariant,
          icon: Icons.trending_down,
          text:
              'Ultime settimane impegnative ($percent% fatto). Nessun '
              'problema: puoi tornare allo step ${previous.number} '
              '«${previous.name}» e risalire quando ti senti pronto.',
          action: OutlinedButton(
            key: const ValueKey('path-easier'),
            onPressed: () =>
                _changeStep(context, ref, profileId, previous.number),
            child: Text('Torna allo step ${previous.number}'),
          ),
        );
      case StepAdviceKind.keepGoing:
        final last = step.number == TrainingPath.steps.length;
        return Text(
          last
              ? 'Sei all\'ultimo step: mantieni la costanza.'
              : percent == null
              ? 'Per salire di step completa almeno l\'80% delle attività '
                    'per ${step.minWeeks} settimane.'
              : 'Ultime settimane: $percent% fatto. Per salire serve '
                    'l\'80% per ${step.minWeeks} settimane.',
          key: const ValueKey('path-advice'),
          style: Theme.of(context).textTheme.bodySmall,
        );
    }
  }
}

class _Box extends StatelessWidget {
  const _Box({
    required this.color,
    required this.onColor,
    required this.icon,
    required this.text,
    required this.action,
  });

  final Color color;
  final Color onColor;
  final IconData icon;
  final String text;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: onColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(text, style: TextStyle(color: onColor)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerRight, child: action),
        ],
      ),
    );
  }
}

/// Esegue un'azione lunga mostrando un'attesa, e l'eventuale errore.
Future<bool> _withProgress(
  BuildContext context,
  String message,
  Future<void> Function() action,
) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.of(context);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 16),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    ),
  );
  try {
    await action();
    navigator.pop();
    return true;
  } on TrainingPathException catch (e) {
    navigator.pop();
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(e.message)));
  } on Object {
    navigator.pop();
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(content: Text('Qualcosa è andato storto. Riprova.')),
      );
  }
  return false;
}

Future<void> _changeStep(
  BuildContext context,
  WidgetRef ref,
  int profileId,
  int stepNumber, {
  bool levelUp = false,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final ok = await _withProgress(
    context,
    'Preparo le schede dello step $stepNumber…',
    () => ref
        .read(trainingPathControllerProvider)
        .changeStep(profileId: profileId, stepNumber: stepNumber),
  );
  if (ok && levelUp && context.mounted) celebrate(context);
  if (ok) {
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Step $stepNumber «${TrainingPath.step(stepNumber).name}»: '
            'settimane aggiornate',
          ),
        ),
      );
  }
}

Future<void> _confirmStop(
  BuildContext context,
  WidgetRef ref,
  int profileId,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Interrompere il percorso?'),
      content: const Text(
        'Le attività del percorso da oggi in poi verranno tolte. Quelle già '
        'fatte, in corso o aggiunte da te restano, come le schede create.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Annulla'),
        ),
        TextButton(
          key: const ValueKey('path-stop-confirm'),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Interrompi'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  await _withProgress(
    context,
    'Aggiorno la settimana…',
    () => ref.read(trainingPathControllerProvider).stop(profileId),
  );
}

Widget _daysPicker(Set<int> days, ValueChanged<Set<int>> onChanged) => Wrap(
  spacing: 6,
  runSpacing: 6,
  children: [
    for (var d = 1; d <= 7; d++)
      FilterChip(
        key: ValueKey('path-day-$d'),
        label: Text(_dayShort[d - 1]),
        selected: days.contains(d),
        onSelected: (value) {
          final next = Set<int>.of(days);
          value ? next.add(d) : next.remove(d);
          onChanged(next);
        },
      ),
  ],
);

Future<void> _showStartSheet(BuildContext context, int profileId) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => _StartSheet(profileId: profileId),
  );
}

class _StartSheet extends ConsumerStatefulWidget {
  const _StartSheet({required this.profileId});

  final int profileId;

  @override
  ConsumerState<_StartSheet> createState() => _StartSheetState();
}

class _StartSheetState extends ConsumerState<_StartSheet> {
  int _step = 1;
  Set<int> _days = {1, 3, 5};
  TrainingTimes? _times;

  @override
  Widget build(BuildContext context) {
    final step = TrainingPath.step(_step);
    _times ??=
        ref.read(trainingTimesProvider).valueOrNull ??
        const TrainingTimes(workoutMinutes: 18 * 60);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Text(
            'Inizia il percorso',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          Text(
            'Da che step parti?',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          for (final s in TrainingPath.steps)
            Card(
              key: ValueKey('path-step-${s.number}'),
              color: s.number == _step
                  ? Theme.of(context).colorScheme.primaryContainer
                  : null,
              child: ListTile(
                onTap: () => setState(() => _step = s.number),
                leading: CircleAvatar(child: Text('${s.number}')),
                title: Text(s.name),
                subtitle: Text(
                  '${s.workoutsPerWeek} allenamenti da ${s.workoutMinutes} min · '
                  '${s.walksPerWeek} camminate da ${s.walkMinutes} min',
                ),
                trailing: s.number == _step
                    ? const Icon(Icons.check_circle)
                    : null,
              ),
            ),
          const SizedBox(height: 4),
          Text(
            'Se non ti alleni da tempo parti dallo step 1: si sale in fretta.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          Text(
            'In che giorni preferisci allenarti?',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          _daysPicker(_days, (d) => setState(() => _days = d)),
          const SizedBox(height: 4),
          Text(
            'Lo step ${step.number} prevede ${step.workoutsPerWeek} '
            'allenamenti: ${_days.length < step.workoutsPerWeek
                ? 'aggiungerò io i giorni mancanti'
                : _days.length > step.workoutsPerWeek
                ? 'userò i giorni più distanziati tra quelli scelti'
                : 'perfetto'}. '
            'Le camminate vanno negli altri giorni, il resto è riposo.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          Text(
            'A che ora ti alleni?',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          TimeRowsEditor(
            times: _times!,
            onChanged: (t) => setState(() => _times = t),
          ),
          Text(
            'È il tuo orario fisso: il promemoria arriva a quell\'ora. '
            'Lo cambi quando vuoi, anche per un solo giorno.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 20),
          FilledButton(
            key: const ValueKey('path-start-confirm'),
            onPressed: _days.isEmpty ? null : _start,
            child: const Text('Inizia'),
          ),
          const SizedBox(height: 4),
          Text(
            'Forge crea le schede con la tua attrezzatura. I giorni già '
            'occupati non vengono toccati.',
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Future<void> _start() async {
    ForgeHaptics.tap(context);
    final navigator = Navigator.of(context);
    final ok = await _withProgress(
      context,
      'Preparo le schede e la settimana…',
      () async {
        await ref
            .read(trainingTimesControllerProvider)
            .save(profileId: widget.profileId, next: _times!);
        await ref
            .read(trainingPathControllerProvider)
            .start(
              profileId: widget.profileId,
              stepNumber: _step,
              preferredDays: _days,
            );
      },
    );
    if (ok && mounted) navigator.pop();
  }
}

Future<void> _showDaysSheet(
  BuildContext context,
  WidgetRef ref,
  int profileId,
  TrainingPathState state,
) async {
  var days = Set<int>.of(state.preferredDays);
  final confirmed = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => StatefulBuilder(
      builder: (context, setSheet) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Giorni di allenamento',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            _daysPicker(days, (d) => setSheet(() => days = d)),
            const SizedBox(height: 8),
            const Text(
              'Le settimane da oggi in poi verranno riorganizzate. Le attività '
              'già fatte o aggiunte da te restano.',
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const ValueKey('path-days-confirm'),
              onPressed: days.isEmpty
                  ? null
                  : () => Navigator.of(sheetContext).pop(true),
              child: const Text('Salva'),
            ),
          ],
        ),
      ),
    ),
  );
  if (confirmed != true || !context.mounted) return;
  await _withProgress(
    context,
    'Riorganizzo le settimane…',
    () => ref
        .read(trainingPathControllerProvider)
        .changePreferredDays(profileId: profileId, preferredDays: days),
  );
}

Future<void> _showStepSheet(
  BuildContext context,
  WidgetRef ref,
  int profileId,
  TrainingPathState state,
) async {
  final picked = await showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Cambia step', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            for (final s in TrainingPath.steps)
              ListTile(
                key: ValueKey('path-pick-step-${s.number}'),
                leading: CircleAvatar(child: Text('${s.number}')),
                title: Text(s.name),
                subtitle: Text(s.summary),
                trailing: s.number == state.step ? const Text('attuale') : null,
                onTap: s.number == state.step
                    ? null
                    : () => Navigator.of(sheetContext).pop(s.number),
              ),
          ],
        ),
      ),
    ),
  );
  if (picked == null || !context.mounted) return;
  await _changeStep(context, ref, profileId, picked);
}
