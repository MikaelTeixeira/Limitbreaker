import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:postgres/postgres.dart';

/// Arquivo `database/migrations/*.sql`; a versão é o nome sem `.sql`.
class Migration {
  Migration(this.version, this.sql) : checksum = migrationChecksum(sql);
  final String version;
  final String sql;
  final String checksum;
}

/// SHA-256 do texto com quebras de linha normalizadas (estável entre
/// Windows e Linux, com ou sem autocrlf).
String migrationChecksum(String sql) =>
    sha256.convert(utf8.encode(sql.replaceAll('\r\n', '\n'))).toString();

/// Lê as migrações do diretório, em ordem de nome.
List<Migration> loadMigrations(Directory directory) {
  if (!directory.existsSync()) {
    throw StateError(
      'Diretório de migrações não encontrado: ${directory.path}',
    );
  }
  final files =
      directory
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.sql'))
          .toList()
        ..sort(
          (a, b) => a.uri.pathSegments.last.compareTo(b.uri.pathSegments.last),
        );
  return [
    for (final file in files)
      Migration(
        file.uri.pathSegments.last.replaceAll(RegExp(r'\.sql$'), ''),
        file.readAsStringSync(),
      ),
  ];
}

/// Localiza `database/migrations` a partir do script ou do diretório atual.
Directory defaultMigrationsDirectory() {
  final starts = [File.fromUri(Platform.script).parent, Directory.current];
  for (final start in starts) {
    var dir = start.absolute;
    for (var i = 0; i < 5; i++) {
      final candidate = Directory('${dir.path}/database/migrations');
      if (candidate.existsSync()) return candidate;
      dir = dir.parent;
    }
  }
  throw StateError('database/migrations não encontrado.');
}

enum MigrationState { applied, pending, changed, missingFile }

class MigrationStatus {
  const MigrationStatus(this.version, this.state);
  final String version;
  final MigrationState state;
}

/// Controla `schema_migrations(version, checksum, applied_at)`.
class MigrationRunner {
  MigrationRunner(this._db, this.migrations);
  final Connection _db;
  final List<Migration> migrations;

  /// Cria a tabela, converte o formato antigo (`filename`) e preenche os
  /// checksums que faltam com o arquivo atual (backfill sem reaplicar).
  Future<void> ensureTable() async {
    await _db.runTx((tx) async {
      await tx.execute('select pg_advisory_xact_lock(727274)');
      await tx.execute('''
        create table if not exists schema_migrations (
          version text primary key,
          checksum text,
          applied_at timestamptz not null default now()
        )
      ''');
      final legacy = await tx.execute(
        "select 1 from information_schema.columns where table_schema = current_schema() and table_name = 'schema_migrations' and column_name = 'filename'",
      );
      if (legacy.isNotEmpty) {
        await tx.execute(
          'alter table schema_migrations add column if not exists version text',
        );
        await tx.execute(
          'alter table schema_migrations add column if not exists checksum text',
        );
        await tx.execute(
          r"update schema_migrations set version = regexp_replace(filename, '\.sql$', '') where version is null",
        );
        await tx.execute('alter table schema_migrations drop column filename');
        await tx.execute(
          'alter table schema_migrations alter column version set not null',
        );
        await tx.execute(
          'alter table schema_migrations add primary key (version)',
        );
      }
      for (final migration in migrations) {
        await tx.execute(
          Sql.named(
            'update schema_migrations set checksum = @checksum where version = @version and checksum is null',
          ),
          parameters: {
            'checksum': migration.checksum,
            'version': migration.version,
          },
        );
      }
    });
  }

  Future<Map<String, String?>> _applied() async {
    final rows = await _db.execute(
      'select version, checksum from schema_migrations order by version',
    );
    return {for (final r in rows) r[0]! as String: r[1] as String?};
  }

  /// Estado de cada migração conhecida e de versões aplicadas sem arquivo.
  Future<List<MigrationStatus>> status() async {
    final applied = await _applied();
    final known = {for (final m in migrations) m.version: m};
    return [
      for (final m in migrations)
        MigrationStatus(
          m.version,
          !applied.containsKey(m.version)
              ? MigrationState.pending
              : applied[m.version] == m.checksum
              ? MigrationState.applied
              : MigrationState.changed,
        ),
      for (final v in applied.keys)
        if (!known.containsKey(v))
          MigrationStatus(v, MigrationState.missingFile),
    ]..sort((a, b) => a.version.compareTo(b.version));
  }

  /// Problemas que fazem `verify` falhar: arquivo alterado, arquivo
  /// ausente ou lacuna (pendente mais antiga que uma aplicada).
  Future<List<String>> verify() async {
    final statuses = await status();
    final newestApplied = statuses
        .where((s) => s.state != MigrationState.pending)
        .map((s) => s.version)
        .fold<String?>(null, (a, b) => a == null || b.compareTo(a) > 0 ? b : a);
    return [
      for (final s in statuses)
        if (s.state == MigrationState.changed)
          '${s.version}: arquivo alterado depois de aplicado (checksum diferente).'
        else if (s.state == MigrationState.missingFile)
          '${s.version}: aplicada, mas o arquivo não existe.'
        else if (s.state == MigrationState.pending &&
            newestApplied != null &&
            s.version.compareTo(newestApplied) < 0)
          '${s.version}: pendente, porém anterior a ${newestApplied} (lacuna).',
    ];
  }

  /// Aplica as pendentes em ordem, cada uma em sua transação. Recusa
  /// continuar se houver arquivo alterado ou lacuna. Devolve as aplicadas.
  Future<List<String>> up() async {
    await ensureTable();
    final problems = await verify();
    if (problems.isNotEmpty) {
      throw StateError('Migrações inconsistentes:\n${problems.join('\n')}');
    }
    final done = <String>[];
    for (final migration in migrations) {
      final applied = await _db.runTx((tx) async {
        await tx.execute('select pg_advisory_xact_lock(727274)');
        final exists = await tx.execute(
          Sql.named('select 1 from schema_migrations where version = @v'),
          parameters: {'v': migration.version},
        );
        if (exists.isNotEmpty) return false;
        for (final statement in sqlStatements(migration.sql)) {
          await tx.execute(statement);
        }
        await tx.execute(
          Sql.named(
            'insert into schema_migrations (version, checksum) values (@v, @c)',
          ),
          parameters: {'v': migration.version, 'c': migration.checksum},
        );
        return true;
      });
      if (applied) done.add(migration.version);
    }
    return done;
  }
}

/// Separa comandos SQL sem dividir ponto e vírgula dentro de textos.
Iterable<String> sqlStatements(String source) sync* {
  final statement = StringBuffer();
  var insideText = false;

  for (var index = 0; index < source.length; index++) {
    final character = source[index];
    statement.write(character);

    if (!insideText && character == '-' && source.startsWith('--', index)) {
      // Comentário de linha: copia sem interpretar aspas nem ponto e vírgula.
      while (index + 1 < source.length && source[index + 1] != '\n') {
        statement.write(source[++index]);
      }
      continue;
    }

    if (character == "'") {
      final isEscapedQuote =
          insideText && index + 1 < source.length && source[index + 1] == "'";
      if (isEscapedQuote) {
        statement.write(source[++index]);
      } else {
        insideText = !insideText;
      }
    }

    if (character == ';' && !insideText) {
      final sql = statement.toString().trim();
      if (sql.isNotEmpty) yield sql;
      statement.clear();
    }
  }

  final remaining = statement.toString().trim();
  if (remaining.isNotEmpty) yield remaining;
}
