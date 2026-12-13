import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/repositories/repository_providers.dart';
import '../../features/dashboard/presentation/pages/dashboard_page.dart';
import '../../features/equipment/presentation/pages/my_equipment_page.dart';
import '../../features/exercises/presentation/pages/exercise_catalog_page.dart';
import '../../features/exercises/presentation/pages/exercise_detail_page.dart';
import '../../features/fasting/presentation/fasting_page.dart';
import '../../features/onboarding/presentation/pages/onboarding_page.dart';
import '../../features/pressure/presentation/pages/pressure_page.dart';
import '../../features/progress/presentation/pages/progress_page.dart';
import '../../features/settings/presentation/pages/profile_page.dart';
import '../../features/training_plan/presentation/pages/archived_workouts_page.dart';
import '../../features/training_plan/presentation/pages/ready_workouts_page.dart';
import '../../features/training_plan/presentation/pages/create_workout_page.dart';
import '../../features/training_plan/presentation/pages/exercise_picker_page.dart';
import '../../features/training_plan/presentation/pages/forge_generator_page.dart';
import '../../features/training_plan/presentation/pages/forge_workout_preview_page.dart';
import '../../features/training_plan/presentation/pages/program_page.dart';
import '../../features/training_plan/presentation/pages/workout_detail_page.dart';
import '../../features/training_plan/presentation/pages/workout_edit_page.dart';
import '../../features/training_plan/presentation/pages/workout_history_detail_page.dart';
import '../../features/training_plan/presentation/pages/workout_history_page.dart';
import '../../features/training_plan/presentation/pages/workout_list_page.dart';
import '../../features/training_plan/presentation/pages/workout_session_page.dart';
import '../../features/training_plan/presentation/pages/workout_statistics_page.dart';
import '../../features/walking/presentation/pages/walking_session_page.dart';
import '../../features/weekly_plan/presentation/pages/weekly_plan_page.dart';
import '../../features/weekly_plan/presentation/pages/planned_activity_detail_page.dart';
import '../../features/walking/presentation/pages/walking_history_detail_page.dart';
import '../../features/walking/presentation/pages/walking_history_page.dart';
import '../../features/walking/presentation/pages/walking_statistics_page.dart';
import 'app_routes.dart';
import 'app_shell.dart';

