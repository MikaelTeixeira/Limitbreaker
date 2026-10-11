import 'dart:convert';

import 'package:limit_breaker_local_api/accounts/account_store.dart';
import 'package:limit_breaker_local_api/friends/friend_code.dart';
import 'package:limit_breaker_local_api/http/availability_routes.dart';
import 'package:limit_breaker_local_api/http/cors.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:test/test.dart';

import '../support/scratch_database.dart';

Future<void> main() async {
  final (scratch, skip) = await ScratchDatabase.create();
  group('disponibilidade de cadastro (PostgreSQL real)', skip: skip, () {
    late final Connection db;
    late final Handler handler;

    setUpAll(() async {
      db = scratch!.connection;
      final profile = await db.execute(
        Sql.named('''
          insert into app_profiles (email, display_name, age, height_cm, weight_kg)
          values (@email, 'Teste', 20, 170, 60) returning id::text
        '''),
        parameters: {'email': 'existing@example.test'},
      );
      await db.execute(
        Sql.named('''
          insert into users (profile_id, username, display_name, password_hash)
          values (@id, 'existing_user', 'Teste', 'x')
        '''),
        parameters: {'id': profile.single[0]},
      );
      final routes = AvailabilityRoutes(db,
          limiter: AttemptLimiter(max: 1000),
          clientIp: (request) => request.headers['x-test-ip'] ?? 'test');
      handler = const Pipeline().addMiddleware(corsMiddleware).addHandler(
          (Router()..get('/auth/availability', routes.check)).call);
    });

    tearDownAll(() => scratch?.dispose());

    Future<Response> get(String query, {String ip = 'a'}) => Future.sync(() =>
        handler(Request('GET', Uri.parse('http://localhost/auth/availability$query'),
            headers: {'x-test-ip': ip, 'origin': 'http://127.0.0.1:8081'})));
    Future<Map<String, dynamic>> body(Response response) async =>
        (jsonDecode(await response.readAsString()) as Map).cast<String, dynamic>();

    test('existente, livre e caixa diferente; apenas chaves solicitadas', () async {
      final email = await get('?email=EXISTING%40EXAMPLE.TEST');
      expect(email.statusCode, 200);
      expect(await body(email), {'email': {'available': false}});
      expect(email.headers['access-control-allow-origin'], '*');
      expect(await body(await get('?username=Existing_User')),
          {'username': {'available': false}});
      expect(await body(await get('?email=new%40example.test')),
          {'email': {'available': true}});
      expect(await body(await get('?username=new_user')),
          {'username': {'available': true}});
    });

    test('ambos são verificados juntos, sem outros dados', () async {
      final response = await get(
          '?email=existing%40example.test&username=new_user');
      expect(response.statusCode, 200);
      expect(await body(response), {
        'email': {'available': false},
        'username': {'available': true},
      });
    });

    test('inválidos e parâmetros ausentes respondem 422 por campo', () async {
      for (final query in [
        '?email=bad',
        '?username=ab',
        '?email=&username=',
        '?email=bad&username=ab',
        '?email=${'a' * 321}',
        '?username=${'a' * 31}',
        '?email=a%40b.com&email=b%40c.com',
      ]) {
        final response = await get(query);
        expect(response.statusCode, 422, reason: query);
        final json = await body(response);
        expect(json['code'], 'validation_failed');
        final fields = json['fields'] as Map;
        expect(fields.keys.every((key) => key == 'email' || key == 'username'),
            isTrue);
      }
      final missing = await get('');
      expect(missing.statusCode, 422);
      expect((await body(missing))['code'], 'validation_failed');
      final oneInvalid = await body(
          await get('?email=bad&username=valid_user'));
      expect((oneInvalid['fields'] as Map).keys.toList(), ['email']);
    });

    test('60 consultas por minuto por IP, inclusive inválidas', () async {
      final routes = AvailabilityRoutes(db,
          limiter: AttemptLimiter(max: 60, window: const Duration(minutes: 1)),
          clientIp: (request) => request.headers['x-test-ip'] ?? 'test');
      final limited = (Router()..get('/auth/availability', routes.check)).call;
      Future<Response> request(String ip) => Future.sync(() => limited(Request(
          'GET', Uri.parse('http://localhost/auth/availability?email=bad'),
          headers: {'x-test-ip': ip})));
      for (var i = 0; i < 60; i++) {
        expect((await request('one')).statusCode, 422);
      }
      final blocked = await request('one');
      expect(blocked.statusCode, 429);
      expect((await body(blocked))['code'], 'rate_limited');
      expect((await request('two')).statusCode, 422);
    });

    test('conta excluída libera e-mail e usuário novamente', () async {
      final profile = await db.execute(
        Sql.named('''
          insert into app_profiles (email, display_name, age, height_cm, weight_kg)
          values (@email, 'Teste', 20, 170, 60) returning id::text
        '''),
        parameters: {'email': 'deleted@example.test'},
      );
      final profileId = profile.single[0] as String;
      final user = await db.execute(
        Sql.named('''
          insert into users (profile_id, username, display_name, password_hash)
          values (@id, 'deleted_user', 'Teste', 'x') returning id::text
        '''),
        parameters: {'id': profileId},
      );
      final before = await body(await get(
          '?email=deleted%40example.test&username=deleted_user'));
      expect(before['email']['available'], false);
      expect(before['username']['available'], false);
      await AccountStore(db).deleteSelf(AccountSession(
        userId: user.single[0] as String,
        profileId: profileId,
        isAdministrator: false,
        isActive: true,
      ));
      final after = await body(await get(
          '?email=deleted%40example.test&username=deleted_user'));
      expect(after, {
        'email': {'available': true},
        'username': {'available': true},
      });
    });
  });
}
