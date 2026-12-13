import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/motion/motion_widgets.dart';

import '../../../../core/routing/app_routes.dart';
import '../../../../data/repositories/repository_providers.dart';
import '../../../../domain/entities/user_profile.dart';
import '../../../fasting/presentation/fasting_home_card.dart';
import '../../../weekly_plan/application/training_path_providers.dart';
import '../../../training_plan/presentation/widgets/active_session_banner.dart';
import '../../../walking/presentation/widgets/walking_entry_card.dart';
import '../widgets/health_summary_card.dart';
import '../widgets/ready_workout_launcher.dart';
import '../widgets/today_planned_activities_card.dart';
import '../widgets/weekly_movement_summary.dart';

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(currentProfileProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('FORGE')),
      body: profileAsync.when(
        data: (profile) => profile == null
            ? const Center(child: CircularProgressIndicator())
            : _DashboardBody(profile: profile),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('Errore: $error')),
      ),
    );
  }
}

class _DashboardBody extends StatelessWidget {
  const _DashboardBody({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
    final profileId = profile.id!;
    final items = <Widget>[
      Text(
        'Ciao, ${profile.name}',
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      const SizedBox(height: 4),
      Text(
        'Il tuo movimento, un giorno alla volta.',
        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          fontStyle: FontStyle.italic,
        ),
      ),
      const ActiveSessionBanner(),
      TodayPlannedActivitiesCard(profileId: profileId),
      WeeklyMovementSummary(profileId: profileId),
      const SizedBox(height: 16),
      ReadyWorkoutLauncher(
        key: const ValueKey('ready-workout-launcher'),
        profileId: profileId,
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        key: const ValueKey('home-plan-workout'),
        onPressed: () => context.push(AppRoutes.weeklyPlan),
        icon: const Icon(Icons.edit_calendar_outlined),
        label: const Text('Pianifica allenamento'),
      ),
      const SizedBox(height: 16),
      WalkingEntryCard(profileId: profileId),
      const SizedBox(height: 16),
      _TrainingPathAutoFill(profileId: profileId),
      FastingHomeCard(profileId: profileId),
      const SizedBox(height: 16),
      HealthSummaryCard(profile: profile),
      const SizedBox(height: 16),
      Card(
        child: Column(
          children: [
            ListTile(
              contentPadding: const EdgeInsets.all(16),
              leading: const Icon(Icons.menu_book_outlined),
              title: const Text('Catalogo esercizi'),
              subtitle: const Text(
                '118 esercizi domestici, con filtri e progressioni',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(AppRoutes.exercises),
            ),
            const Divider(height: 1),
            ListTile(
              key: const ValueKey('home-equipment'),
              contentPadding: const EdgeInsets.all(16),
              leading: const Icon(Icons.fitness_center_outlined),
              title: const Text('Attrezzatura'),
              subtitle: const Text(
                'Cosa hai a casa: Forge la usa per scegliere gli esercizi',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(AppRoutes.equipment),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
    ];
    // Le card entrano una dopo l'altra alla prima apertura.
    var index = 0;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final item in items)
          item is SizedBox ? item : Entrance(index: index++, child: item),
      ],
    );
  }
}

/// Riempie in silenzio le settimane del percorso a step all'apertura della
/// Home, così «Oggi» mostra già l'attività prevista.
class _TrainingPathAutoFill extends ConsumerWidget {
  const _TrainingPathAutoFill({required this.profileId});

  final int profileId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(trainingPathStateProvider(profileId));
    return const SizedBox.shrink();
  }
}
