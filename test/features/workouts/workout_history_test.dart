import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:limit_breaker/features/workouts/application/history_provider.dart';
import 'package:limit_breaker/features/workouts/application/routine_providers.dart';
import 'package:limit_breaker/features/workouts/domain/total_load.dart';
import 'package:limit_breaker/features/workouts/presentation/workout_history_screen.dart';
import 'package:limit_breaker/shared/data/local_api.dart';

const _marker = 'MARCADOR_SINTETICO_RESTRITO';

Map<String, dynamic> _workout(
  String id, {
  String category = 'strength',
  String at = '2026-10-01T10:00:00Z',
}) => {
  'id': id,
  'category': category,
  'performed_at': at,
  'duration_seconds': 1200,
  'distance_meters': category == 'strength' ? null : 4000.0,
  'exercises': category == 'strength'
      ? [
          {
            'name': 'Exercicio Alfa',
            'muscleGroup': 'Peito',
            'sets': [
              {'repetitions': 8, 'loadKg': 12.5},
              {'repetitions': 6, 'loadKg': 15.0},
            ],
          },
          {
            'name': 'Exercicio Beta',
            'muscleGroup': 'Costas',
            'sets': [
              {'repetitions': 10, 'loadKg': 20.0},
            ],
          },
        ]
      : <Object>[],
};

class _HistoryApi extends LocalApi {
  List<Map<String, dynamic>> workouts = [
    _workout('older', at: '2026-09-30T10:00:00Z'),
    _workout('newer', at: '2026-10-01T10:00:00Z'),
  ];
  Object? listError;
  Object? deleteError;
  Object? restoreError;
  Object? updateError;
  Completer<void>? delayedList;
  int listCalls = 0;
  int restoreCalls = 0;
  int deleteCalls = 0;
  Map<String, Object?>? changes;
  final requests = <(String?, String?, int)>[];
  bool deleted = false;

  @override
  Future<Map<String, dynamic>> currentProfile() async => {};

  @override
  Future<Map<String, dynamic>> workoutHistory({
    String? category,
    String? before,
    int limit = 50,
  }) async {
    listCalls++;
    requests.add((category, before, limit));
    await delayedList?.future;
    if (listError != null) throw listError!;
    final matching = workouts
        .where((item) => !deleted || item['id'] != 'newer')
        .where((item) => category == null || item['category'] == category)
        .toList();
    if (before == 'page-2') {
      return {
        'items': [matching.last, matching.last],
        'next_before': null,
      };
    }
    return {
      'items': matching,
      'next_before': matching.isEmpty ? null : 'page-2',
    };
  }

  @override
  Future<Map<String, dynamic>> updateWorkout(
    String id,
    Map<String, Object?> changes,
  ) async {
    this.changes = changes;
    if (updateError != null) throw updateError!;
    final saved = {...workouts.firstWhere((item) => item['id'] == id)};
    if (changes.containsKey('category')) {
      saved['category'] = changes['category'];
    }
    if (changes.containsKey('durationSeconds')) {
      saved['duration_seconds'] = changes['durationSeconds'];
    }
    if (changes.containsKey('distanceMeters')) {
      saved['distance_meters'] = changes['distanceMeters'];
    }
    if (changes.containsKey('exercises')) {
      saved['exercises'] = changes['exercises'];
    }
    workouts = [
      for (final item in workouts)
        if (item['id'] == id) saved else item,
    ];
    return saved;
  }

  @override
  Future<void> deleteWorkout(String id) async {
    deleteCalls++;
    if (deleteError != null) throw deleteError!;
    deleted = true;
  }

  @override
  Future<Map<String, dynamic>> restoreWorkout(String id) async {
    restoreCalls++;
    if (restoreError != null) throw restoreError!;
    deleted = false;
    return workouts.firstWhere((item) => item['id'] == id);
  }
}

