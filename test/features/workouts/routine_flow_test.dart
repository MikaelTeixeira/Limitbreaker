import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:limit_breaker/features/workouts/application/routine_providers.dart';
import 'package:limit_breaker/features/workouts/domain/total_load.dart';
import 'package:limit_breaker/features/workouts/presentation/routine_home_section.dart';
import 'package:limit_breaker/features/workouts/presentation/workout_registration_screen.dart';
import 'package:limit_breaker/features/workouts/presentation/workouts_screens.dart';
import 'package:limit_breaker/shared/data/local_api.dart';
import 'package:limit_breaker/shared/models/models.dart';
import 'package:limit_breaker/shared/repositories/repositories.dart';

const _marker = 'MARCADOR_RESTRITO_TESTE';
final _snapshot = <String, dynamic>{
  'id': 'treino-1',
  'exercises': [
    {
      'name': 'Exercício Alfa',
      'muscleGroup': 'Peito',
      'sets': [
        {'repetitions': 8, 'loadKg': 12.5},
        {'repetitions': 6, 'loadKg': 15.0},
      ],
    },
    {
      'name': 'Exercício Beta',
      'muscleGroup': 'Costas',
      'sets': [
        {'repetitions': 10, 'loadKg': 20.0},
      ],
    },
  ],
};

class _FakeApi extends LocalApi {
  Map<String, dynamic>? last = _snapshot;
  List<Map<String, dynamic>> routines = [
    {
      'id': 'rotina-1',
      'name': 'Rotina Alfa',
      'exercises': _snapshot['exercises'],
    },
  ];
  Future<Map<String, dynamic>?>? delayedLast;
  Future<List<Map<String, dynamic>>>? delayedRoutines;
  Object? lastError;
  Object? routinesError;
  Object? createError;
  Object? saveError;
  Object? renameError;
  Object? deleteError;
  Object? restoreError;
  int lastCalls = 0;
  int routineCalls = 0;
  int restoreCalls = 0;
  int createCalls = 0;
  Map<String, Object?>? workoutPayload;
  String? savedWorkoutId;
  String? savedName;

  @override
  Future<Map<String, dynamic>?> lastStrengthWorkout() async {
    lastCalls++;
    if (lastError != null) throw lastError!;
    return delayedLast ?? last;
  }

  @override
  Future<List<Map<String, dynamic>>> listRoutines() async {
    routineCalls++;
    if (routinesError != null) throw routinesError!;
    return delayedRoutines ?? routines;
  }

  @override
  Future<String> createWorkout(Map<String, Object?> payload) async {
    createCalls++;
    workoutPayload = payload;
    if (createError != null) throw createError!;
    return 'novo-treino';
  }

  @override
  Future<Map<String, dynamic>> saveRoutineFromWorkout(
    String workoutId,
    String name,
  ) async {
    savedWorkoutId = workoutId;
    savedName = name;
    if (saveError != null) throw saveError!;
    return {'id': 'nova-rotina'};
  }

  @override
  Future<Map<String, dynamic>> renameRoutine(String id, String name) async {
    if (renameError != null) throw renameError!;
    return {'id': id, 'name': name};
  }

  @override
  Future<void> deleteRoutine(String id) async {
    if (deleteError != null) throw deleteError!;
  }

  @override
  Future<Map<String, dynamic>> restoreRoutine(String id) async {
    restoreCalls++;
    if (restoreError != null) throw restoreError!;
    return {'id': id};
  }
}

GoRouter _router() => GoRouter(
  initialLocation: '/workouts',
  routes: [
    GoRoute(
      path: '/workouts',
      builder: (_, _) => const Scaffold(
        body: SingleChildScrollView(child: RoutineHomeSection()),
      ),
    ),
    GoRoute(
      path: '/workouts/register',
      builder: (_, state) => WorkoutRegistrationScreen(
        initialCategory: TrainingCategory.strength,
        initialExercises: state.extra is List
            ? (state.extra as List)
                  .map((item) => Map<String, dynamic>.from(item as Map))
                  .toList()
            : null,
      ),
    ),
  ],
);

