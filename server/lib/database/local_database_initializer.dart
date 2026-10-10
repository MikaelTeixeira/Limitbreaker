import 'dart:io';

import 'package:postgres/postgres.dart';

import 'migration_runner.dart';

/// Prepara o PostgreSQL local usado pela API de desenvolvimento.
///
/// A classe cria o banco indicado na URL, quando necessário, e aplica cada
/// migração pendente uma única vez, registrando versão e checksum em
/// `schema_migrations`. O usuário do PostgreSQL precisa da permissão
/// `CREATEDB` apenas na primeira execução em uma máquina nova.
class LocalDatabaseInitializer {
  /// Impede instâncias, pois a classe oferece apenas operações estáticas.
  LocalDatabaseInitializer._();

  /// Cria o banco e aplica as migrações pendentes para a URL informada.
  static Future<void> ensureCreated(String databaseUrl) async {
    final databaseName = _databaseName(databaseUrl);
    await _createDatabaseWhenMissing(databaseUrl, databaseName);

    final connection = await open(databaseUrl);
    try {
      final runner = MigrationRunner(
        connection,
        loadMigrations(defaultMigrationsDirectory()),
      );
      for (final version in await runner.up()) {
        stdout.writeln('Migração aplicada: $version');
      }
    } finally {
      await connection.close();
    }
  }

  /// Conecta ao banco administrativo e cria o banco da aplicação se faltar.
  static Future<void> _createDatabaseWhenMissing(
    String databaseUrl,
    String databaseName,
  ) async {
    final administrationUrl = _withDatabase(databaseUrl, 'postgres');
    final connection = await open(administrationUrl);
    try {
      final result = await connection.execute(
        Sql.named('select 1 from pg_database where datname = @name'),
        parameters: {'name': databaseName},
      );
      if (result.isEmpty) {
        await connection.execute('create database "$databaseName"');
        stdout.writeln('Banco local "$databaseName" criado.');
      }
    } finally {
      await connection.close();
    }
  }

  /// Abre uma conexão local sem exigir SSL durante o desenvolvimento.
  static Future<Connection> open(String url) => Connection.openFromUrl(
    url.contains('?') ? '$url&sslmode=disable' : '$url?sslmode=disable',
  );

  /// Extrai e valida o nome do banco presente na URL de conexão.
  static String _databaseName(String databaseUrl) {
    final name = Uri.parse(databaseUrl).pathSegments.last;
    if (!RegExp(r'^[A-Za-z0-9_]+$').hasMatch(name)) {
      throw FormatException('Nome de banco inválido: $name');
    }
    return name;
  }

  /// Troca o banco da URL, preservando host, credenciais e parâmetros.
  static String _withDatabase(String databaseUrl, String databaseName) {
    final uri = Uri.parse(databaseUrl);
    return uri.replace(path: '/$databaseName').toString();
  }
}
