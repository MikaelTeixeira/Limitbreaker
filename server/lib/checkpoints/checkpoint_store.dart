import 'package:postgres/postgres.dart';

class Checkpoint {
  const Checkpoint({
    required this.id,
    required this.title,
    required this.unit,
    required this.targetValue,
    required this.currentValue,
    required this.completedAt,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String? unit;
  final double targetValue;
  final double currentValue;
  final DateTime? completedAt;
  final DateTime createdAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'unit': unit,
    'targetValue': targetValue,
    'currentValue': currentValue,
    'completedAt': completedAt?.toUtc().toIso8601String(),
    'createdAt': createdAt.toUtc().toIso8601String(),
  };
}

/// Alteração parcial; [unit] só é aplicada quando [setUnit] é verdadeiro
/// (permite limpar a unidade com nulo).
class CheckpointPatch {
  const CheckpointPatch({
    this.title,
    this.targetValue,
    this.currentValue,
    this.unit,
    this.setUnit = false,
  });

  final String? title;
  final double? targetValue;
  final double? currentValue;
  final String? unit;
  final bool setUnit;
}

/// O perfil já tem [maxCheckpointsPerProfile] checkpoints.
class CheckpointLimitReached implements Exception {
  const CheckpointLimitReached();
}

const maxCheckpointsPerProfile = 50;

/// Persistência de checkpoints pessoais, sempre indexada pelo perfil da sessão.
abstract interface class CheckpointStore {
  /// Mais recentes primeiro.
  Future<List<Checkpoint>> list(String profileId);

  /// Lança [CheckpointLimitReached] no limite por perfil.
  Future<Checkpoint> create(
    String profileId,
    String title,
    double targetValue,
    String? unit,
  );

  /// Aplica [patch]; `completedAt` é definido aqui (atual >= meta). Nulo se
  /// não existir ou for de outro perfil.
  Future<Checkpoint?> update(
    String profileId,
    String checkpointId,
    CheckpointPatch patch,
  );

  /// Exclusão física; falso se não existir ou for de outro perfil.
  Future<bool> delete(String profileId, String checkpointId);
}

const _columns =
    'id::text, title, unit, target_value::float8, current_value::float8, completed_at, created_at';

class PostgresCheckpointStore implements CheckpointStore {
  PostgresCheckpointStore(this._db);
  final Connection _db;

  Checkpoint _row(List<Object?> r) => Checkpoint(
    id: r[0] as String,
    title: r[1] as String,
    unit: r[2] as String?,
    targetValue: (r[3] as num).toDouble(),
    currentValue: (r[4] as num).toDouble(),
    completedAt: r[5] as DateTime?,
    createdAt: r[6] as DateTime,
  );

  @override
  Future<List<Checkpoint>> list(String profileId) async {
    final rows = await _db.execute(
      Sql.named(
        'select $_columns from checkpoints where profile_id = @p order by created_at desc, id',
      ),
      parameters: {'p': profileId},
    );
    return [for (final r in rows) _row(r)];
  }

  @override
  Future<Checkpoint> create(
    String profileId,
    String title,
    double targetValue,
    String? unit,
  ) => _db.runTx((tx) async {
    // Serializa criações do mesmo perfil para o limite não ser furado.
    await tx.execute(
      Sql.named('select pg_advisory_xact_lock(hashtext(@p))'),
      parameters: {'p': 'checkpoints:$profileId'},
    );
    final count = await tx.execute(
      Sql.named('select count(*)::int from checkpoints where profile_id = @p'),
      parameters: {'p': profileId},
    );
    if ((count.first[0] as int) >= maxCheckpointsPerProfile) {
      throw const CheckpointLimitReached();
    }
    final rows = await tx.execute(
      Sql.named(
        'insert into checkpoints (profile_id, title, unit, target_value) values (@p, @t, @u, @v) returning $_columns',
      ),
      parameters: {'p': profileId, 't': title, 'u': unit, 'v': targetValue},
    );
    return _row(rows.first);
  });

  @override
  Future<Checkpoint?> update(
    String profileId,
    String checkpointId,
    CheckpointPatch patch,
  ) => _db.runTx((tx) async {
    final current = await tx.execute(
      Sql.named(
        'select $_columns from checkpoints where id = @i and profile_id = @p for update',
      ),
      parameters: {'i': checkpointId, 'p': profileId},
    );
    if (current.isEmpty) return null;
    final c = _row(current.first);
    final target = _round2(patch.targetValue ?? c.targetValue);
    final value = _round2(patch.currentValue ?? c.currentValue);
    final rows = await tx.execute(
      Sql.named(
        'update checkpoints set title = @t, unit = @u, target_value = @tv, current_value = @cv, '
        'completed_at = case when @done then coalesce(completed_at, now()) else null end, '
        'updated_at = now() where id = @i and profile_id = @p returning $_columns',
      ),
      parameters: {
        'i': checkpointId,
        'p': profileId,
        't': patch.title ?? c.title,
        'u': patch.setUnit ? patch.unit : c.unit,
        'tv': target,
        'cv': value,
        'done': value >= target,
      },
    );
    return _row(rows.first);
  });

  @override
  Future<bool> delete(String profileId, String checkpointId) async {
    final rows = await _db.execute(
      Sql.named(
        'delete from checkpoints where id = @i and profile_id = @p returning 1',
      ),
      parameters: {'i': checkpointId, 'p': profileId},
    );
    return rows.isNotEmpty;
  }
}

double _round2(double v) => (v * 100).roundToDouble() / 100;
