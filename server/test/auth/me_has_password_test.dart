import 'dart:convert';

import 'package:bcrypt/bcrypt.dart';
import 'package:crypto/crypto.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

import '../../bin/server.dart';
import '../support/scratch_database.dart';

Future<void> main() async {
  final (scratch, skip) = await ScratchDatabase.create();
  group('GET /me has_password (PostgreSQL real)', skip: skip, () {
    late Connection db;
    setUpAll(() => db = scratch!.connection);
    tearDownAll(() => scratch?.dispose());

    Future<Map<String, dynamic>> me({required bool withPassword}) async {
      final suffix = withPassword ? 'local' : 'google';
      final profile = await db.execute(
        Sql.named(
          'insert into app_profiles '
          '(email, display_name, google_sub) '
          'values (@email, @name, @sub) returning id::text',
        ),
        parameters: {
          'email': '$suffix@example.test',
          'name': 'Pessoa Teste',
          'sub': withPassword ? null : 'sub-test',
        },
      );
      final profileId = profile.single[0]! as String;
      final user = await db.execute(
        Sql.named(
          'insert into users '
          '(profile_id, username, display_name, password_hash) '
          'values (@profile, @username, @name, @hash) returning id::text',
        ),
        parameters: {
          'profile': profileId,
          'username': suffix,
          'name': 'Pessoa Teste',
          'hash': withPassword
              ? BCrypt.hashpw(
                  'senha-local-valida',
                  BCrypt.gensalt(logRounds: 4),
                )
              : null,
        },
      );
      final token = 'test-session-$suffix';
      await db.execute(
        Sql.named(
          'insert into local_sessions '
          '(token_hash, user_id, profile_id, expires_at) '
          "values (@hash, @user, @profile, now() + interval '1 day')",
        ),
        parameters: {
          'hash': sha256.convert(utf8.encode(token)).toString(),
          'user': user.single[0],
          'profile': profileId,
        },
      );
      final response = await LocalApi(db).me(
        Request(
          'GET',
          Uri.parse('http://localhost/me'),
          headers: {'authorization': 'Bearer $token'},
        ),
      );
      expect(response.statusCode, 200);
      return (jsonDecode(await response.readAsString()) as Map)
          .cast<String, dynamic>();
    }

    test('conta local com senha retorna true sem expor hash', () async {
      final profile = await me(withPassword: true);
      expect(profile['has_password'], true);
      expect(profile.keys.toSet(), {
        'id',
        'email',
        'display_name',
        'age',
        'height_cm',
        'weight_kg',
        'has_password',
      });
    });

    test('conta criada só pelo Google retorna false', () async {
      final profile = await me(withPassword: false);
      expect(profile['has_password'], false);
      expect(profile.keys.toSet(), {
        'id',
        'email',
        'display_name',
        'age',
        'height_cm',
        'weight_kg',
        'has_password',
      });
    });
  });
}
