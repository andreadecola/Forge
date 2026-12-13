import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_routes.dart';
import '../../../../data/repositories/catalog_providers.dart';
import '../../../../data/repositories/forge_providers.dart' show clockProvider;
import '../../../../data/repositories/repository_providers.dart';
import '../../../../data/repositories/workout_providers.dart';
import '../../../../domain/entities/exercise.dart';
import '../../../../domain/services/ready_workout_templates.dart';
import '../../../../domain/use_cases/create_workout_from_template.dart';

/// Nomi degli esercizi del catalogo per codice, per le anteprime.
final _exerciseNamesProvider = FutureProvider<Map<String, String>>((ref) async {
  final List<Exercise> all = await ref
      .watch(exerciseRepositoryProvider)
      .getExercises();
  return {for (final e in all) e.code: e.name};
});

/// Schede pronte da copiare tra i propri allenamenti.
class ReadyWorkoutsPage extends ConsumerStatefulWidget {
  const ReadyWorkoutsPage({super.key});

  @override
  ConsumerState<ReadyWorkoutsPage> createState() => _ReadyWorkoutsPageState();
}

class _ReadyWorkoutsPageState extends ConsumerState<ReadyWorkoutsPage> {
  ReadyWorkoutEquipment? _equipment;
  int? _level;

  @override
  Widget build(BuildContext context) {
    final templates = ReadyWorkoutTemplates.all
        .where((t) => _equipment == null || t.equipment == _equipment)
        .where((t) => _level == null || t.level == _level)
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Schede pronte')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Scegli una scheda e aggiungila ai tuoi allenamenti: potrai '
            'modificarla, pianificarla e avviarla come le altre.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                key: const ValueKey('ready-filter-all'),
                label: const Text('Tutte'),
                selected: _equipment == null,
                onSelected: (_) => setState(() => _equipment = null),
              ),
              for (final e in ReadyWorkoutEquipment.values)
                ChoiceChip(
                  key: ValueKey('ready-filter-${e.name}'),
                  label: Text(e.label),
                  selected: _equipment == e,
                  onSelected: (_) => setState(() => _equipment = e),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Ogni livello'),
                selected: _level == null,
                onSelected: (_) => setState(() => _level = null),
              ),
              for (final l in const [1, 2, 3])
                ChoiceChip(
                  key: ValueKey('ready-level-$l'),
                  label: Text('Livello $l'),
                  selected: _level == l,
                  onSelected: (_) => setState(() => _level = l),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (templates.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Nessuna scheda con questi filtri.',
                textAlign: TextAlign.center,
              ),
            ),
          for (final t in templates) ...[
            _TemplateCard(template: t),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _TemplateCard extends ConsumerWidget {
  const _TemplateCard({required this.template});

  final ReadyWorkoutTemplate template;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Card(
      key: ValueKey('ready-${template.code}'),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _showPreview(context, ref, template),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(template.name, style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(template.description, style: theme.textTheme.bodySmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _Tag('${template.estimatedMinutes} min'),
                  _Tag('Livello ${template.level}'),
                  _Tag(template.goal),
                  _Tag(template.equipment.label),
                  _Tag('${template.items.length} esercizi'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: Theme.of(
          context,
        ).textTheme.labelSmall?.copyWith(color: scheme.onSecondaryContainer),
      ),
    );
  }
}

String _itemLabel(ReadyWorkoutItem item) {
  final work = item.durationSeconds != null
      ? '${item.durationSeconds} s'
      : '${item.repetitions} rip.';
  return item.sets > 1 ? '${item.sets} × $work' : work;
}

Future<void> _showPreview(
  BuildContext context,
  WidgetRef ref,
  ReadyWorkoutTemplate template,
) async {
  final add = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => Consumer(
      builder: (context, ref, _) {
        final names = ref.watch(_exerciseNamesProvider).valueOrNull ?? {};
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.75,
          maxChildSize: 0.95,
          builder: (context, controller) => ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              Text(
                template.name,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                '${template.estimatedMinutes} min circa · '
                'Livello ${template.level} · ${template.equipment.label}',
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < template.items.length; i++)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(radius: 14, child: Text('${i + 1}')),
                  title: Text(
                    names[template.items[i].exerciseCode] ??
                        template.items[i].exerciseCode,
                  ),
                  subtitle: Text(
                    '${_itemLabel(template.items[i])} · recupero '
                    '${template.items[i].restSeconds} s',
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                'Ascolta il corpo: riduci serie o ripetizioni se serve e '
                'fermati in caso di dolore.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const ValueKey('ready-add'),
                onPressed: () => Navigator.of(sheetContext).pop(true),
                icon: const Icon(Icons.add),
                label: const Text('Aggiungi ai miei allenamenti'),
              ),
            ],
          ),
        );
      },
    ),
  );
  if (add != true || !context.mounted) return;

  final profileId = ref.read(currentProfileProvider).valueOrNull?.id;
  if (profileId == null) return;
  final messenger = ScaffoldMessenger.of(context);
  try {
    final id = await CreateWorkoutFromTemplate(
      workoutRepository: ref.read(workoutRepositoryProvider),
      exerciseRepository: ref.read(exerciseRepositoryProvider),
      clock: ref.read(clockProvider),
    )(profileId: profileId, template: template);
    if (!context.mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text('«${template.name}» aggiunta ai tuoi allenamenti'),
      ),
    );
    context.pushReplacement(AppRoutes.workoutDetailPath(id));
  } on Object {
    messenger.showSnackBar(
      const SnackBar(content: Text('Impossibile aggiungere la scheda.')),
    );
  }
}
