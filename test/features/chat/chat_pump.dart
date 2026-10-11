import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:limit_breaker/app/theme/app_theme.dart';
import 'package:limit_breaker/features/chat/presentation/chat_screens.dart';
import 'package:limit_breaker/features/chat/presentation/group_screens.dart';
import 'package:limit_breaker/features/friends/presentation/friends_screen.dart';
import 'package:limit_breaker/features/friends/presentation/friend_progress_screen.dart';

import '../friends/friends_fake_api.dart';
import 'chat_fake_api.dart';

/// Rotas equivalentes às do app para as telas de chat.
GoRouter chatRouter(String initial) => GoRouter(
  initialLocation: initial,
  routes: [
    GoRoute(path: '/friends', builder: (_, _) => const FriendsScreen()),
    GoRoute(
      path: '/friends/:id/progress',
      builder: (_, state) =>
          FriendProgressScreen(profileId: state.pathParameters['id']!),
    ),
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
  ],
);

/// Monta o app de chat em [initial] com o [api] simulado. Ao final descarta a
/// árvore para cancelar o polling (sem timers pendentes).
Future<void> pumpChat(
  WidgetTester tester,
  FakeChatApi api,
  String initial,
  Future<void> Function(GoRouter router) body, {
  double scale = 1,
  List<Override> overrides = const [],
}) async {
  FlutterSecureStorage.setMockInitialValues({
    'local_api_session_token': 'token-sintetico',
  });
  await tester.binding.setSurfaceSize(const Size(390, 2400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final router = chatRouter(initial);
  await http.runWithClient(() async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [singleShotInvitesOverride, ...overrides],
        child: MaterialApp.router(
          theme: AppTheme.dark,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await body(router);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }, () => MockClient(api.handle));
}
