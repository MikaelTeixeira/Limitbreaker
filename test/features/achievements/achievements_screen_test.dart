import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:limit_breaker/app/theme/app_theme.dart';
import 'package:limit_breaker/features/achievements/presentation/achievements_screen.dart';

Map<String, dynamic> _workout(String day) => {
  'id': day,
  'category': 'strength',
  'performed_at': '${day}T12:00:00',
  'exercises': <Object>[],
};

/// API simulada: 3 treinos em dias seguidos = Primeiro treino + Sequência de
/// 3 dias desbloqueados (10 pontos) e "10 treinos" em progresso (3/10).
class FakeAchievementsApi {
  List<Map<String, dynamic>> workouts = [
    _workout('2026-01-01'),
    _workout('2026-01-02'),
    _workout('2026-01-03'),
  ];
  List<Map<String, dynamic>> checkpoints = [];
  bool failWorkouts = false;
  bool failCheckpoints = false;
  bool failWrites = false;
  int workoutCalls = 0;
  final requests = <http.Request>[];
  int _seq = 0;

  Future<http.Response> handle(http.Request r) async {
    requests.add(r);
    final path = r.url.path;
    if (path == '/workouts' && r.method == 'GET') {
      workoutCalls++;
      if (failWorkouts) return http.Response('{"error":"x"}', 500);
      return http.Response(jsonEncode({'items': workouts}), 200);
    }
    if (path == '/checkpoints' && r.method == 'GET') {
      if (failCheckpoints) return http.Response('{"error":"x"}', 500);
      return http.Response(jsonEncode({'items': checkpoints}), 200);
    }
    if (failWrites && r.method != 'GET') {
      return http.Response('{"code":"validation_failed"}', 422);
    }
    if (path == '/checkpoints' && r.method == 'POST') {
      final body = jsonDecode(r.body) as Map<String, dynamic>;
      final item = {
        'id': 'cp-${_seq++}',
        'title': body['title'],
        'unit': body['unit'],
        'targetValue': body['targetValue'],
        'currentValue': 0,
        'completedAt': null,
        'createdAt': '2026-01-01T00:00:00Z',
      };
      checkpoints = [...checkpoints, item];
      return http.Response(jsonEncode(item), 201);
    }
    if (path.startsWith('/checkpoints/') && r.method == 'PATCH') {
      final id = r.url.pathSegments.last;
      final body = jsonDecode(r.body) as Map<String, dynamic>;
      checkpoints = [
        for (final c in checkpoints)
          if (c['id'] == id)
            {
              ...c,
              ...body,
              'completedAt':
                  (body['currentValue'] as num) >= (c['targetValue'] as num)
                  ? '2026-01-02T00:00:00Z'
                  : null,
            }
          else
            c,
      ];
      return http.Response(
        jsonEncode(checkpoints.firstWhere((c) => c['id'] == id)),
        200,
      );
    }
    if (path.startsWith('/checkpoints/') && r.method == 'DELETE') {
      final id = r.url.pathSegments.last;
      checkpoints = [
        for (final c in checkpoints)
          if (c['id'] != id) c,
      ];
      return http.Response('', 204);
    }
    throw StateError('Rota inesperada: ${r.method} $path');
  }
}

