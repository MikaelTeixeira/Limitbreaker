import 'dart:convert';

import 'package:limit_breaker_local_api/friends/friend_store.dart';
import 'package:limit_breaker_local_api/http/ranking_routes.dart';
import 'package:limit_breaker_local_api/ranking/ranking_store.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:test/test.dart';

import '../support/scratch_database.dart';

Future<void> main() async {
  final (scratch, reason) = await ScratchDatabase.create();
  group('ranking oficial (PostgreSQL real)', skip: reason, () {
    late final Connection db;
    late final Handler handler;
    final ids = <String, String>{};

    setUpAll(() async {
      db = scratch!.connection;
      for (final label in ['me', 'friend', 'stranger']) {
        final rows = await db.execute(
          Sql.named('''
            insert into app_profiles (email, display_name, age, height_cm, weight_kg)
            values (@email, @name, 20, 170, 60) returning id::text
          '''),
          parameters: {'email': '$label@example.test', 'name': 'Name $label'},
        );
        ids[label] = rows.single[0] as String;
        await db.execute(
          Sql.named('''
            insert into users (profile_id, username, display_name, password_hash)
            values (@id, @username, @name, 'x')
          '''),
          parameters: {
            'id': ids[label],
            'username': 'ranking_$label',
            'name': 'Name $label',
          },
        );
      }
      final a = ids['me']!, b = ids['friend']!;
      await db.execute(
        Sql.named(
          'insert into friendships (profile_a, profile_b) values (@a, @b)',
        ),
        parameters: {
          'a': a.compareTo(b) < 0 ? a : b,
          'b': a.compareTo(b) < 0 ? b : a,
        },
      );
      await db.execute(
        Sql.named('''
          insert into onboarding_profiles (profile_id, primary_goal, performance_answers)
          values (@id, 'conditioning', @answers::jsonb)
        '''),
        parameters: {
          'id': ids['me'],
          'answers': jsonEncode({'experience': 'gt5y', 'bench_ratio': 'na'}),
        },
      );
      for (final (priority, sport, weight) in [
        (1, 'strength', 75),
        (2, 'running', 15),
        (3, 'football', 10),
      ]) {
        await db.execute(
          Sql.named('''
            insert into sport_priorities (profile_id, priority, sport, weight_percent)
            values (@id, @priority, @sport, @weight)
          '''),
          parameters: {
            'id': ids['me'],
            'priority': priority,
            'sport': sport,
            'weight': weight,
          },
        );
      }
      final routes = RankingRoutes(
        resolveProfile: (request) async =>
            ids[request.headers['authorization']?.replaceFirst('Bearer ', '')],
        store: RankingStore(db),
        friends: FriendStore(db),
      );
      handler =
          (Router()
                ..get('/me/ranking', routes.ranking)
                ..get('/me/progress', routes.myProgress)
                ..get('/friends/<profileId>/progress', routes.friendProgress))
              .call;
    });

    tearDownAll(() async => scratch?.dispose());

    Future<Response> get(String path, [String? token]) => Future.sync(
      () => handler(
        Request(
          'GET',
          Uri.parse('http://localhost$path'),
          headers: {if (token != null) 'authorization': 'Bearer $token'},
        ),
      ),
    );
    Future<Map<String, dynamic>> body(Response response) async =>
        (jsonDecode(await response.readAsString()) as Map)
            .cast<String, dynamic>();

    test(
      'sem token = 401; sem treinos e só questionário = 40 provisório',
      () async {
        expect((await get('/me/ranking')).statusCode, 401);
        final ranking = await body(await get('/me/ranking', 'me'));
        expect(ranking['totalScore'], 40);
        expect(ranking['baseScore'], 40);
        expect(ranking['provisional'], true);
        expect(ranking['stage'], {
          'label': 'Prata 2',
          'metal': 'Prata',
          'number': 2,
        });
        expect((ranking['categories'] as List).length, 3);
        expect((ranking['categories'] as List).last['activity'], 0);
        expect(DateTime.tryParse(ranking['calculatedAt'] as String), isNotNull);
      },
    );

    test('progresso expõe apenas campos permitidos e oito semanas', () async {
      final response = await get('/me/progress', 'me');
      expect(response.statusCode, 200);
      final progress = await body(response);
      expect(progress.keys.toSet(), {
        'profileId',
        'displayName',
        'username',
        'totalScore',
        'stage',
        'streakDays',
        'longestStreak',
        'totalWorkouts',
        'achievementsUnlocked',
        'achievementPoints',
        'sports',
        'weeks',
      });
      final weeks = progress['weeks'] as List;
      expect(weeks.length, 8);
      expect(weeks.every((week) => week['workouts'] == 0), true);
      expect(
        weeks.every(
          (week) =>
              DateTime.parse(week['weekStart'] as String).weekday ==
              DateTime.monday,
        ),
        true,
      );
      expect((await get('/me/progress')).statusCode, 401);
    });

    test(
      'amigo pode ver progresso; estranho e id inexistente recebem 404 igual',
      () async {
        final friend = await get('/friends/${ids['friend']}/progress', 'me');
        expect(friend.statusCode, 200);
        final denied = await get('/friends/${ids['stranger']}/progress', 'me');
        final missing = await get(
          '/friends/00000000-0000-0000-0000-000000000000/progress',
          'me',
        );
        expect(denied.statusCode, 404);
        expect(await denied.readAsString(), await missing.readAsString());
      },
    );

    test('lista de amigos inclui ranking oficial de me e items', () async {
      final (me, friends) = await FriendStore(db).friends(ids['me']!);
      expect(me.toJson()['totalScore'], 40);
      expect(me.toJson()['stage'], {
        'label': 'Prata 2',
        'metal': 'Prata',
        'number': 2,
      });
      expect(me.toJson()['achievementsUnlocked'], 0);
      expect(friends, hasLength(1));
      expect(friends.single.profileId, ids['friend']);
      expect(friends.single.toJson()['totalScore'], 0);
      expect(friends.single.toJson()['achievementsUnlocked'], 0);
    });

    test('janela de 60 dias usa datas em America/Sao_Paulo', () async {
      for (final daysAgo in [59, 60]) {
        await db.execute(
          Sql.named('''
            insert into workout_sessions (profile_id, category, performed_at)
            values (@id, 'running',
              (date_trunc('day', now() at time zone 'America/Sao_Paulo')
                - @days * interval '1 day' + interval '23 hours 59 minutes')
                at time zone 'America/Sao_Paulo')
          '''),
          parameters: {'id': ids['stranger'], 'days': daysAgo},
        );
      }
      final ranking = (await RankingStore(
        db,
      ).rankings([ids['stranger']!]))[ids['stranger']!]!;
      expect(ranking.metrics.sessionsLast60Days['running'], 1);
    });

    test(
      'treino excluído não conta; ativo soma atividade e conquista',
      () async {
        final active = await db.execute(
          Sql.named('''
          insert into workout_sessions (profile_id, category, performed_at)
          values (@id, 'strength', now()) returning id::text
        '''),
          parameters: {'id': ids['me']},
        );
        final deleted = await db.execute(
          Sql.named('''
          insert into workout_sessions (profile_id, category, performed_at, deleted_at)
          values (@id, 'strength', now(), now()) returning id::text
        '''),
          parameters: {'id': ids['me']},
        );
        expect(active.single[0], isNot(deleted.single[0]));
        final ranking = await body(await get('/me/ranking', 'me'));
        expect(ranking['achievementPoints'], 5);
        expect(ranking['provisional'], false);
        expect(ranking['totalScore'], 42.38);
        final progress = await body(await get('/me/progress', 'me'));
        expect(progress['totalWorkouts'], 1);
        expect(progress['achievementsUnlocked'], 1);
        expect((progress['weeks'] as List).last['workouts'], 1);
      },
    );

    test(
      'sequência histórica e volume com carga zero dão conquistas',
      () async {
        for (final daysAgo in [10, 9, 8]) {
          final session = await db.execute(
            Sql.named('''
            insert into workout_sessions (profile_id, category, performed_at)
            values (@id, 'strength',
              (date_trunc('day', now() at time zone 'America/Sao_Paulo')
                - @days * interval '1 day') at time zone 'America/Sao_Paulo')
            returning id::text
          '''),
            parameters: {'id': ids['me'], 'days': daysAgo},
          );
          if (daysAgo != 8) continue;
          final exercise = await db.execute(
            Sql.named('''
            insert into workout_exercises
              (workout_session_id, exercise_name, muscle_group, position)
            values (@id, 'Teste', 'Peito', 1) returning id::text
          '''),
            parameters: {'id': session.single[0]},
          );
          for (var n = 1; n <= 5; n++) {
            await db.execute(
              Sql.named('''
              insert into workout_sets
                (workout_exercise_id, set_number, repetitions, load_kg)
              values (@id, @number, 1000, 0)
            '''),
              parameters: {'id': exercise.single[0], 'number': n},
            );
          }
        }
        final progress = await body(await get('/me/progress', 'me'));
        expect(progress['longestStreak'], 3);
        expect(progress['totalWorkouts'], 4);
        expect(
          progress['achievementPoints'],
          20,
        ); // primeiro + sequência 3 + volume
        expect(progress['achievementsUnlocked'], 3);
      },
    );
  });
}
