import 'dart:io';

import 'package:limit_breaker_local_api/database/local_database_initializer.dart';
import 'package:limit_breaker_local_api/database/migration_runner.dart';

const _usage = '''Uso: dart run bin/migrate.dart <comando>

  status  lista migrações aplicadas, pendentes e alteradas
  up      aplica as pendentes em ordem (idempotente)
  verify  falha (exit 1) se um arquivo aplicado mudou ou há lacuna

A conexão vem de DATABASE_URL (ambiente ou server/.env).''';

/// Lê DATABASE_URL do ambiente ou de `.env` (diretório atual ou server/).
String? _databaseUrl() {
  final fromEnvironment = Platform.environment['DATABASE_URL'];
  if (fromEnvironment != null && fromEnvironment.isNotEmpty) {
    return fromEnvironment;
  }
  final candidates = [
    File('.env'),
    File.fromUri(Platform.script.resolve('../.env')),
  ];
  for (final file in candidates) {
    if (!file.existsSync()) continue;
    for (final line in file.readAsLinesSync()) {
      if (line.startsWith('DATABASE_URL=')) {
        return line
            .substring(13)
            .trim()
            .replaceAll(RegExp('^["\']|["\']\$'), '');
      }
    }
  }
  return null;
}

Future<void> main(List<String> args) async => exit(await _run(args));

Future<int> _run(List<String> args) async {
  final command = args.isEmpty ? '' : args.first;
  if (!const {'status', 'up', 'verify'}.contains(command)) {
    stderr.writeln(_usage);
    return 64;
  }
  final url = _databaseUrl();
  if (url == null) {
    stderr.writeln('Defina DATABASE_URL (ambiente ou server/.env).');
    return 2;
  }

  if (command == 'up') {
    try {
      await LocalDatabaseInitializer.ensureCreated(url);
    } on StateError catch (e) {
      stderr.writeln(e.message);
      return 1;
    }
    stdout.writeln('Banco atualizado.');
    return 0;
  }

  final connection = await LocalDatabaseInitializer.open(url);
  try {
    final runner = MigrationRunner(
      connection,
      loadMigrations(defaultMigrationsDirectory()),
    );
    await runner.ensureTable();
    if (command == 'status') {
      for (final s in await runner.status()) {
        stdout.writeln('${_label(s.state).padRight(10)} ${s.version}');
      }
      return 0;
    }
    final problems = await runner.verify();
    if (problems.isEmpty) {
      stdout.writeln('OK: migrações consistentes.');
      return 0;
    }
    problems.forEach(stderr.writeln);
    return 1;
  } finally {
    await connection.close();
  }
}

String _label(MigrationState state) => switch (state) {
  MigrationState.applied => 'aplicada',
  MigrationState.pending => 'pendente',
  MigrationState.changed => 'ALTERADA',
  MigrationState.missingFile => 'SEM ARQUIVO',
};
