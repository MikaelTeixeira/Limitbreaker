import 'dart:io';

import 'package:limit_breaker_local_api/database/migration_runner.dart';
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

import '../support/scratch_database.dart';

Future<void> main() async {
  group('checksum e divisão de SQL', () {
    test('checksum ignora CRLF e muda com o conteúdo', () {
      expect(migrationChecksum('a\r\nb'), migrationChecksum('a\nb'));
      expect(migrationChecksum('a'), isNot(migrationChecksum('b')));
      expect(migrationChecksum('a'), hasLength(64));
    });

    test('ponto e vírgula e aspas em texto e comentário não dividem', () {
      const sql = "-- não é; 'aspas\ninsert into t values ('a;b');\nselect 1;";
      expect(sqlStatements(sql).toList(), [
        "-- não é; 'aspas\ninsert into t values ('a;b');",
        'select 1;',
      ]);
    });

    test('migrações reais carregam em ordem e incluem 202610100001..6', () {
      final versions = loadMigrations(
        defaultMigrationsDirectory(),
      ).map((m) => m.version).toList();
      expect(versions, orderedEquals([...versions]..sort()));
      expect(versions.where((v) => v.startsWith('2026101000')), hasLength(6));
    });
  });

  final (scratch, skip) = await ScratchDatabase.create(migrate: false);
  group('MigrationRunner (PostgreSQL real descartável)', skip: skip, () {
    late Connection db;
    late Directory dir;

    setUpAll(() => db = scratch!.connection);
    tearDownAll(() => scratch?.dispose());
    setUp(() => dir = Directory.systemTemp.createTempSync('lb_migrations'));
    tearDown(() async {
      dir.deleteSync(recursive: true);
      await db.execute('drop table if exists schema_migrations, t1, t2, t3');
    });

    void write(String name, String sql) =>
        File('${dir.path}/$name.sql').writeAsStringSync(sql);
    MigrationRunner runner() => MigrationRunner(db, loadMigrations(dir));

    test('up aplica em ordem, registra checksum e é idempotente', () async {
      write('001_a', 'create table t1 (id int);');
      write('002_b', "create table t2 (id int);\ninsert into t2 values (1);");
      expect(await runner().up(), ['001_a', '002_b']);
      expect(await runner().up(), isEmpty);
      final rows = await db.execute(
        'select version, checksum from schema_migrations order by version',
      );
      expect(rows.map((r) => r[0]), ['001_a', '002_b']);
      expect(rows.every((r) => (r[1] as String).length == 64), isTrue);
      expect(await runner().verify(), isEmpty);
    });

    test('falha numa migração desfaz só ela e não registra', () async {
      write('001_a', 'create table t1 (id int);');
      write('002_b', 'create table t2 (id int); select 1/0;');
      await expectLater(runner().up(), throwsA(isA<ServerException>()));
      final rows = await db.execute('select version from schema_migrations');
      expect(rows.map((r) => r[0]), ['001_a']);
      expect((await db.execute("select to_regclass('t2')")).first[0], isNull);
    });

    test(
      'arquivo alterado depois de aplicado falha no verify e no up',
      () async {
        write('001_a', 'create table t1 (id int);');
        await runner().up();
        write('001_a', 'create table t1 (id int, extra int);');
        expect(await runner().verify(), [contains('alterado')]);
        expect((await runner().status()).single.state, MigrationState.changed);
        await expectLater(runner().up(), throwsStateError);
      },
    );

    test('lacuna e arquivo ausente são detectados', () async {
      write('001_a', 'create table t1 (id int);');
      write('003_c', 'create table t3 (id int);');
      await runner().up();
      write('002_b', 'create table t2 (id int);');
      expect(await runner().verify(), [contains('lacuna')]);
      File('${dir.path}/003_c.sql').deleteSync();
      write('002_b', 'create table t2 (id int);');
      final problems = await runner().verify();
      expect(problems, contains(contains('003_c: aplicada, mas o arquivo')));
    });

    test('formato antigo (filename) é convertido sem reaplicar', () async {
      await db.execute(
        'create table schema_migrations (filename text primary key, applied_at timestamptz not null default now())',
      );
      await db.execute(
        "insert into schema_migrations (filename) values ('001_a.sql')",
      );
      write('001_a', 'create table t1 (id int);');
      write('002_b', 'create table t2 (id int);');
      // t1 não existe: se 001_a fosse reaplicada, t1 passaria a existir.
      expect(await runner().up(), ['002_b']);
      expect((await db.execute("select to_regclass('t1')")).first[0], isNull);
      final rows = await db.execute(
        'select version, checksum is not null from schema_migrations order by 1',
      );
      expect(rows.map((r) => [r[0], r[1]]), [
        ['001_a', true],
        ['002_b', true],
      ]);
    });
  });
}