Future<GoRouter> _showHome(WidgetTester tester, _FakeApi api) async {
  _largeViewport(tester);
  final router = _router();
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [workoutApiProvider.overrideWithValue(api)],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

void _largeViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _delete(WidgetTester tester) async {
  await _tap(tester, find.byKey(const Key('routineMenu_rotina-1')));
  await _tap(tester, find.text('Excluir rotina'));
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('Treinos põe repetição e rotinas salvas antes das sugestões', (
    tester,
  ) async {
    _largeViewport(tester);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          workoutApiProvider.overrideWithValue(_FakeApi()),
          workoutPlansProvider.overrideWith((ref) async => <WorkoutPlan>[]),
          workoutSessionsProvider.overrideWith(
            (ref) async => <WorkoutSession>[],
          ),
        ],
        child: const MaterialApp(home: WorkoutsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('repeatLastWorkoutButton')), findsOneWidget);
    expect(find.byKey(const Key('startRoutine_rotina-1')), findsOneWidget);
    final labels = tester
        .widgetList<Text>(find.byType(Text))
        .map((e) => e.data)
        .toList();
    expect(
      labels.indexOf('MINHAS ROTINAS'),
      lessThan(labels.indexOf('ROTINAS SUGERIDAS')),
    );
    expect(
      labels.indexOf('ROTINAS SUGERIDAS'),
      lessThan(labels.indexOf('REGISTRAR')),
    );
    expect(labels.indexOf('REGISTRAR'), lessThan(labels.indexOf('HISTÓRICO')));
  });

  testWidgets(
    'repetir preenche exercícios e séries na ordem; cargas editáveis',
    (tester) async {
      final api = _FakeApi();
      await _showHome(tester, api);
      await _tap(tester, find.byKey(const Key('repeatLastWorkoutButton')));
      expect(find.byType(WorkoutRegistrationScreen), findsOneWidget);
      expect(api.lastCalls, 2);
      final names = tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data)
          .toList();
      expect(
        names.indexOf('Exercício Alfa'),
        lessThan(names.indexOf('Exercício Beta')),
      );
      final loads = find.widgetWithText(TextField, totalLoadLabel);
      expect(loads, findsNWidgets(3));
      expect(find.text(totalLoadHelp), findsWidgets);
      expect(
        find.ancestor(
          of: loads.first,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics &&
                widget.properties.label == totalLoadSemanticsLabel,
          ),
        ),
        findsWidgets,
      );
      expect(tester.widget<TextField>(loads.at(0)).controller!.text, '12.5');
      expect(tester.widget<TextField>(loads.at(1)).controller!.text, '15.0');
      expect(tester.widget<TextField>(loads.at(2)).controller!.text, '20.0');
      await tester.enterText(loads.at(1), '17,5');
      await _tap(
        tester,
        find.byKey(const Key('completeStrengthWorkoutButton')),
      );
      expect(
        (api.workoutPayload!['exercises'] as List).first['sets'][1]['loadKg'],
        17.5,
      );
      expect(api.createCalls, 1);
    },
  );

  testWidgets('salvar rotina depois da conclusão usa treino gravado uma vez', (
    tester,
  ) async {
    final api = _FakeApi();
    await _showHome(tester, api);
    await _tap(tester, find.byKey(const Key('startRoutine_rotina-1')));
    await _tap(tester, find.byKey(const Key('completeStrengthWorkoutButton')));
    expect(find.byKey(const Key('routineNameField')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('routineNameField')),
      'Rotina Nova',
    );
    await _tap(tester, find.byKey(const Key('saveAsRoutineButton')));
    expect(api.savedWorkoutId, 'novo-treino');
    expect(api.savedName, 'Rotina Nova');
    expect(api.createCalls, 1);
    expect(find.text('Rotina salva.'), findsOneWidget);
  });

  testWidgets('iniciar rotina abre cópia editável sem gravar a original', (
    tester,
  ) async {
    final api = _FakeApi();
    await _showHome(tester, api);
    await _tap(tester, find.byKey(const Key('startRoutine_rotina-1')));
    expect(find.byType(WorkoutRegistrationScreen), findsOneWidget);
    expect(find.text('Exercício Alfa'), findsOneWidget);
    expect(find.text('Exercício Beta'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, totalLoadLabel).first,
      '33',
    );
    expect(
      ((_snapshot['exercises'] as List).first['sets'] as List).first['loadKg'],
      12.5,
    );
    expect(api.createCalls, 0);
  });

  testWidgets('excluir mostra Desfazer; restore repõe a linha', (tester) async {
    final api = _FakeApi();
    await _showHome(tester, api);
    await _delete(tester);
    expect(find.byKey(const Key('startRoutine_rotina-1')), findsNothing);
    await _tap(tester, find.text('Desfazer'));
    expect(api.restoreCalls, 1);
    expect(find.byKey(const Key('startRoutine_rotina-1')), findsOneWidget);
  });

  testWidgets('falha na exclusão repõe a linha e informa sem marcador', (
    tester,
  ) async {
    final api = _FakeApi()..deleteError = const LocalApiException(_marker);
    await _showHome(tester, api);
    await _delete(tester);
    expect(find.byKey(const Key('startRoutine_rotina-1')), findsOneWidget);
    expect(
      find.text('Não foi possível excluir a rotina. Tente novamente.'),
      findsOneWidget,
    );
    expect(find.textContaining(_marker), findsNothing);
  });

  testWidgets('falha no restore repõe a linha e informa sem marcador', (
    tester,
  ) async {
    final api = _FakeApi()..restoreError = const LocalApiException(_marker);
    await _showHome(tester, api);
    await _delete(tester);
    await _tap(tester, find.text('Desfazer'));
    expect(api.restoreCalls, 1);
    expect(find.byKey(const Key('startRoutine_rotina-1')), findsOneWidget);
    expect(
      find.text('Não foi possível restaurar a rotina. Tente novamente.'),
      findsOneWidget,
    );
    expect(find.textContaining(_marker), findsNothing);
  });

  testWidgets('carregando, vazio e erros independentes com tentar novamente', (
    tester,
  ) async {
    _largeViewport(tester);
    final lastPending = Completer<Map<String, dynamic>?>();
    final routinesPending = Completer<List<Map<String, dynamic>>>();
    final api = _FakeApi()
      ..delayedLast = lastPending.future
      ..delayedRoutines = routinesPending.future;
    final router = _router();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [workoutApiProvider.overrideWithValue(api)],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();
    expect(find.text('Carregando treinos…'), findsOneWidget);
    expect(find.text('Carregando rotinas…'), findsOneWidget);
    lastPending.complete(null);
    routinesPending.complete([]);
    await tester.pumpAndSettle();
    expect(find.text('Seu próximo treino começa aqui.'), findsOneWidget);
    expect(find.text('Ainda não há rotinas salvas.'), findsOneWidget);
  });

  testWidgets('falhas iniciais mostram tentar novamente por seção', (
    tester,
  ) async {
    final api = _FakeApi()
      ..lastError = const LocalApiException(_marker)
      ..routinesError = const LocalApiException(_marker);
    await _showHome(tester, api);
    expect(
      find.text('Não foi possível carregar seu último treino.'),
      findsOneWidget,
    );
    expect(
      find.text('Não foi possível carregar suas rotinas.'),
      findsOneWidget,
    );
    expect(find.text('Tentar novamente'), findsNWidgets(2));
    expect(find.textContaining(_marker), findsNothing);
    api.lastError = null;
    api.routinesError = null;
    await _tap(tester, find.text('Tentar novamente').first);
    await _tap(tester, find.text('Tentar novamente').first);
    expect(api.lastCalls, greaterThan(1));
    expect(api.routineCalls, greaterThan(1));
    expect(find.byKey(const Key('repeatLastWorkoutButton')), findsOneWidget);
    expect(find.byKey(const Key('startRoutine_rotina-1')), findsOneWidget);
  });

  testWidgets('erros ao repetir, concluir e salvar não exibem exceção crua', (
    tester,
  ) async {
    final api = _FakeApi()..lastError = const LocalApiException(_marker);
    await _showHome(tester, api);
    expect(find.textContaining(_marker), findsNothing);
    api.lastError = null;
    final container = ProviderScope.containerOf(
      tester.element(find.byType(RoutineHomeSection)),
    );
    container.invalidate(lastStrengthWorkoutProvider);
    await tester.pumpAndSettle();
    api.lastError = const LocalApiException(_marker);
    await _tap(tester, find.byKey(const Key('repeatLastWorkoutButton')));
    expect(find.textContaining(_marker), findsNothing);
    api.lastError = null;
    await _tap(tester, find.text('Tentar novamente'));
    await _tap(tester, find.byKey(const Key('startRoutine_rotina-1')));
    api.createError = const LocalApiException(_marker);
    await _tap(tester, find.byKey(const Key('completeStrengthWorkoutButton')));
    expect(find.textContaining(_marker), findsNothing);
    api.createError = null;
    await _tap(tester, find.byKey(const Key('completeStrengthWorkoutButton')));
    api.saveError = const LocalApiException(_marker);
    await _tap(tester, find.byKey(const Key('saveAsRoutineButton')));
    expect(find.textContaining(_marker), findsNothing);
  });

  testWidgets('erro ao salvar rotina mantém nome e informa sem marcador', (
    tester,
  ) async {
    final api = _FakeApi()..saveError = const LocalApiException(_marker);
    await _showHome(tester, api);
    await _tap(tester, find.byKey(const Key('startRoutine_rotina-1')));
    await _tap(tester, find.byKey(const Key('completeStrengthWorkoutButton')));
    await tester.enterText(
      find.byKey(const Key('routineNameField')),
      'Nome Teste',
    );
    await _tap(tester, find.byKey(const Key('saveAsRoutineButton')));
    expect(
      find.text('Não foi possível salvar a rotina. Tente novamente.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('routineNameField')))
          .controller!
          .text,
      'Nome Teste',
    );
    expect(find.textContaining(_marker), findsNothing);
    expect(api.createCalls, 1);
  });

  testWidgets('POST /workouts conserva séries individuais editadas', (
    tester,
  ) async {
    _largeViewport(tester);
    FlutterSecureStorage.setMockInitialValues({
      'local_api_session_token': 'token-sintetico',
    });
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (request.url.path == '/workouts') {
        return http.Response('{"id":"novo-treino"}', 201);
      }
      throw StateError('Rota inesperada');
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [workoutApiProvider.overrideWithValue(LocalApi())],
          child: MaterialApp(
            home: WorkoutRegistrationScreen(
              initialCategory: TrainingCategory.strength,
              initialExercises: [
                Map<String, dynamic>.from(_snapshot['exercises'][0] as Map),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, totalLoadLabel).at(1),
        '17,5',
      );
      await _tap(
        tester,
        find.byKey(const Key('completeStrengthWorkoutButton')),
      );
    }, () => client);
    expect(requests, hasLength(1));
    expect(requests.single.method, 'POST');
    expect(requests.single.url.path, '/workouts');
    final body = jsonDecode(requests.single.body) as Map<String, dynamic>;
    expect(body['category'], 'strength');
    expect((body['exercises'] as List).single['sets'], [
      {'repetitions': 8, 'loadKg': 12.5},
      {'repetitions': 6, 'loadKg': 17.5},
    ]);
  });

  test('404 workout_not_found é vazio; outro 404 é erro sanitizado', () async {
    FlutterSecureStorage.setMockInitialValues({
      'local_api_session_token': 'token-sintetico',
    });
    var code = 'workout_not_found';
    final client = MockClient((request) async {
      expect(request.url.path, '/workouts/last');
      expect(request.url.queryParameters['category'], 'strength');
      return http.Response(jsonEncode({'code': code, 'error': _marker}), 404);
    });
    await http.runWithClient(() async {
      expect(await LocalApi().lastStrengthWorkout(), isNull);
      code = 'other_error';
      await expectLater(
        LocalApi().lastStrengthWorkout(),
        throwsA(
          isA<LocalApiException>().having((e) => e.code, 'code', 'other_error'),
        ),
      );
    }, () => client);
  });

  testWidgets('renomear com 409 mostra texto fixo sem marcador', (
    tester,
  ) async {
    final api = _FakeApi()
      ..renameError = const LocalApiException(
        _marker,
        code: 'routine_name_taken',
      );
    await _showHome(tester, api);
    await _tap(tester, find.byKey(const Key('routineMenu_rotina-1')));
    await _tap(tester, find.text('Renomear'));
    await tester.enterText(
      find.byKey(const Key('renameRoutineField')),
      'Nome Duplicado',
    );
    await _tap(tester, find.byKey(const Key('confirmRenameRoutineButton')));
    expect(
      find.text('Você já tem uma rotina com esse nome. Escolha outro nome.'),
      findsOneWidget,
    );
    expect(find.textContaining(_marker), findsNothing);
  });
}
