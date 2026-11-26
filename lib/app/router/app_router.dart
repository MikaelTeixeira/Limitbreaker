import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/achievements/presentation/achievements_screen.dart';
import '../../features/auth/presentation/access_screens.dart';
import '../../features/admin/presentation/admin_screen.dart';
import '../../features/activities/presentation/activities_screen.dart';
import '../../features/chat/presentation/chat_screens.dart';
import '../../features/chat/presentation/group_screens.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/evolution/presentation/evolution_screen.dart';
import '../../features/exercises/presentation/exercises_screen.dart';
import '../../features/friends/presentation/friend_progress_screen.dart';
import '../../features/friends/presentation/friends_screen.dart';
import '../../features/legal/presentation/terms_screen.dart';
import '../../features/onboarding/presentation/entry_screens.dart';
import '../../features/onboarding/presentation/onboarding_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/ranking/presentation/ranking_screen.dart';
import '../../features/schedule/presentation/schedule_screen.dart';
import '../../features/shell/presentation/main_shell.dart';
import '../../features/workouts/presentation/workouts_screens.dart';
import '../../features/workouts/presentation/workout_registration_screen.dart';
import '../../features/workouts/presentation/workout_detail_screen.dart';
import '../../features/workouts/presentation/suggested_workout_screen.dart';
import '../../features/workouts/presentation/workout_history_screen.dart';
import '../../shared/models/models.dart';
import 'not_found_screen.dart';

/// Fornece o roteador central com todas as rotas navegáveis do aplicativo.
final appRouterProvider = Provider<GoRouter>(
  (ref) => GoRouter(
    initialLocation: '/',
    errorBuilder: (_, _) => const NotFoundScreen(),
    routes: [
      GoRoute(path: '/', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/terms', builder: (_, _) => const TermsScreen()),
      GoRoute(path: '/admin', builder: (_, _) => const AdminScreen()),
      GoRoute(path: '/register', builder: (_, _) => const OnboardingScreen()),
      GoRoute(
        path: '/onboarding',
        builder: (_, _) => const OnboardingScreen(existingAccount: true),
      ),
      GoRoute(
        path: '/workouts',
        builder: (_, _) => const MainShell(index: 3, child: WorkoutsScreen()),
      ),
      GoRoute(
        path: '/workouts/register',
        builder: (_, state) => WorkoutRegistrationScreen(
          initialCategory: state.uri.queryParameters['category'] == 'strength'
              ? TrainingCategory.strength
              : null,
          initialExercises: state.extra is List
              ? (state.extra as List)
                    .map((item) => Map<String, dynamic>.from(item as Map))
                    .toList()
              : null,
        ),
      ),
      GoRoute(
        path: '/workouts/history',
        builder: (_, _) => const WorkoutHistoryScreen(),
      ),
      GoRoute(
        path: '/suggest-workout',
        builder: (_, _) => const SuggestedWorkoutScreen(),
      ),
      GoRoute(path: '/activities', builder: (_, _) => const ActivitiesScreen()),
      GoRoute(path: '/exercises', builder: (_, _) => const ExercisesScreen()),
      GoRoute(path: '/chats', builder: (_, _) => const ConversationsScreen()),
      GoRoute(
        path: '/chats/new-group',
        builder: (_, _) => const CreateGroupScreen(),
      ),
      GoRoute(
        path: '/chats/:id',
        builder: (_, state) =>
            ChatThreadScreen(conversationId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/chats/:id/details',
        builder: (_, state) =>
            GroupDetailsScreen(conversationId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/friends/:profileId/progress',
        builder: (_, state) =>
            FriendProgressScreen(profileId: state.pathParameters['profileId']!),
      ),
      GoRoute(path: '/schedule', builder: (_, _) => const ScheduleScreen()),
      GoRoute(path: '/evolution', builder: (_, _) => const EvolutionScreen()),
      GoRoute(
        path: '/achievements',
        builder: (_, _) => const AchievementsScreen(),
      ),
      GoRoute(
        path: '/workouts/history/:workoutId',
        builder: (_, state) =>
            WorkoutDetailScreen(workoutId: state.pathParameters['workoutId']!),
      ),
      GoRoute(
        path: '/workouts/:planId',
        builder: (_, state) =>
            WorkoutSessionScreen(planId: state.pathParameters['planId']!),
      ),
      GoRoute(
        path: '/home',
        builder: (_, _) => const MainShell(index: 0, child: DashboardScreen()),
      ),
      GoRoute(
        path: '/ranking',
        builder: (_, _) => const MainShell(index: 1, child: RankingScreen()),
      ),
      GoRoute(
        path: '/friends',
        builder: (_, _) => const MainShell(index: 2, child: FriendsScreen()),
      ),
      GoRoute(
        path: '/profile',
        builder: (_, _) => const MainShell(index: 4, child: ProfileScreen()),
      ),
    ],
  ),
);
