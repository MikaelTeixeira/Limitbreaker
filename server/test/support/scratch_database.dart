import 'dart:io';

import 'package:limit_breaker_local_api/database/local_database_initializer.dart';
import 'package:postgres/postgres.dart';

/// Banco PostgreSQL descartável para testes que não podem tocar dados reais.
class ScratchDatabase {
  ScratchDatabase._(this._adminUrl, this.name, this.url, this.connection);

  final String _adminUrl;
  final String name;
  final String url;
  final Connection connection;

  /// Cria `lb_scratch_<n>` com todas as migrações, ou devolve o motivo do skip.
  static Future<(ScratchDatabase?, String?)> create({
    bool migrate = true,
  }) async {
    final base = _databaseUrl();
    if (base == null) return (null, 'DATABASE_URL não definido.');
    final name = 'lb_scratch_${DateTime.now().microsecondsSinceEpoch}';
    final uri = Uri.parse(base);
    final url = uri.replace(path: '/$name').toString();
    final adminUrl = uri.replace(path: '/postgres').toString();
    try {
      if (migrate) {
        await LocalDatabaseInitializer.ensureCreated(url);
      } else {
        final admin = await LocalDatabaseInitializer.open(adminUrl);
        try {
          await admin.execute('create database "$name"');
        } finally {
          await admin.close();
        }
      }
      final connection = await LocalDatabaseInitializer.open(url);
      return (ScratchDatabase._(adminUrl, name, url, connection), null);
    } on SocketException {
      return (null, 'PostgreSQL local indisponível.');
    }
  }

  Future<void> dispose() async {
    await connection.close();
    final admin = await LocalDatabaseInitializer.open(_adminUrl);
    try {
      await admin.execute('drop database if exists "$name" with (force)');
    } finally {
      await admin.close();
    }
  }
}

String? _databaseUrl() {
  final env = Platform.environment['DATABASE_URL'];
  if (env != null && env.isNotEmpty) return env;
  final file = File('.env');
  if (!file.existsSync()) return null;
  for (final line in file.readAsLinesSync()) {
    if (line.startsWith('DATABASE_URL=')) return line.substring(13).trim();
  }
  return null;
}