void _wide(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _show(
  WidgetTester tester,
  _HistoryApi api, {
  double scale = 1,
}) async {
  _wide(tester);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [workoutApiProvider.overrideWithValue(api)],
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: const WorkoutHistoryScreen(),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _openEdit(WidgetTester tester, String id) async {
  await _tap(tester, find.byKey(Key('historyItem_$id')));
  expect(find.byKey(Key('historyDetail_$id')), findsOneWidget);
  await _tap(tester, find.byKey(const Key('historyEditButton')));
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('provider ordena, filtra e deduplica páginas por before', () async {
    final api = _HistoryApi();
    final history = WorkoutHistoryController(api);
    addTearDown(history.dispose);
    await history.refresh();
    expect(history.items.map((e) => e['id']), ['newer', 'older']);
    expect(history.nextBefore, 'page-2');
    await history.loadMore();
    expect(history.items.map((e) => e['id']), ['newer', 'older']);
    expect(api.requests, [(null, null, 50), (null, 'page-2', 50)]);
    await history.refresh(filter: 'running');
    expect(history.items, isEmpty);
    expect(api.requests.last.$1, 'running');
  });

  test('provider não dispara duas páginas simultâneas', () async {
    final api = _HistoryApi();
    final history = WorkoutHistoryController(api);
    addTearDown(history.dispose);
    await history.refresh();
    api.delayedList = Completer<void>();
    final first = history.loadMore();
    final second = history.loadMore();
    expect(api.listCalls, 2);
    api.delayedList!.complete();
    await Future.wait([first, second]);
    expect(history.items, hasLength(2));
  });

  test(
    'erro ao carregar mais mantém itens e permite tentar novamente',
    () async {
      final api = _HistoryApi();
      final history = WorkoutHistoryController(api);
      addTearDown(history.dispose);
      await history.refresh();
      api.listError = const LocalApiException(_marker);
      await history.loadMore();
      expect(history.moreFailed, isTrue);
      expect(history.items.map((item) => item['id']), ['newer', 'older']);
      api.listError = null;
      await history.loadMore();
      expect(history.moreFailed, isFalse);
      expect(history.items, hasLength(2));
    },
  );

  testWidgets('lista mostra carregamento, erro, retry, vazio e filtro vazio', (
    tester,
  ) async {
    final api = _HistoryApi()
      ..delayedList = Completer<void>()
      ..listError = const LocalApiException(_marker);
    await _show(tester, api);
    expect(find.text('Carregando histórico…'), findsOneWidget);
    api.delayedList!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Não foi possível carregar o histórico.'), findsOneWidget);
    expect(find.textContaining(_marker), findsNothing);
    api.listError = null;
    api.workouts = [];
    await _tap(tester, find.byKey(const Key('historyRetryButton')));
    expect(find.text('Ainda não há treinos registrados.'), findsOneWidget);
    api.workouts = [_workout('run', category: 'running')];
    await _tap(tester, find.byKey(const Key('historyFilter_strength')));
    expect(find.textContaining('Nenhum treino de musculação'), findsOneWidget);
  });

  testWidgets('401 e 404 na lista usam texto fixo sem mensagem crua', (
    tester,
  ) async {
    final api = _HistoryApi()
      ..listError = const LocalApiException(_marker, code: 'unauthorized');
    await _show(tester, api);
    expect(find.text('Não foi possível carregar o histórico.'), findsOneWidget);
    expect(find.textContaining(_marker), findsNothing);
    api.listError = const LocalApiException(_marker, code: 'workout_not_found');
    await _tap(tester, find.byKey(const Key('historyRetryButton')));
    expect(find.text('Não foi possível carregar o histórico.'), findsOneWidget);
    expect(find.textContaining(_marker), findsNothing);
  });

  testWidgets('linha abre detalhe e carregar mais não duplica item', (
    tester,
  ) async {
    final api = _HistoryApi();
    await _show(tester, api);
    expect(find.byKey(const Key('historyItem_newer')), findsOneWidget);
    await _tap(tester, find.byKey(const Key('historyLoadMoreButton')));
    expect(find.byKey(const Key('historyItem_older')), findsOneWidget);
    await _tap(tester, find.byKey(const Key('historyItem_newer')));
    expect(find.byKey(const Key('historyDetail_newer')), findsOneWidget);
    expect(find.textContaining('Série 2: 6 repetições'), findsOneWidget);
  });

  testWidgets('edição mantém ordem das séries, adiciona e remove série', (
    tester,
  ) async {
    final api = _HistoryApi();
    await _show(tester, api);
    await _openEdit(tester, 'newer');
    final loadField = find.widgetWithText(TextField, totalLoadLabel).first;
    expect(
      tester.widget<TextField>(loadField).decoration!.helperText,
      totalLoadHelp,
    );
    expect(
      find.ancestor(
        of: loadField,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.label == totalLoadSemanticsLabel,
        ),
      ),
      findsWidgets,
    );
    final firstSet = find.text('Série 1');
    expect(firstSet, findsWidgets);
    await tester.enterText(
      find.widgetWithText(TextField, totalLoadLabel).first,
      '17,5',
    );
    await _tap(tester, find.text('Adicionar série').first);
    expect(find.text('Série 3'), findsOneWidget);
    await _tap(tester, find.text('Remover série').at(1));
    await _tap(tester, find.byKey(const Key('historySaveButton')));
    final exercises = api.changes!['exercises'] as List;
    expect((exercises.first as Map)['sets'], [
      {'repetitions': 8, 'loadKg': 17.5},
      {'repetitions': 10, 'loadKg': 0.0},
    ]);
    expect((exercises.last as Map)['name'], 'Exercicio Beta');
  });

  testWidgets('segunda série mantém repetições e carga próprias no PATCH', (
    tester,
  ) async {
    final api = _HistoryApi();
    await _show(tester, api);
    await _openEdit(tester, 'newer');
    await tester.enterText(
      find.widgetWithText(TextField, 'Repetições').at(1),
      '7',
    );
    await tester.enterText(
      find.widgetWithText(TextField, totalLoadLabel).at(1),
      '18,5',
    );
    await _tap(tester, find.byKey(const Key('historySaveButton')));
    final exercises = api.changes!['exercises'] as List;
    expect((exercises.first as Map)['sets'], [
      {'repetitions': 8, 'loadKg': 12.5},
      {'repetitions': 7, 'loadKg': 18.5},
    ]);
  });

  testWidgets('musculação altera data, duração, exercício, grupo e ordem', (
    tester,
  ) async {
    final api = _HistoryApi();
    await _show(tester, api);
    await _openEdit(tester, 'newer');
    await tester.enterText(
      find.byKey(const Key('historyPerformedAtField')),
      '2026-10-02 09:30',
    );
    await tester.enterText(
      find.byKey(const Key('historyDurationField')),
      '1800',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Nome do exercício').first,
      'Exercicio Editado',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Grupo muscular').first,
      'Ombros',
    );
    await _tap(tester, find.text('Mover para baixo').first);
    await _tap(tester, find.byKey(const Key('historySaveButton')));
    expect(
      api.changes!['performedAt'],
      DateTime(2026, 10, 2, 9, 30).toUtc().toIso8601String(),
    );
    expect(api.changes!['durationSeconds'], 1800);
    final exercises = api.changes!['exercises'] as List;
    expect((exercises.first as Map)['name'], 'Exercicio Beta');
    expect((exercises.last as Map)['name'], 'Exercicio Editado');
    expect((exercises.last as Map)['muscleGroup'], 'Ombros');
  });

  testWidgets('cardio edita pace e recalcula distância antes de salvar', (
    tester,
  ) async {
    final api = _HistoryApi()
      ..workouts = [_workout('run', category: 'running')];
    await _show(tester, api);
    await _openEdit(tester, 'run');
    await tester.enterText(find.byKey(const Key('historyPaceField')), '4:00');
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('historyDistanceField')))
          .controller!
          .text,
      '5000,00',
    );
    await _tap(tester, find.byKey(const Key('historySaveButton')));
    expect(api.changes!['distanceMeters'], 5000.0);
    expect(api.changes!.containsKey('durationSeconds'), isFalse);
    expect(api.changes!.keys, ['distanceMeters']);
  });

  testWidgets('cardio recalcula pace ao editar duração e distância', (
    tester,
  ) async {
    final api = _HistoryApi()
      ..workouts = [_workout('run', category: 'running')];
    await _show(tester, api);
    await _openEdit(tester, 'run');
    await tester.enterText(
      find.byKey(const Key('historyDurationField')),
      '1500',
    );
    await tester.enterText(
      find.byKey(const Key('historyDistanceField')),
      '5000',
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('historyPaceField')))
          .controller!
          .text,
      '5:00',
    );
    await _tap(tester, find.byKey(const Key('historySaveButton')));
    expect(api.changes!['durationSeconds'], 1500);
    expect(api.changes!['distanceMeters'], 5000.0);
  });

  testWidgets('cardio bloqueia duração não positiva e distância inválida', (
    tester,
  ) async {
    final api = _HistoryApi()
      ..workouts = [_workout('run', category: 'running')];
    await _show(tester, api);
    await _openEdit(tester, 'run');
    await tester.enterText(find.byKey(const Key('historyDurationField')), '0');
    await _tap(tester, find.byKey(const Key('historySaveButton')));
    expect(
      find.text('Informe uma duração válida de até 86400 segundos.'),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const Key('historyDurationField')),
      '1200',
    );
    await tester.enterText(find.byKey(const Key('historyDistanceField')), '-1');
    await _tap(tester, find.byKey(const Key('historySaveButton')));
    expect(find.text('Informe uma distância válida.'), findsOneWidget);
    expect(api.changes, isNull);
  });

  testWidgets('validação rejeita data, duração, distância e série inválidas', (
    tester,
  ) async {
    final api = _HistoryApi();
    await _show(tester, api);
    await _openEdit(tester, 'newer');
    await tester.enterText(
      find.byKey(const Key('historyPerformedAtField')),
      '2026-02-31 10:00',
    );
    await _tap(tester, find.byKey(const Key('historySaveButton')));
    expect(find.text('Informe uma data e hora válidas.'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('historyPerformedAtField')),
      '2026-10-01 10:00',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Repetições').first,
      '0',
    );
    await _tap(tester, find.byKey(const Key('historySaveButton')));
    expect(find.text(totalLoadSetsInvalidMessage), findsOneWidget);
    expect(api.changes, isNull);
  });

  testWidgets('falha ao salvar preserva rascunho e não mostra exceção', (
    tester,
  ) async {
    final api = _HistoryApi()..updateError = const LocalApiException(_marker);
    await _show(tester, api);
    await _openEdit(tester, 'newer');
    await tester.enterText(
      find.byKey(const Key('historyDurationField')),
      '1300',
    );
    await _tap(tester, find.byKey(const Key('historySaveButton')));
    expect(
      find.text('Não foi possível salvar as alterações. Tente novamente.'),
      findsOneWidget,
    );
    expect(find.textContaining(_marker), findsNothing);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('historyDurationField')))
          .controller!
          .text,
      '1300',
    );
  });

  testWidgets(
    'troca de musculação para corrida exige distância e descarta exercícios após confirmação',
    (tester) async {
      final api = _HistoryApi();
      await _show(tester, api);
      await _openEdit(tester, 'newer');
      await _tap(tester, find.byKey(const Key('historyCategoryField')));
      await _tap(tester, find.text('Corrida').last);
      await _tap(tester, find.byKey(const Key('historySaveButton')));
      expect(find.text('Informe uma distância válida.'), findsOneWidget);
      expect(api.changes, isNull);
      await tester.enterText(
        find.byKey(const Key('historyDistanceField')),
        '4000',
      );
      await _tap(tester, find.byKey(const Key('historySaveButton')));
      expect(find.text('Confirmar mudança de modalidade?'), findsOneWidget);
      await _tap(tester, find.text('Continuar'));
      expect(api.changes!['category'], 'running');
      expect(api.changes!['exercises'], isEmpty);
    },
  );

  testWidgets('PATCH da edição de um campo envia JSON parcial via MockClient', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      'local_api_session_token': 'token-sintetico',
    });
    _wide(tester);
    http.Request? patch;
    final item = _workout('newer');
    final client = MockClient((request) async {
      if (request.url.path == '/me') return http.Response('{}', 200);
      if (request.url.path == '/workouts' && request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'items': [item],
            'next_before': null,
          }),
          200,
        );
      }
      if (request.url.path == '/workouts/newer' && request.method == 'PATCH') {
        patch = request;
        return http.Response(
          jsonEncode({...item, 'duration_seconds': 1300}),
          200,
        );
      }
      throw StateError(
        'Rota inesperada: ${request.method} ${request.url.path}',
      );
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [workoutApiProvider.overrideWithValue(LocalApi())],
          child: const MaterialApp(home: WorkoutHistoryScreen()),
        ),
      );
      await tester.pumpAndSettle();
      await _openEdit(tester, 'newer');
      await tester.enterText(
        find.byKey(const Key('historyDurationField')),
        '1300',
      );
      await _tap(tester, find.byKey(const Key('historySaveButton')));
    }, () => client);
    expect(patch, isNotNull);
    expect(jsonDecode(patch!.body), {'durationSeconds': 1300});
  });

  testWidgets('exclusão mostra Desfazer; restore devolve linha', (
    tester,
  ) async {
    final api = _HistoryApi();
    await _show(tester, api);
    await _tap(tester, find.byKey(const Key('historyItem_newer')));
    await _tap(tester, find.byKey(const Key('historyDeleteButton')));
    await _tap(tester, find.byKey(const Key('historyConfirmDeleteButton')));
    expect(find.byKey(const Key('historyItem_newer')), findsNothing);
    expect(find.byKey(const Key('historyUndoDeleteButton')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 600));
    await _tap(tester, find.byKey(const Key('historyUndoDeleteButton')));
    expect(api.restoreCalls, 1);
    expect(find.byKey(const Key('historyItem_newer')), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const Key('historyItem_newer'))).dy,
      lessThan(
        tester.getTopLeft(find.byKey(const Key('historyItem_older'))).dy,
      ),
    );
  });

  testWidgets('falhas de exclusão e restore reconciliam linha sem marcador', (
    tester,
  ) async {
    final api = _HistoryApi()..deleteError = const LocalApiException(_marker);
    await _show(tester, api);
    await _tap(tester, find.byKey(const Key('historyItem_newer')));
    await _tap(tester, find.byKey(const Key('historyDeleteButton')));
    await _tap(tester, find.byKey(const Key('historyConfirmDeleteButton')));
    expect(find.byKey(const Key('historyDetail_newer')), findsOneWidget);
    expect(find.textContaining(_marker), findsNothing);
    api.deleteError = null;
    api.restoreError = const LocalApiException(_marker);
    await _tap(tester, find.byKey(const Key('historyDeleteButton')));
    await _tap(tester, find.byKey(const Key('historyConfirmDeleteButton')));
    await tester.pump(const Duration(milliseconds: 600));
    await _tap(tester, find.byKey(const Key('historyUndoDeleteButton')));
    expect(api.restoreCalls, 1);
    expect(find.byKey(const Key('historyItem_newer')), findsOneWidget);
    expect(find.textContaining(_marker), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('200% mantém lista e edição navegáveis sem overflow', (
    tester,
  ) async {
    final api = _HistoryApi();
    await _show(tester, api, scale: 2);
    tester.view.physicalSize = const Size(360, 800);
    await tester.pump();
    expect(tester.takeException(), isNull);
    await _openEdit(tester, 'newer');
    for (
      var i = 0;
      i < 5 && find.byKey(const Key('historySaveButton')).evaluate().isEmpty;
      i++
    ) {
      await tester.drag(find.byType(ListView).last, const Offset(0, -500));
      await tester.pump();
    }
    expect(find.byKey(const Key('historySaveButton')), findsOneWidget);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('controles principais têm alvo 48dp e linha expõe semântica', (
    tester,
  ) async {
    final api = _HistoryApi();
    await _show(tester, api);
    for (final key in [
      'historyFilter_all',
      'historyFilter_running',
      'historyLoadMoreButton',
      'historyItem_newer',
    ]) {
      expect(
        tester.getSize(find.byKey(Key(key))).height,
        greaterThanOrEqualTo(48),
        reason: key,
      );
    }
    final handle = tester.ensureSemantics();
    final data = tester.getSemantics(
      find.byKey(const Key('historyItem_newer')),
    );
    expect(data.label, contains('Musculação'));
    expect(data.getSemanticsData().actions, isNot(0));
    handle.dispose();
  });

  test(
    'LocalApi envia limit/before/filtro e PATCH JSON recebido sem rede',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'local_api_session_token': 'token-sintetico',
      });
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        return http.Response(
          request.method == 'GET'
              ? '{"items":[],"next_before":null}'
              : '{"id":"treino-1"}',
          200,
        );
      });
      await http.runWithClient(() async {
        final api = LocalApi();
        await api.workoutHistory(
          category: 'running',
          before: 'cursor-sintetico',
          limit: 7,
        );
        await api.updateWorkout('treino-1', {'durationSeconds': 120});
      }, () => client);
      expect(requests.first.url.queryParameters, {
        'limit': '7',
        'category': 'running',
        'before': 'cursor-sintetico',
      });
      expect(requests.last.method, 'PATCH');
      expect(requests.last.url.path, '/workouts/treino-1');
      expect(jsonDecode(requests.last.body), {'durationSeconds': 120});
    },
  );

  test(
    'LocalApi mantém códigos 401/404 para copy fixa na apresentação',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'local_api_session_token': 'token-sintetico',
      });
      var status = 401;
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'code': status == 401 ? 'unauthorized' : 'workout_not_found',
            'error': _marker,
          }),
          status,
        ),
      );
      await http.runWithClient(() async {
        await expectLater(
          LocalApi().workoutHistory(),
          throwsA(
            isA<LocalApiException>().having(
              (e) => e.code,
              'code',
              'unauthorized',
            ),
          ),
        );
        status = 404;
        await expectLater(
          LocalApi().updateWorkout('missing', {}),
          throwsA(
            isA<LocalApiException>().having(
              (e) => e.code,
              'code',
              'workout_not_found',
            ),
          ),
        );
      }, () => client);
    },
  );
}