Future<void> run(
  WidgetTester tester,
  FakeAchievementsApi api,
  Future<void> Function() body, {
  double scale = 1,
}) async {
  FlutterSecureStorage.setMockInitialValues({
    'local_api_session_token': 'token-sintetico',
  });
  await tester.binding.setSurfaceSize(const Size(390, 4000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await http.runWithClient(() async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        child: MaterialApp(
          theme: AppTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const AchievementsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await body();
  }, () => MockClient(api.handle));
}

Map<String, dynamic> checkpoint(
  String id,
  String title, {
  num target = 100,
  num current = 0,
  String? unit = 'kg',
  String? completedAt,
}) => {
  'id': id,
  'title': title,
  'unit': unit,
  'targetValue': target,
  'currentValue': current,
  'completedAt': completedAt,
  'createdAt': '2026-01-01T00:00:00Z',
};

void main() {
  testWidgets('mostra pontos, desbloqueadas e em progresso com X/Y', (
    tester,
  ) async {
    await run(tester, FakeAchievementsApi(), () async {
      expect(find.text('10'), findsOneWidget); // 5 + 5 pontos
      expect(find.text('pontos oficiais'), findsOneWidget);
      expect(find.text('Primeiro treino'), findsOneWidget);
      expect(find.text('Sequência de 3 dias'), findsOneWidget);
      expect(find.text('OFICIAL · +5 PTS'), findsNWidgets(2));
      expect(find.text('3/10 · +10 PTS'), findsOneWidget); // 10 treinos
      expect(find.text('0/5 · +10 PTS'), findsOneWidget); // corpo completo
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('sem treinos: 0 pontos e nada desbloqueado', (tester) async {
    final api = FakeAchievementsApi()..workouts = [];
    await run(tester, api, () async {
      expect(find.text('0'), findsOneWidget);
      expect(find.text('Nenhuma conquista desbloqueada ainda'), findsOneWidget);
      expect(find.text('0/1 · +5 PTS'), findsOneWidget);
    });
  });

  testWidgets('estado vazio de checkpoints', (tester) async {
    await run(tester, FakeAchievementsApi(), () async {
      expect(find.text('Nenhum checkpoint criado'), findsOneWidget);
      expect(find.text('CRIAR CHECKPOINT'), findsOneWidget);
    });
  });

  testWidgets('lista checkpoints com progresso e concluído', (tester) async {
    final api = FakeAchievementsApi()
      ..checkpoints = [
        checkpoint('a', 'Supino 100', current: 40),
        checkpoint(
          'b',
          'Correr 5',
          target: 5,
          current: 5,
          unit: null,
          completedAt: '2026-01-02T00:00:00Z',
        ),
      ];
    await run(tester, api, () async {
      expect(find.text('Supino 100'), findsOneWidget);
      expect(find.text('40 / 100 kg'), findsOneWidget);
      expect(find.text('5 / 5 · CONCLUÍDO'), findsOneWidget);
    });
  });

  testWidgets('criar checkpoint envia POST e lista o novo item', (
    tester,
  ) async {
    final api = FakeAchievementsApi();
    await run(tester, api, () async {
      await tester.tap(find.text('CRIAR CHECKPOINT'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Título'),
        'Supino',
      );
      await tester.enterText(find.widgetWithText(TextField, 'Meta'), '100,5');
      await tester.enterText(
        find.widgetWithText(TextField, 'Unidade (opcional)'),
        'kg',
      );
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();

      final post = api.requests.firstWhere((r) => r.method == 'POST');
      expect(jsonDecode(post.body), {
        'title': 'Supino',
        'targetValue': 100.5,
        'unit': 'kg',
      });
      expect(find.text('Supino'), findsOneWidget);
      expect(find.text('0 / 100.5 kg'), findsOneWidget);
      expect(find.text('Nenhum checkpoint criado'), findsNothing);
    });
  });

  testWidgets('criar sem unidade omite o campo; validação local bloqueia', (
    tester,
  ) async {
    final api = FakeAchievementsApi();
    await run(tester, api, () async {
      await tester.tap(find.text('CRIAR CHECKPOINT'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Título'), 'a');
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(
        find.text('O título deve ter de 2 a 80 caracteres.'),
        findsOneWidget,
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Título'),
        'Corrida',
      );
      await tester.enterText(find.widgetWithText(TextField, 'Meta'), '0');
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(find.text('A meta deve ser maior que zero.'), findsOneWidget);
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);

      await tester.enterText(find.widgetWithText(TextField, 'Meta'), '10');
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      final post = api.requests.firstWhere((r) => r.method == 'POST');
      expect(jsonDecode(post.body), {'title': 'Corrida', 'targetValue': 10});
    });
  });

  testWidgets('atualizar progresso envia PATCH e marca concluído', (
    tester,
  ) async {
    final api = FakeAchievementsApi()
      ..checkpoints = [checkpoint('a', 'Supino 100', current: 40)];
    await run(tester, api, () async {
      await tester.tap(find.text('Atualizar progresso'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '100');
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();

      final patch = api.requests.firstWhere((r) => r.method == 'PATCH');
      expect(patch.url.path, '/checkpoints/a');
      expect(jsonDecode(patch.body), {'currentValue': 100.0});
      expect(find.text('100 / 100 kg · CONCLUÍDO'), findsOneWidget);
    });
  });

  testWidgets('atualizar com valor negativo é bloqueado', (tester) async {
    final api = FakeAchievementsApi()..checkpoints = [checkpoint('a', 'X1')];
    await run(tester, api, () async {
      await tester.tap(find.text('Atualizar progresso'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '-1');
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(
        find.text('Informe um valor igual ou maior que zero.'),
        findsOneWidget,
      );
      expect(api.requests.where((r) => r.method == 'PATCH'), isEmpty);
    });
  });

  testWidgets('excluir pede confirmação, envia DELETE e remove o item', (
    tester,
  ) async {
    final api = FakeAchievementsApi()
      ..checkpoints = [checkpoint('a', 'Supino 100')];
    await run(tester, api, () async {
      await tester.tap(find.text('Excluir'));
      await tester.pumpAndSettle();
      expect(find.text('Excluir checkpoint?'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(api.requests.where((r) => r.method == 'DELETE'), isEmpty);

      await tester.tap(find.text('Excluir'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Excluir'));
      await tester.pumpAndSettle();
      final del = api.requests.firstWhere((r) => r.method == 'DELETE');
      expect(del.url.path, '/checkpoints/a');
      expect(find.text('Supino 100'), findsNothing);
      expect(find.text('Nenhum checkpoint criado'), findsOneWidget);
    });
  });

  testWidgets('falha de escrita mostra aviso e mantém a lista', (tester) async {
    final api = FakeAchievementsApi()
      ..checkpoints = [checkpoint('a', 'Supino 100')]
      ..failWrites = true;
    await run(tester, api, () async {
      await tester.tap(find.text('Excluir'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Excluir'));
      await tester.pumpAndSettle();
      expect(
        find.text('Não foi possível excluir o checkpoint. Tente de novo.'),
        findsOneWidget,
      );
      expect(find.text('Supino 100'), findsOneWidget);
    });
  });

  testWidgets('erro de conquistas oficiais: Tentar novamente recarrega', (
    tester,
  ) async {
    final api = FakeAchievementsApi()..failWorkouts = true;
    await run(tester, api, () async {
      expect(
        find.text('Não foi possível carregar suas conquistas.'),
        findsOneWidget,
      );
      // Os checkpoints seguem utilizáveis.
      expect(find.text('Nenhum checkpoint criado'), findsOneWidget);
      api.failWorkouts = false;
      await tester.tap(find.text('Tentar novamente'));
      await tester.pumpAndSettle();
      expect(find.text('Primeiro treino'), findsOneWidget);
      expect(api.workoutCalls, 2);
    });
  });

  testWidgets('erro de checkpoints: Tentar novamente recarrega', (
    tester,
  ) async {
    final api = FakeAchievementsApi()..failCheckpoints = true;
    await run(tester, api, () async {
      expect(
        find.text('Não foi possível carregar seus checkpoints.'),
        findsOneWidget,
      );
      api.failCheckpoints = false;
      api.checkpoints = [checkpoint('a', 'Supino 100')];
      await tester.tap(find.text('Tentar novamente'));
      await tester.pumpAndSettle();
      expect(find.text('Supino 100'), findsOneWidget);
    });
  });

  testWidgets('200% de fonte sem overflow (incluindo diálogo)', (tester) async {
    final api = FakeAchievementsApi()
      ..checkpoints = [
        checkpoint(
          'a',
          'Checkpoint com título bastante comprido para quebrar linha',
          current: 40,
          unit: 'quilogramas',
        ),
      ];
    await run(tester, api, () async {
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('CRIAR CHECKPOINT'));
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .ancestor(
              of: find.text('CRIAR CHECKPOINT'),
              matching: find.byType(ListTile),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Criar checkpoint'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, scale: 2);
  });
}
