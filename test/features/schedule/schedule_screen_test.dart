import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:limit_breaker/app/theme/app_theme.dart';
import 'package:limit_breaker/features/schedule/presentation/schedule_screen.dart';
import 'package:limit_breaker/features/workouts/application/routine_providers.dart';
import 'package:limit_breaker/shared/data/local_api.dart';

class FakeRoutineApi {
  FakeRoutineApi(this.routines);
  List<Map<String, dynamic>> routines;
  bool failList = false;
  bool failPatch = false;
  Completer<void>? gate;
  final patches = <Map<String, dynamic>>[];
  int listCalls = 0;

  Future<http.Response> handle(http.Request r) async {
    if (r.url.path == '/routines' && r.method == 'GET') {
      listCalls++;
      await gate?.future;
      if (failList) return http.Response('{"error":"x"}', 500);
      return http.Response(jsonEncode({'items': routines}), 200);
    }
    if (r.url.path.startsWith('/routines/') && r.method == 'PATCH') {
      if (failPatch) return http.Response('{"error":"x"}', 500);
      final id = r.url.pathSegments.last;
      final body = jsonDecode(r.body) as Map<String, dynamic>;
      patches.add({'id': id, ...body});
      routines = [
        for (final e in routines)
          if (e['id'] == id) {...e, 'weekdays': body['weekdays']} else e,
      ];
      return http.Response(
        jsonEncode(routines.firstWhere((e) => e['id'] == id)),
        200,
      );
    }
    throw StateError('Rota inesperada: ${r.method} ${r.url.path}');
  }
}

Future<void> run(
  WidgetTester tester,
  FakeRoutineApi server,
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
        overrides: [workoutApiProvider.overrideWithValue(LocalApi())],
        child: MaterialApp(
          theme: AppTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const ScheduleScreen(),
        ),
      ),
    );
    await body();
  }, () => MockClient(server.handle));
}

Map<String, dynamic> routine(String id, String name, List<int> days) => {
  'id': id,
  'name': name,
  'weekdays': days,
};

void main() {
  testWidgets('carregando mostra indicador', (tester) async {
    final s = FakeRoutineApi([])..gate = Completer<void>();
    await run(tester, s, () async {
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      s.gate!.complete();
      await tester.pumpAndSettle();
    });
  });

  testWidgets('erro mostra mensagem e Tentar novamente recarrega', (
    tester,
  ) async {
    final s = FakeRoutineApi([
      routine('r1', 'Rotina Alfa', [1]),
    ])..failList = true;
    await run(tester, s, () async {
      await tester.pumpAndSettle();
      expect(
        find.text('Não foi possível carregar sua agenda.'),
        findsOneWidget,
      );
      s.failList = false;
      await tester.tap(find.text('Tentar novamente'));
      await tester.pumpAndSettle();
      expect(find.text('Rotina Alfa'), findsOneWidget);
      expect(s.listCalls, 2);
    });
  });

  testWidgets('vazio mostra orientação e botão', (tester) async {
    await run(tester, FakeRoutineApi([]), () async {
      await tester.pumpAndSettle();
      expect(
        find.textContaining('ainda não tem rotinas salvas'),
        findsOneWidget,
      );
      expect(find.text('Ir para treinos'), findsOneWidget);
    });
  });

  testWidgets('adiciona rotina em um dia e envia PATCH ordenado', (
    tester,
  ) async {
    final s = FakeRoutineApi([
      routine('r1', 'Rotina Alfa', [3]),
    ]);
    await run(tester, s, () async {
      await tester.pumpAndSettle();
      expect(find.text('Rotina Alfa'), findsOneWidget);
      await tester.tap(find.text('Adicionar rotina em Segunda-feira'));
      await tester.pumpAndSettle();
      expect(find.text('Adicionar em Segunda-feira'), findsOneWidget);
      await tester.tap(find.widgetWithText(ListTile, 'Rotina Alfa'));
      await tester.pumpAndSettle();
      expect(s.patches, [
        {
          'id': 'r1',
          'weekdays': [1, 3],
        },
      ]);
      expect(find.text('Rotina Alfa'), findsNWidgets(2));
    });
  });

  testWidgets('remove rotina de um dia e envia PATCH', (tester) async {
    final s = FakeRoutineApi([
      routine('r1', 'Rotina Alfa', [1, 3]),
    ]);
    await run(tester, s, () async {
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Remover Rotina Alfa de Segunda-feira'));
      await tester.pumpAndSettle();
      expect(s.patches, [
        {
          'id': 'r1',
          'weekdays': [3],
        },
      ]);
      expect(find.text('Rotina Alfa'), findsOneWidget);
    });
  });

  testWidgets('falha ao salvar mostra aviso e mantém a agenda', (tester) async {
    final s = FakeRoutineApi([
      routine('r1', 'Rotina Alfa', [1]),
    ])..failPatch = true;
    await run(tester, s, () async {
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Remover Rotina Alfa de Segunda-feira'));
      await tester.pumpAndSettle();
      expect(
        find.text('Não foi possível salvar a agenda. Tente de novo.'),
        findsOneWidget,
      );
      expect(find.text('Rotina Alfa'), findsOneWidget);
    });
  });

  testWidgets('rotina já no dia avisa ao tentar adicionar', (tester) async {
    final s = FakeRoutineApi([
      routine('r1', 'Rotina Alfa', [1]),
    ]);
    await run(tester, s, () async {
      await tester.pumpAndSettle();
      await tester.tap(find.text('Adicionar rotina em Segunda-feira'));
      await tester.pumpAndSettle();
      expect(find.text('Todas as rotinas já estão neste dia.'), findsOneWidget);
      expect(s.patches, isEmpty);
    });
  });

  testWidgets('200% de fonte sem overflow', (tester) async {
    final s = FakeRoutineApi([
      routine('r1', 'Rotina com nome bastante comprido para quebrar linha', [
        1,
        2,
        3,
        4,
        5,
        6,
        7,
      ]),
    ]);
    await run(tester, s, () async {
      await tester.pumpAndSettle();
      expect(find.text('SEGUNDA-FEIRA'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, scale: 2);
  });
}
