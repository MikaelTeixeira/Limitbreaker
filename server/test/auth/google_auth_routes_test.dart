import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:limit_breaker_local_api/accounts/account_store.dart';
import 'package:limit_breaker_local_api/auth/google_account_store.dart';
import 'package:limit_breaker_local_api/auth/google_token_verifier.dart';
import 'package:limit_breaker_local_api/database/migration_runner.dart';
import 'package:limit_breaker_local_api/friends/friend_code.dart';
import 'package:limit_breaker_local_api/http/account_routes.dart';
import 'package:limit_breaker_local_api/http/google_auth_routes.dart';
import 'package:limit_breaker_local_api/http/cors.dart';
import 'package:limit_breaker_local_api/http/onboarding_routes.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

import '../../bin/server.dart';
import '../support/scratch_database.dart';

const _webId = 'web-client';
const _androidId = 'android-client';

Future<void> main() async {
  final (scratch, skip) = await ScratchDatabase.create();
  group('Google auth (PostgreSQL real descartável)', skip: skip, () {
    late Connection db;
    late GoogleIdTokenVerifier verifier;
    late GoogleAuthRoutes routes;
    late RSAPrivateKey privateKey;

    setUpAll(() {
      db = scratch!.connection;
      privateKey = RSAPrivateKey(
        File('test/fixtures/google_test_private.pem').readAsStringSync(),
      );
      final publicJwk =
          Map<String, dynamic>.from(privateKey.toJWK(keyID: 'test-kid'))
            ..remove('d')
            ..remove('p')
            ..remove('q')
            ..remove('dp')
            ..remove('dq')
            ..remove('qi');
      verifier = GoogleIdTokenVerifier(
        webClientId: _webId,
        androidClientId: _androidId,
        fetchJwks: () async => JwksDocument({
          'keys': [publicJwk],
        }, 'public, max-age=3600'),
      );
      routes = GoogleAuthRoutes(
        verifier: verifier,
        accounts: GoogleAccountStore(db),
        createSession: ({required userId, profileId}) async => 'test-session',
        limiter: AttemptLimiter(max: 1000),
        clientIp: (_) => 'test',
      );
    });
    tearDownAll(() => scratch?.dispose());

    String idToken(
      String sub,
      String email, {
      String? audience,
      int? authTime,
    }) {
      return JWT(
        {
          'email': email,
          'email_verified': true,
          'name': 'Pessoa Google',
          if (authTime != null) 'auth_time': authTime,
        },
        header: {'kid': 'test-kid'},
        issuer: 'https://accounts.google.com',
        audience: Audience.one(audience ?? _webId),
        subject: sub,
      ).sign(
        privateKey,
        algorithm: JWTAlgorithm.RS256,
        expiresIn: const Duration(hours: 1),
      );
    }

    Future<Response> post(String? token, {GoogleAuthRoutes? handler}) =>
        Future.sync(
          () => (handler ?? routes).login(
            Request(
              'POST',
              Uri.parse('http://localhost/auth/google'),
              body: token == null ? '{}' : jsonEncode({'idToken': token}),
            ),
          ),
        );
    Future<Map<String, dynamic>> body(Response response) async =>
        (jsonDecode(await response.readAsString()) as Map)
            .cast<String, dynamic>();

    test(
      'cria conta sem senha, retorna contrato do login e reutiliza sub',
      () async {
        final token = idToken('sub-new', 'new.google@example.test');
        final response = await post(token);
        expect(response.statusCode, 200);
        final first = await body(response);
        expect(first.keys.toSet(), {
          'id',
          'email',
          'display_name',
          'user_type',
          'token',
          'isNewAccount',
          'onboardingComplete',
        });
        expect(first['isNewAccount'], true);
        expect(first['onboardingComplete'], false);
        expect(first['token'], 'test-session');
        final saved = await db.execute(
          Sql.named(
            'select u.password_hash, u.username from users u '
            'where u.id = @id',
          ),
          parameters: {'id': first['id']},
        );
        expect(saved.single[0], isNull);
        expect((saved.single[1] as String).length, inInclusiveRange(3, 30));
        final existing = await body(await post(token));
        expect(existing['id'], first['id']);
        expect(existing['isNewAccount'], false);

        final passwordResponse = await LocalApi(db).login(
          Request(
            'POST',
            Uri.parse('http://localhost/auth/login'),
            body: jsonEncode({
              'identifier': 'new.google@example.test',
              'password': 'fake-password',
            }),
          ),
        );
        expect(passwordResponse.statusCode, 401);
      },
    );

    test(
      'vincula e-mail verificado, preserva conta e detecta onboarding',
      () async {
        final profile = await db.execute(
          Sql.named(
            'insert into app_profiles '
            '(email, display_name, age, height_cm, weight_kg) '
            "values (@email, 'Existente', 30, 180, 80) returning id::text",
          ),
          parameters: {'email': 'linked@example.test'},
        );
        final profileId = profile.single[0]! as String;
        final user = await db.execute(
          Sql.named(
            'insert into users '
            '(profile_id, username, display_name, password_hash) '
            "values (@id, 'linked_user', 'Existente', 'stored-hash') returning id::text",
          ),
          parameters: {'id': profileId},
        );
        await db.execute(
          Sql.named(
            'insert into onboarding_profiles (profile_id, primary_goal) '
            "values (@id, 'health')",
          ),
          parameters: {'id': profileId},
        );
        final response = await body(
          await post(idToken('sub-linked', 'LINKED@example.test')),
        );
        expect(response['id'], user.single[0]);
        expect(response['isNewAccount'], false);
        expect(response['onboardingComplete'], true);
        final linked = await db.execute(
          Sql.named('select google_sub from app_profiles where id = @id'),
          parameters: {'id': profileId},
        );
        expect(linked.single[0], 'sub-linked');
      },
    );

    test('conta desativada retorna 403 e não emite sessão', () async {
      final first = await body(
        await post(idToken('sub-disabled', 'disabled@example.test')),
      );
      await db.execute(
        Sql.named('update users set is_active = false where id = @id'),
        parameters: {'id': first['id']},
      );
      final response = await post(
        idToken('sub-disabled', 'disabled@example.test'),
      );
      expect(response.statusCode, 403);
      expect((await body(response))['code'], 'account_disabled');
    });

    test('colisão de username gera outro nome', () async {
      final occupied = await db.execute(
        Sql.named(
          'insert into app_profiles '
          '(email, display_name, age, height_cm, weight_kg) '
          "values ('occupied@example.test', 'Ocupado', 20, 170, 70) returning id::text",
        ),
      );
      await db.execute(
        Sql.named(
          'insert into users '
          '(profile_id, username, display_name, password_hash) '
          "values (@id, 'collision_aaaaaa', 'Ocupado', 'x')",
        ),
        parameters: {'id': occupied.single[0]},
      );
      var calls = 0;
      final collisionRoutes = GoogleAuthRoutes(
        verifier: verifier,
        accounts: GoogleAccountStore(
          db,
          usernameForEmail: (_) =>
              ++calls == 1 ? 'collision_aaaaaa' : 'collision_bbbbbb',
        ),
        createSession: ({required userId, profileId}) async => 'test-session',
        limiter: AttemptLimiter(max: 1000),
      );
      final response = await post(
        idToken('sub-collision', 'collision@example.test'),
        handler: collisionRoutes,
      );
      expect(response.statusCode, 200);
      expect(calls, 2);
      final account = await body(response);
      final username = await db.execute(
        Sql.named('select username from users where id = @id'),
        parameters: {'id': account['id']},
      );
      expect(username.single[0], 'collision_bbbbbb');
    });

    test('validação, indisponibilidade e limite por IP', () async {
      expect((await post(null)).statusCode, 422);
      expect((await body(await post(null)))['code'], 'validation_failed');
      final unavailable = GoogleAuthRoutes(
        verifier: GoogleIdTokenVerifier(
          webClientId: _webId,
          androidClientId: _androidId,
          fetchJwks: () async => throw GoogleUnavailable(),
        ),
        accounts: GoogleAccountStore(db),
        createSession: ({required userId, profileId}) async => 'unused',
      );
      final error = await post(
        idToken('sub-down', 'down@example.test'),
        handler: unavailable,
      );
      expect(error.statusCode, 503);
      expect((await body(error))['code'], 'google_unavailable');
      final limited = GoogleAuthRoutes(
        verifier: verifier,
        accounts: GoogleAccountStore(db),
        createSession: ({required userId, profileId}) async => 'unused',
        clientIp: (_) => 'limited',
      );
      for (var i = 0; i < 20; i++) {
        expect((await post(null, handler: limited)).statusCode, 422);
      }
      final blocked = await post(null, handler: limited);
      expect(blocked.statusCode, 429);
      expect((await body(blocked))['code'], 'rate_limited');
    });

    test('exclui conta Google com token recente do mesmo sub', () async {
      final account = await body(
        await post(idToken('sub-delete', 'delete.google@example.test')),
      );
      final userId = account['id'] as String;
      final profile = await db.execute(
        Sql.named('select profile_id::text from users where id = @id'),
        parameters: {'id': userId},
      );
      const localToken = 'local-session-for-delete';
      await db.execute(
        Sql.named(
          'insert into local_sessions '
          '(token_hash, user_id, profile_id, expires_at) '
          "values (@hash, @user, @profile, now() + interval '1 day')",
        ),
        parameters: {
          'hash': sha256.convert(utf8.encode(localToken)).toString(),
          'user': userId,
          'profile': profile.single[0],
        },
      );
      final accountRoutes = AccountRoutes(
        store: AccountStore(db),
        googleVerifier: verifier,
        limiter: AttemptLimiter(max: 1000),
      );
      Future<Response> delete(String token) => accountRoutes.deleteMe(
        Request(
          'DELETE',
          Uri.parse('http://localhost/me'),
          headers: {'authorization': 'Bearer $localToken'},
          body: jsonEncode({'idToken': token}),
        ),
      );
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      expect(
        (await delete(
          idToken('another-sub', 'another@example.test'),
        )).statusCode,
        403,
      );
      expect(
        (await delete(
          idToken(
            'sub-delete',
            'delete.google@example.test',
            authTime: now - 700,
          ),
        )).statusCode,
        403,
      );
      expect(
        (await delete(
          idToken(
            'sub-delete',
            'delete.google@example.test',
            authTime: now - 20,
          ),
        )).statusCode,
        204,
      );
      final remaining = await db.execute(
        Sql.named('select 1 from users where id = @id'),
        parameters: {'id': userId},
      );
      expect(remaining, isEmpty);
    });

    test('migration SQL é idempotente e permite campos nulos', () async {
      final sql = File(
        '../database/migrations/202610100007_google_login.sql',
      ).readAsStringSync();
      for (final statement in sqlStatements(sql)) {
        await db.execute(statement);
      }
      final rows = await db.execute(
        "select column_name, is_nullable from information_schema.columns "
        "where table_name = 'app_profiles' and column_name in "
        "('google_sub', 'age', 'height_cm', 'weight_kg')",
      );
      expect(rows.length, 4);
      expect(rows.every((r) => r[1] == 'YES'), isTrue);
    });
  });
}
