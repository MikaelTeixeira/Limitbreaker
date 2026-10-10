import 'dart:convert';

import 'package:bcrypt/bcrypt.dart';
import 'package:crypto/crypto.dart';
import 'package:limit_breaker_local_api/accounts/account_store.dart';
import 'package:limit_breaker_local_api/friends/friend_code.dart';
import 'package:limit_breaker_local_api/http/account_routes.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:test/test.dart';

import '../support/scratch_database.dart';

const _password = 'Senha-Segura-1';

class _Account {
  _Account(this.userId, this.profileId, this.token);
  final String userId;
  final String profileId;
  final String token;
}

Handler _handler(AccountRoutes routes) =>
    (Router()
          ..delete('/me', routes.deleteMe)
          ..delete('/admin/users/<id>', routes.deleteUser))
        .call;

Future<void> main() async {
  final (scratch, skip) = await ScratchDatabase.create();
  group('Exclusão de conta (PostgreSQL real descartável)', skip: skip, () {
    late Connection db;
    late Handler handler;
    var counter = 0;
    final hash = BCrypt.hashpw(_password, BCrypt.gensalt(logRounds: 4));

    setUpAll(() {
      db = scratch!.connection;
      handler = _handler(
        AccountRoutes(
          store: AccountStore(db),
          limiter: AttemptLimiter(max: 1000),
        ),
      );
    });
    tearDownAll(() => scratch?.dispose());

    Future<_Account> account({bool admin = false}) async {
      final n = ++counter;
      final profile = await db.execute(
        Sql.named(
          'insert into app_profiles (email, display_name, age, height_cm, weight_kg) '
          "values (@email, 'Teste', 30, 180, 80) returning id::text",
        ),
        parameters: {'email': 'conta$n@exemplo.test'},
      );
      final profileId = profile.first[0]! as String;
      final user = await db.execute(
        Sql.named(
          'insert into users (profile_id, username, display_name, password_hash, user_type) '
          "values (@p, @u, 'Teste', @h, cast(@t as user_type)) returning id::text",
        ),
        parameters: {
          'p': profileId,
          'u': 'conta_$n',
          'h': hash,
          't': admin ? 'administrator' : 'standard',
        },
      );
      final userId = user.first[0]! as String;
      final token = 'token-$n-${DateTime.now().microsecondsSinceEpoch}';
      await db.execute(
        Sql.named(
          'insert into local_sessions (token_hash, user_id, profile_id, expires_at) '
          "values (@h, @u, @p, now() + interval '1 day')",
        ),
        parameters: {
          'h': sha256.convert(utf8.encode(token)).toString(),
          'u': userId,
          'p': profileId,
        },
      );
      return _Account(userId, profileId, token);
    }

    Future<Response> send(
      String method,
      String path, {
      String? token,
      Object? body,
    }) => Future.sync(
      () => handler(
        Request(
          method,
          Uri.parse('http://localhost$path'),
          headers: {if (token != null) 'authorization': 'Bearer $token'},
          body: body is String ? body : (body == null ? '' : jsonEncode(body)),
        ),
      ),
    );

    Future<Response> deleteMe(_Account a, [String password = _password]) =>
        send('DELETE', '/me', token: a.token, body: {'password': password});

    Future<int> count(String sql, Map<String, Object?> params) async =>
        (await db.execute(Sql.named(sql), parameters: params)).first[0]! as int;

    /// Dados em todas as tabelas ligadas ao perfil.
    Future<void> populate(_Account a) async {
      final p = {'p': a.profileId};
      Future<void> run(String sql) => db.execute(Sql.named(sql), parameters: p);
      await run(
        "insert into workout_sessions (profile_id, category, performed_at) values (@p, 'strength', now())",
      );
      await run(
        "insert into workout_exercises (workout_session_id, exercise_name, muscle_group, position) "
        "select id, 'Supino', 'Peito', 1 from workout_sessions where profile_id = @p",
      );
      await run(
        'insert into workout_sets (workout_exercise_id, set_number, repetitions, load_kg) '
        'select e.id, 1, 10, 50 from workout_exercises e join workout_sessions s on s.id = e.workout_session_id where s.profile_id = @p',
      );
      await run(
        "insert into routines (profile_id, name) values (@p, 'Rotina A')",
      );
      await run(
        "insert into routine_exercises (routine_id, position, exercise_name, muscle_group) "
        "select id, 1, 'Supino', 'Peito' from routines where profile_id = @p",
      );
      await run(
        'insert into routine_sets (routine_exercise_id, set_number, repetitions, load_kg) '
        'select e.id, 1, 10, 50 from routine_exercises e join routines r on r.id = e.routine_id where r.profile_id = @p',
      );
      await run(
        "insert into checkpoints (profile_id, title, target_value) values (@p, 'Meta', 10)",
      );
      await run(
        "insert into onboarding_profiles (profile_id, primary_goal) values (@p, 'health')",
      );
      await run(
        "insert into sport_priorities (profile_id, priority, sport, weight_percent) values (@p, 1, 'strength', 75)",
      );
      await run(
        "insert into health_assessments (profile_id, activity_baseline, training_profile, consent_version) values (@p, 'active', 2, 'v1')",
      );
      await run(
        "insert into health_disclosures (assessment_id, disclosure_kind, question_id, status) "
        "select id, 'personal', 'q1', 'no_problem' from health_assessments where profile_id = @p",
      );
      await run(
        "insert into physical_limitations (assessment_id, region, limitation_type, intensity) "
        "select id, 'Joelho', 'dor', 3 from health_assessments where profile_id = @p",
      );
      await run(
        "insert into workout_suggestions (profile_id, training_style, muscle_group, training_profile, suggestion) "
        "values (@p, 'strength', 'Peito', 2, '{}')",
      );
    }

    Future<void> befriend(_Account x, _Account y) async {
      final pair = [x.profileId, y.profileId]..sort();
      await db.execute(
        Sql.named(
          'insert into friendships (profile_a, profile_b) values (@a, @b)',
        ),
        parameters: {'a': pair[0], 'b': pair[1]},
      );
    }

    Future<String> conversation(
      String kind,
      List<(_Account, String)> members, {
      int messagesFrom = 0,
    }) async {
      final id =
          (await db.execute(
                Sql.named(
                  'insert into conversations (kind, title, direct_key) values (@k, @t, @d) returning id::text',
                ),
                parameters: {
                  'k': kind,
                  't': kind == 'group' ? 'Grupo de teste' : null,
                  'd': kind == 'direct' ? 'k${++counter}' : null,
                },
              )).first[0]!
              as String;
      var offset = 0;
      for (final (m, role) in members) {
        await db.execute(
          Sql.named(
            'insert into conversation_members (conversation_id, profile_id, role, joined_at) '
            "values (@c, @p, @r, now() - make_interval(secs => @s))",
          ),
          parameters: {
            'c': id,
            'p': m.profileId,
            'r': role,
            's': 1000 - offset++,
          },
        );
        await db.execute(
          Sql.named(
            "insert into messages (conversation_id, sender_profile_id, body) values (@c, @p, 'oi')",
          ),
          parameters: {'c': id, 'p': m.profileId},
        );
      }
      return id;
    }

    /// Linhas ligadas a perfil ou conta em qualquer tabela com FK para eles.
    Future<Map<String, int>> leftovers(_Account a) async {
      final fks = await db.execute(
        'select c.conrelid::regclass::text, att.attname, c.confrelid::regclass::text '
        'from pg_constraint c join pg_attribute att on att.attrelid = c.conrelid and att.attnum = any(c.conkey) '
        "where c.contype = 'f' and c.confrelid in ('app_profiles'::regclass, 'users'::regclass)",
      );
      final found = <String, int>{};
      for (final fk in fks) {
        final table = fk[0]! as String;
        final column = fk[1]! as String;
        final id = fk[2] == 'users' ? a.userId : a.profileId;
        final n = await count(
          'select count(*) from $table where $column = @id',
          {'id': id},
        );
        if (n > 0) found['$table.$column'] = n;
      }
      for (final (table, id) in [
        ('app_profiles', a.profileId),
        ('users', a.userId),
      ]) {
        final n = await count('select count(*) from $table where id = @id', {
          'id': id,
        });
        if (n > 0) found[table] = n;
      }
      return found;
    }

    Future<int> childRows(_Account a) => count(
      'select '
      '(select count(*) from workout_exercises e join workout_sessions s on s.id = e.workout_session_id where s.profile_id = @p) + '
      '(select count(*) from workout_sets) * 0 + '
      '(select count(*) from routine_exercises e join routines r on r.id = e.routine_id where r.profile_id = @p) + '
      '(select count(*) from health_disclosures d join health_assessments h on h.id = d.assessment_id where h.profile_id = @p) + '
      '(select count(*) from physical_limitations l join health_assessments h on h.id = l.assessment_id where h.profile_id = @p)',
      {'p': a.profileId},
    );

    test('exclusão completa não deixa sobras e preserva outra conta', () async {
      final target = await account();
      final friend = await account();
      final other = await account();
      await populate(target);
      await populate(other);
      await befriend(target, friend);
      await befriend(friend, other);
      await db.execute(
        Sql.named(
          "insert into friend_requests (from_profile_id, to_profile_id) values (@a, @b)",
        ),
        parameters: {'a': target.profileId, 'b': other.profileId},
      );
      final direct = await conversation('direct', [
        (target, 'member'),
        (friend, 'member'),
      ]);
      final group = await conversation('group', [
        (target, 'admin'),
        (friend, 'member'),
        (other, 'member'),
      ]);
      expect(await childRows(target), greaterThan(0));
      expect(
        (await leftovers(target)).keys,
        contains('workout_sessions.profile_id'),
      );
      // O convite target→other some junto com target; o resto de other fica.
      final otherBefore = (await leftovers(other))
        ..removeWhere((k, _) => k.startsWith('friend_requests'));
      final deletionsBefore = await count(
        'select count(*) from account_deletions',
        {},
      );

      final response = await deleteMe(target);

      expect(response.statusCode, 204);
      expect(await leftovers(target), isEmpty);
      expect(await childRows(target), 0);
      expect(
        await count('select count(*) from conversations where id = @c', {
          'c': direct,
        }),
        0,
      );
      expect(
        await count(
          'select count(*) from messages where conversation_id = @c',
          {'c': direct},
        ),
        0,
      );
      // Grupo continua para os demais; mensagens do excluído somem e o amigo
      // mais antigo vira administrador.
      expect(
        await count('select count(*) from conversations where id = @c', {
          'c': group,
        }),
        1,
      );
      expect(
        await count(
          'select count(*) from messages where conversation_id = @c and sender_profile_id = @p',
          {'c': group, 'p': target.profileId},
        ),
        0,
      );
      expect(
        await count(
          'select count(*) from messages where conversation_id = @c',
          {'c': group},
        ),
        2,
      );
      final admins = await db.execute(
        Sql.named(
          "select profile_id::text from conversation_members where conversation_id = @c and role = 'admin'",
        ),
        parameters: {'c': group},
      );
      expect(admins.map((r) => r[0]), [friend.profileId]);
      // Outra conta intacta; amizade friend-other preservada.
      expect(await leftovers(other), otherBefore);
      expect(
        await count(
          'select count(*) from friend_requests where to_profile_id = @p',
          {'p': other.profileId},
        ),
        0,
      );
      expect(await childRows(other), greaterThan(0));
      expect(
        await count(
          'select count(*) from friendships where profile_a = any(@ids) and profile_b = any(@ids)',
          {
            'ids': [friend.profileId, other.profileId],
          },
        ),
        1,
      );
      expect(
        await count('select count(*) from account_deletions', {}),
        deletionsBefore + 1,
      );
      // Sessão antiga deixa de valer.
      expect((await deleteMe(target)).statusCode, 401);
    });

    test('auditoria registra só motivo e data, sem dados pessoais', () async {
      final columns = await db.execute(
        "select column_name from information_schema.columns where table_name = 'account_deletions' order by 1",
      );
      expect(columns.map((r) => r[0]), ['deleted_at', 'id', 'reason']);
    });

    test('senha errada devolve 403 e nada é apagado', () async {
      final a = await account();
      final response = await deleteMe(a, 'senha-errada');
      expect(response.statusCode, 403);
      expect(
        jsonDecode(await response.readAsString())['code'],
        'invalid_password',
      );
      expect(
        await count('select count(*) from users where id = @u', {
          'u': a.userId,
        }),
        1,
      );
    });

    test('sem sessão 401; corpo inválido 422', () async {
      expect(
        (await send('DELETE', '/me', body: {'password': _password})).statusCode,
        401,
      );
      expect(
        (await send(
          'DELETE',
          '/me',
          token: 'invalido',
          body: {'password': _password},
        )).statusCode,
        401,
      );
      final a = await account();
      for (final body in <Object?>[
        'não é json',
        <String, Object?>{},
        {'password': 12},
        {'password': ''},
      ]) {
        final r = await send('DELETE', '/me', token: a.token, body: body);
        expect(r.statusCode, 422, reason: '$body');
        expect(jsonDecode(await r.readAsString())['code'], 'validation_failed');
      }
    });

    test('limite de 5 tentativas por hora por conta', () async {
      final limited = _handler(AccountRoutes(store: AccountStore(db)));
      final a = await account();
      Future<int> attempt() async => (await limited(
        Request(
          'DELETE',
          Uri.parse('http://localhost/me'),
          headers: {'authorization': 'Bearer ${a.token}'},
          body: jsonEncode({'password': 'errada-errada'}),
        ),
      )).statusCode;
      for (var i = 0; i < 5; i++) {
        expect(await attempt(), 403);
      }
      expect(await attempt(), 429);
      expect(
        await count('select count(*) from users where id = @u', {
          'u': a.userId,
        }),
        1,
      );
    });

    test('último administrador ativo não pode se excluir', () async {
      final only = await account(admin: true);
      final r = await deleteMe(only);
      expect(r.statusCode, 409);
      expect(jsonDecode(await r.readAsString())['code'], 'last_admin');
      expect(
        await count('select count(*) from users where id = @u', {
          'u': only.userId,
        }),
        1,
      );

      // Com outro administrador ativo, a exclusão é permitida (eventos ficam).
      final second = await account(admin: true);
      await db.execute(
        Sql.named(
          "insert into app_events (title, status, created_by) values ('Evento', 'scheduled', @u)",
        ),
        parameters: {'u': only.userId},
      );
      expect((await deleteMe(only)).statusCode, 204);
      expect(
        await count(
          "select count(*) from app_events where title = 'Evento' and created_by is null",
          {},
        ),
        1,
      );
      // second passa a ser o último.
      expect((await deleteMe(second)).statusCode, 409);
      await db.execute('delete from app_events');
      await db.execute(
        Sql.named('delete from users where id = @u'),
        parameters: {'u': second.userId},
      );
    });

    test('administrador exclui conta standard; regras de proteção', () async {
      final admin = await account(admin: true);
      final peer = await account(admin: true);
      final standard = await account();
      await populate(standard);

      final denied = await send(
        'DELETE',
        '/admin/users/${admin.userId}',
        token: standard.token,
      );
      expect(denied.statusCode, 403);
      expect(
        (await send('DELETE', '/admin/users/${standard.userId}')).statusCode,
        401,
      );

      final self = await send(
        'DELETE',
        '/admin/users/${admin.userId}',
        token: admin.token,
      );
      expect(self.statusCode, 409);
      expect(jsonDecode(await self.readAsString())['code'], 'use_self_delete');

      final other = await send(
        'DELETE',
        '/admin/users/${peer.userId}',
        token: admin.token,
      );
      expect(other.statusCode, 409);
      expect(
        jsonDecode(await other.readAsString())['code'],
        'cannot_delete_admin',
      );

      expect(
        (await send(
          'DELETE',
          '/admin/users/00000000-0000-4000-8000-000000000000',
          token: admin.token,
        )).statusCode,
        404,
      );
      expect(
        (await send(
          'DELETE',
          '/admin/users/nao-uuid',
          token: admin.token,
        )).statusCode,
        404,
      );

      final deletionsBefore = await count(
        "select count(*) from account_deletions where reason = 'admin'",
        {},
      );
      final ok = await send(
        'DELETE',
        '/admin/users/${standard.userId}',
        token: admin.token,
      );
      expect(ok.statusCode, 204);
      expect(await leftovers(standard), isEmpty);
      expect(
        await count(
          "select count(*) from account_deletions where reason = 'admin'",
          {},
        ),
        deletionsBefore + 1,
      );
      expect(
        await count('select count(*) from users where id = @u', {
          'u': admin.userId,
        }),
        1,
      );
    });

    test(
      'grupo: único administrador saindo promove o membro mais antigo; vazio é apagado',
      () async {
        final leaving = await account();
        final oldest = await account();
        final newest = await account();
        final solo = await account();
        final promoted = await conversation('group', [
          (leaving, 'admin'),
          (oldest, 'member'),
          (newest, 'member'),
        ]);
        final alone = await conversation('group', [(solo, 'admin')]);
        final soloGroupOf = await conversation('group', [
          (leaving, 'member'),
          (solo, 'admin'),
        ]);

        expect((await deleteMe(leaving)).statusCode, 204);
        expect((await deleteMe(solo)).statusCode, 204);

        final roles = await db.execute(
          Sql.named(
            'select profile_id::text, role from conversation_members where conversation_id = @c',
          ),
          parameters: {'c': promoted},
        );
        expect(
          {for (final r in roles) r[0]: r[1]},
          {oldest.profileId: 'admin', newest.profileId: 'member'},
        );
        expect(
          await count('select count(*) from conversations where id = @c', {
            'c': alone,
          }),
          0,
        );
        expect(
          await count('select count(*) from conversations where id = @c', {
            'c': soloGroupOf,
          }),
          0,
        );
      },
    );
  });
}
