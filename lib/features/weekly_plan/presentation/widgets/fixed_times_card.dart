import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/motion/motion_prefs.dart';
import '../../application/training_path_providers.dart';
import '../../application/training_times.dart';

/// Riga sempre visibile con l'orario fisso di allenamenti e camminate.
class FixedTimesCard extends ConsumerWidget {
  const FixedTimesCard({required this.profileId, super.key});

  final int profileId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final times = ref.watch(trainingTimesProvider).valueOrNull;
    final parts = <String>[
      if (times?.workoutMinutes != null)
        'allenamento alle ${TrainingTimes.label(times!.workoutMinutes!)}',
      if (times?.walkMinutes != null)
        'camminata alle ${TrainingTimes.label(times!.walkMinutes!)}',
    ];
    final text = parts.isEmpty
        ? 'Non impostato: scegli a che ora ti alleni'
        : '${parts.first[0].toUpperCase()}${parts.join(' · ').substring(1)}';
    return Card(
      key: const ValueKey('fixed-times'),
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: const Icon(Icons.schedule),
        title: const Text('Orario fisso'),
        subtitle: Text(text, key: const ValueKey('fixed-times-text')),
        trailing: TextButton(
          key: const ValueKey('fixed-times-edit'),
          onPressed: () => showFixedTimesSheet(context, ref, profileId),
          child: Text(parts.isEmpty ? 'Imposta' : 'Cambia'),
        ),
        onTap: () => showFixedTimesSheet(context, ref, profileId),
      ),
    );
  }
}

/// Foglio per scegliere l'orario fisso. Ritorna `true` se salvato.
Future<bool> showFixedTimesSheet(
  BuildContext context,
  WidgetRef ref,
  int profileId,
) async {
  final current =
      ref.read(trainingTimesProvider).valueOrNull ?? const TrainingTimes();
  final result = await showModalBottomSheet<TrainingTimes>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _FixedTimesSheet(initial: current),
  );
  if (result == null || !context.mounted) return false;
  final messenger = ScaffoldMessenger.of(context);
  final changed = await ref
      .read(trainingTimesControllerProvider)
      .save(profileId: profileId, next: result);
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(
          changed == 0
              ? 'Orario fisso salvato'
              : 'Orario fisso salvato: aggiornate $changed attività',
        ),
      ),
    );
  return true;
}

/// Due righe con l'orario scelto e il pulsante per cambiarlo o toglierlo.
class TimeRowsEditor extends StatelessWidget {
  const TimeRowsEditor({
    required this.times,
    required this.onChanged,
    super.key,
  });

  final TrainingTimes times;
  final ValueChanged<TrainingTimes> onChanged;

  @override
  Widget build(BuildContext context) {
    Future<void> pick(bool workout) async {
      final current =
          (workout ? times.workoutMinutes : times.walkMinutes) ??
          (workout ? 18 * 60 : 8 * 60);
      final picked = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
        helpText: workout ? 'A che ora ti alleni?' : 'A che ora cammini?',
      );
      if (picked == null) return;
      final minutes = picked.hour * 60 + picked.minute;
      onChanged(
        workout
            ? TrainingTimes(
                workoutMinutes: minutes,
                walkMinutes: times.walkMinutes,
              )
            : TrainingTimes(
                workoutMinutes: times.workoutMinutes,
                walkMinutes: minutes,
              ),
      );
    }

    Widget row({
      required bool workout,
      required IconData icon,
      required String label,
      required int? minutes,
    }) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon),
        title: Text(label),
        subtitle: Text(
          minutes == null
              ? 'Nessun orario'
              : 'Alle ${TrainingTimes.label(minutes)}',
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (minutes != null)
              IconButton(
                tooltip: 'Togli orario',
                icon: const Icon(Icons.close),
                onPressed: () => onChanged(
                  workout
                      ? TrainingTimes(walkMinutes: times.walkMinutes)
                      : TrainingTimes(workoutMinutes: times.workoutMinutes),
                ),
              ),
            FilledButton.tonal(
              key: ValueKey(workout ? 'fixed-workout-time' : 'fixed-walk-time'),
              onPressed: () => pick(workout),
              child: Text(minutes == null ? 'Scegli' : 'Cambia'),
            ),
          ],
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        row(
          workout: true,
          icon: Icons.fitness_center,
          label: 'Allenamento',
          minutes: times.workoutMinutes,
        ),
        row(
          workout: false,
          icon: Icons.directions_walk,
          label: 'Camminata',
          minutes: times.walkMinutes,
        ),
      ],
    );
  }
}

class _FixedTimesSheet extends StatefulWidget {
  const _FixedTimesSheet({required this.initial});

  final TrainingTimes initial;

  @override
  State<_FixedTimesSheet> createState() => _FixedTimesSheetState();
}

class _FixedTimesSheetState extends State<_FixedTimesSheet> {
  late TrainingTimes _times = widget.initial;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Orario fisso', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          const Text(
            'Ogni attività nuova prende da sola questo orario, e il promemoria '
            'arriva a quell\'ora se le notifiche sono attive.',
          ),
          const SizedBox(height: 8),
          TimeRowsEditor(
            times: _times,
            onChanged: (t) => setState(() => _times = t),
          ),
          const SizedBox(height: 8),
          Text(
            'Vale per i giorni da oggi in poi. I giorni a cui hai dato un '
            'orario diverso restano come sono.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: const ValueKey('fixed-times-save'),
            onPressed: () {
              ForgeHaptics.tap(context);
              Navigator.of(context).pop(_times);
            },
            child: const Text('Salva'),
          ),
        ],
      ),
    );
  }
}
