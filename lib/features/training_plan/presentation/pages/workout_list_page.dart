import 'package:flutter/material.dart';
import '../../../../core/widgets/forge_message_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../domain/services/ready_workout_templates.dart';

import '../../../../core/routing/app_routes.dart';
import '../../../../data/repositories/repository_providers.dart';
import '../../../../data/repositories/workout_providers.dart';
import '../../../../domain/entities/workout.dart';
import '../../application/workout_editor_controller.dart';
import '../widgets/active_session_banner.dart';
import '../widgets/workout_card.dart';

/// Punto di ingresso alle schede allenamento (voce "Programma" della
/// bottom navigation). Mostra solo le schede attive del profilo corrente:
/// le schede archiviate non compaiono qui (già filtrate da
/// `watchWorkoutsProvider`, che legge `attivo = true`) — restano
/// consultabili in `ArchivedWorkoutsPage`, raggiungibile dall'azione
/// "Archiviate" in alto.
class WorkoutListPage extends ConsumerWidget {
  const WorkoutListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(currentProfileProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('I tuoi allenamenti'),
        actions: [
          IconButton(
            icon: const Icon(Icons.library_books_outlined),
            tooltip: 'Schede pronte',
            onPressed: () => context.push(AppRoutes.workoutReady),
          ),
          IconButton(
            icon: const Icon(Icons.bar_chart),
            tooltip: 'Statistiche',
            onPressed: () => context.push(AppRoutes.workoutStatistics),
          ),
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: 'Storico allenamenti',
            onPressed: () => context.push(AppRoutes.workoutHistory),
          ),
          IconButton(
            icon: const Icon(Icons.archive_outlined),
            tooltip: 'Allenamenti archiviati',
            onPressed: () => context.push(AppRoutes.workoutArchived),
          ),
        ],
      ),
      body: Column(
        children: [
          const ActiveSessionBanner(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
          ),
          if (profileAsync.valueOrNull?.id == null ||
              ref
                      .watch(
                        watchWorkoutsProvider(profileAsync.valueOrNull!.id!),
                      )
                      .valueOrNull
                      ?.isNotEmpty ==
                  true)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: _ForgeGeneratorEntryPoint(),
            ),
          Expanded(
            child: profileAsync.when(
              data: (profile) => profile?.id == null
                  ? const Center(child: CircularProgressIndicator())
                  : _WorkoutList(profileId: profile!.id!),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stackTrace) => const _ErrorState(),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(AppRoutes.workoutNew),
        icon: const Icon(Icons.add),
        label: const Text('Nuovo allenamento'),
      ),
    );
  }
}

class _WorkoutList extends ConsumerWidget {
  const _WorkoutList({required this.profileId});

  final int profileId;

  Future<void> _confirmArchive(
    BuildContext context,
    WidgetRef ref,
    Workout workout,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Archivia scheda'),
        content: Text(
          'Vuoi archiviare "${workout.name}"? Non comparirà più nell\'elenco, '
          'ma resterà salvata.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annulla'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Archivia'),
          ),
        ],
      ),
    );
    if (confirmed ?? false) {
      await ref
          .read(workoutEditorControllerProvider(workout.id!).notifier)
          .archive();
      if (!context.mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Allenamento archiviato'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workoutsAsync = ref.watch(watchWorkoutsProvider(profileId));

    return workoutsAsync.when(
      data: (workouts) {
        if (workouts.isEmpty) {
          // La card delle schede pronte scorre con il resto: fissa in alto
          // toglieva spazio sugli schermi piccoli.
          // Con lo schermo basso la card lascerebbe poco spazio ai pulsanti:
          // resta comunque l'icona «Schede pronte» in alto.
          return LayoutBuilder(
            builder: (context, constraints) => Column(
              children: [
                Expanded(
                  child: _EmptyState(
                    onCreate: () => context.push(AppRoutes.workoutNew),
                  ),
                ),
                if (constraints.maxHeight >= 520)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 8, 16, 88),
                    child: _ReadyWorkoutsEntryPoint(),
                  ),
              ],
            ),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          itemCount: workouts.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: _ReadyWorkoutsEntryPoint(),
              );
            }
            final workout = workouts[index - 1];
            return WorkoutCard(
              workout: workout,
              onOpen: () =>
                  context.push(AppRoutes.workoutDetailPath(workout.id!)),
              onEdit: () =>
                  context.push(AppRoutes.workoutEditPath(workout.id!)),
              onArchive: () => _confirmArchive(context, ref, workout),
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stackTrace) => const _ErrorState(),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return ForgeMessageState(
      title: 'Non hai ancora creato allenamenti.',
      message:
          'Forge può preparare una scheda per te. Puoi anche comporla scegliendo gli esercizi.',
      icon: Icons.fitness_center_outlined,
      action: FilledButton.icon(
        onPressed: () => context.push(AppRoutes.forgeGenerator),
        icon: const Icon(Icons.auto_awesome),
        label: const Text('Genera con Forge'),
      ),
      secondaryAction: OutlinedButton(
        onPressed: onCreate,
        child: const Text('Crea il primo allenamento'),
      ),
    );
  }
}

/// CTA evidente e distinta da "Nuovo allenamento" (Milestone 5.5, sezione
/// 3): quella crea una scheda vuota da comporre a mano, questa avvia la
/// generazione automatica tramite il Forge Engine. Nessuna delle due
/// sostituisce l'altra.
class _ForgeGeneratorEntryPoint extends StatelessWidget {
  const _ForgeGeneratorEntryPoint();

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Theme.of(context).colorScheme.primaryContainer,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => context.push(AppRoutes.forgeGenerator),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(
                Icons.bolt,
                color: Theme.of(context).colorScheme.onPrimaryContainer,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Genera con Forge',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Generazione automatica di un allenamento',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                color: Theme.of(context).colorScheme.onPrimaryContainer,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 40),
            SizedBox(height: 16),
            Text('Si è verificato un errore.', textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

/// Accesso alle schede pronte, visibile anche con l'elenco vuoto.
class _ReadyWorkoutsEntryPoint extends StatelessWidget {
  const _ReadyWorkoutsEntryPoint();

  @override
  Widget build(BuildContext context) {
    return Card(
      key: const ValueKey('ready-workouts-entry'),
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: const Icon(Icons.library_books_outlined),
        title: const Text('Schede pronte'),
        subtitle: Text(
          '${ReadyWorkoutTemplates.all.length} allenamenti già preparati, '
          'da aggiungere con un tocco',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push(AppRoutes.workoutReady),
      ),
    );
  }
}