/// Router applicativo. Il redirect verso /onboarding legge lo stato
/// `onboardingCompleted` dal repository settings a ogni navigazione: non
/// dipende da uno stato in memoria, quindi resta corretto anche al primo
/// avvio dell'app.
final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.dashboard,
    redirect: (context, state) async {
      final onboardingCompleted = await ref
          .read(settingsRepositoryProvider)
          .isOnboardingCompleted();
      final goingToOnboarding = state.matchedLocation == AppRoutes.onboarding;

      if (!onboardingCompleted && !goingToOnboarding) {
        return AppRoutes.onboarding;
      }
      if (onboardingCompleted && goingToOnboarding) {
        return AppRoutes.dashboard;
      }
      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (context, state) => const OnboardingPage(),
      ),
      GoRoute(
        path: AppRoutes.pressure,
        builder: (context, state) => const PressurePage(),
      ),
      GoRoute(
        path: AppRoutes.fasting,
        builder: (context, state) => const FastingPage(),
      ),
      GoRoute(
        path: AppRoutes.equipment,
        builder: (context, state) => const MyEquipmentPage(),
      ),
      GoRoute(
        path: AppRoutes.exercises,
        builder: (context, state) => const ExerciseCatalogPage(),
      ),
      GoRoute(
        path: AppRoutes.exerciseDetail,
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          if (id == null) {
            return Scaffold(
              appBar: AppBar(title: const Text('Dettaglio esercizio')),
              body: const Center(
                child: Text('Identificativo esercizio non valido.'),
              ),
            );
          }
          return ExerciseDetailPage(exerciseId: id);
        },
      ),
      // Rotte scheda allenamento: piatte come `/exercises`/`/exercises/:id`
      // (non annidate sotto `/workouts`) — un GoRoute con figli valuta il
      // proprio `redirect` anche per i figli, quindi un redirect su
      // `/workouts` da solo finirebbe per intercettare anche
      // `/workouts/new` ecc. Qui `/workouts` ha semplicemente la stessa
      // pagina della voce "Programma" della bottom navigation.
      GoRoute(
        path: AppRoutes.workouts,
        builder: (context, state) => const WorkoutListPage(),
      ),
      GoRoute(
        path: AppRoutes.workoutNew,
        builder: (context, state) => const CreateWorkoutPage(),
      ),
      // Deve precedere `workoutDetail` (`/workouts/:id`): con rotte piatte
      // il primo match vince, e senza questa il segmento letterale
      // "archived" verrebbe interpretato come un `:id` non valido.
      GoRoute(
        path: AppRoutes.workoutArchived,
        builder: (context, state) => const ArchivedWorkoutsPage(),
      ),
      GoRoute(
        path: AppRoutes.workoutReady,
        builder: (context, state) => const ReadyWorkoutsPage(),
      ),
      // Devono precedere `workoutDetail` (`/workouts/:id`), stesso motivo
      // di `workoutArchived` sopra: con rotte piatte il primo match vince.
      GoRoute(
        path: AppRoutes.workoutHistory,
        builder: (context, state) => const WorkoutHistoryPage(),
      ),
      GoRoute(
        path: AppRoutes.workoutHistoryDetail,
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['sessionId'] ?? '');
          if (id == null) return const _InvalidWorkoutIdPage();
          return WorkoutHistoryDetailPage(sessionId: id);
        },
      ),
      GoRoute(
        path: AppRoutes.workoutStatistics,
        builder: (context, state) => const WorkoutStatisticsPage(),
      ),
      GoRoute(
        path: AppRoutes.workoutDetail,
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          if (id == null) return const _InvalidWorkoutIdPage();
          return WorkoutDetailPage(workoutId: id);
        },
      ),
      GoRoute(
        path: AppRoutes.workoutEdit,
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          if (id == null) return const _InvalidWorkoutIdPage();
          return WorkoutEditPage(workoutId: id);
        },
      ),
      GoRoute(
        path: AppRoutes.workoutExercisePicker,
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          if (id == null) return const _InvalidWorkoutIdPage();
          return ExercisePickerPage(workoutId: id);
        },
      ),
      // Fuori dalla StatefulShellRoute (bottom navigation) come le altre
      // rotte scheda: la sessione guidata non deve mostrare la barra di
      // navigazione principale.
      GoRoute(
        path: AppRoutes.workoutSession,
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          if (id == null) return const _InvalidWorkoutIdPage();
          return WorkoutSessionPage(workoutId: id);
        },
      ),
      // Rotte del generatore Forge (Milestone 5.5): piatte come le altre
      // rotte scheda, fuori dalla bottom navigation — configurazione e
      // anteprima non sono voci della StatefulShellRoute.
      GoRoute(
        path: AppRoutes.forgeGenerator,
        builder: (context, state) => const ForgeGeneratorPage(),
      ),
      GoRoute(
        path: AppRoutes.forgePreview,
        builder: (context, state) => const ForgeWorkoutPreviewPage(),
      ),
      // Piano Settimanale (Milestone 8.2): rotta piatta come le altre rotte
      // scheda, fuori dalla bottom navigation — nessuna quinta destinazione,
      // raggiungibile da un'azione dedicata in Home (sezione 6/7).
      // Sessione walking fuori dalla bottom navigation, come la sessione
      // allenamento: è una modalità runtime, non una sezione principale.
      GoRoute(
        path: AppRoutes.walkingHistory,
        builder: (context, state) => const WalkingHistoryPage(),
      ),
      GoRoute(
        path: AppRoutes.walkingHistoryDetail,
        builder: (context, state) {
          final id = int.tryParse(
            state.pathParameters['walkingSessionId'] ?? '',
          );
          if (id == null) return const _InvalidWalkingIdPage();
          return WalkingHistoryDetailPage(sessionId: id);
        },
      ),
      GoRoute(
        path: AppRoutes.walkingStatistics,
        builder: (context, state) => const WalkingStatisticsPage(),
      ),
      GoRoute(
        path: AppRoutes.walkingSession,
        builder: (context, state) => const WalkingSessionPage(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.dashboard,
                builder: (context, state) => const DashboardPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.program,
                builder: (context, state) => const ProgramPage(),
              ),
              // Il Piano e una destinazione della sezione principale
              // Programma: tenerlo nello stesso branch preserva AppShell e
              // NavigationBar anche quando si arriva da una notifica.
              GoRoute(
                path: AppRoutes.weeklyPlan,
                builder: (context, state) => const WeeklyPlanPage(),
              ),
              GoRoute(
                path: AppRoutes.plannedActivity,
                builder: (context, state) => PlannedActivityDetailPage(
                  activityId:
                      int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
                  chooseReminder:
                      state.uri.queryParameters['reminder'] == 'snooze',
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.progress,
                builder: (context, state) => const ProgressPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                builder: (context, state) => const ProfilePage(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

class _InvalidWorkoutIdPage extends StatelessWidget {
  const _InvalidWorkoutIdPage();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scheda allenamento')),
      body: const Center(child: Text('Identificativo scheda non valido.')),
    );
  }
}

class _InvalidWalkingIdPage extends StatelessWidget {
  const _InvalidWalkingIdPage();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Storico camminate')),
      body: const Center(child: Text('Identificativo camminata non valido.')),
    );
  }
}
