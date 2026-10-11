import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:postgres/postgres.dart';

/// Motivos de falha da exclusão de conta, traduzidos em HTTP pelas rotas.
enum AccountFailure { notFound, lastAdmin, cannotDeleteAdmin, useSelfDelete }

class AccountException implements Exception {
  const AccountException(this.failure);
  final AccountFailure failure;
}

/// Sessão autenticada: conta, perfil (pode não existir) e permissão.
class AccountSession {
  const AccountSession({
    required this.userId,
    required this.profileId,
    required this.isAdministrator,
    required this.isActive,
  });
  final String userId;
  final String? profileId;
  final bool isAdministrator;
  final bool isActive;
}

/// Exclusão definitiva de contas e de todos os dados do perfil, numa única
/// transação. Não registra nenhum dado pessoal.
class AccountStore {
  AccountStore(this._db);
  final Connection _db;

  /// Sessão válida para o token bruto, ou nulo.
  Future<AccountSession?> sessionForToken(String token) async {
    final hash = sha256.convert(utf8.encode(token)).toString();
    final rows = await _db.execute(
      Sql.named(
        'select s.user_id::text, s.profile_id::text, u.user_type::text, u.is_active '
        'from local_sessions s join users u on u.id = s.user_id '
        'where s.token_hash = @hash and s.expires_at > now()',
      ),
      parameters: {'hash': hash},
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    return AccountSession(
      userId: row[0]! as String,
      profileId: row[1] as String?,
      isAdministrator: row[2] == 'administrator',
      isActive: row[3] == true,
    );
  }

  /// Hash BCrypt da senha da conta, ou nulo se a conta não existe.
  Future<String?> passwordHash(String userId) async {
    final rows = await _db.execute(
      Sql.named('select password_hash from users where id = @id'),
      parameters: {'id': userId},
    );
    return rows.isEmpty ? null : rows.first[0] as String?;
  }

  /// Identidade Google vinculada à conta, se existir.
  Future<String?> googleSubForUser(String userId) async {
    final rows = await _db.execute(
      Sql.named(
        'select p.google_sub from users u '
        'join app_profiles p on p.id = u.profile_id where u.id = @id',
      ),
      parameters: {'id': userId},
    );
    return rows.isEmpty ? null : rows.single[0] as String?;
  }

  /// A própria conta se exclui. Falha com [AccountFailure.lastAdmin] se for o
  /// último administrador ativo.
  Future<void> deleteSelf(AccountSession session) => _db.runTx((tx) async {
    final admins = await tx.execute(
      "select id::text from users where user_type = 'administrator' and is_active order by id for update",
    );
    final isActiveAdmin =
        session.isAdministrator &&
        admins.any((row) => row[0] == session.userId);
    if (isActiveAdmin && admins.length == 1) {
      throw const AccountException(AccountFailure.lastAdmin);
    }
    final exists = await tx.execute(
      Sql.named('select 1 from users where id = @id for update'),
      parameters: {'id': session.userId},
    );
    if (exists.isEmpty) throw const AccountException(AccountFailure.notFound);
    await _erase(tx, session.userId, 'self');
  });

  /// Administrador exclui uma conta standard.
  Future<void> deleteByAdmin({
    required String adminUserId,
    required String targetUserId,
  }) => _db.runTx((tx) async {
    if (targetUserId == adminUserId) {
      throw const AccountException(AccountFailure.useSelfDelete);
    }
    final target = await tx.execute(
      Sql.named('select user_type::text from users where id = @id for update'),
      parameters: {'id': targetUserId},
    );
    if (target.isEmpty) throw const AccountException(AccountFailure.notFound);
    if (target.first[0] == 'administrator') {
      throw const AccountException(AccountFailure.cannotDeleteAdmin);
    }
    await _erase(tx, targetUserId, 'admin');
  });

  Future<void> _erase(TxSession tx, String userId, String reason) async {
    final userRow = await tx.execute(
      Sql.named('select profile_id::text from users where id = @id'),
      parameters: {'id': userId},
    );
    final profileId = userRow.first[0] as String?;
    if (profileId != null) {
      final params = {'p': profileId};
      // Conversas diretas somem inteiras, com as mensagens do outro lado.
      await tx.execute(
        Sql.named(
          "delete from conversations where kind = 'direct' and id in "
          '(select conversation_id from conversation_members where profile_id = @p)',
        ),
        parameters: params,
      );
      final groups = await tx.execute(
        Sql.named(
          "select c.id::text from conversations c "
          "join conversation_members cm on cm.conversation_id = c.id "
          "where cm.profile_id = @p and c.kind = 'group' "
          'order by c.id for update of c',
        ),
        parameters: params,
      );
      await tx.execute(
        Sql.named('delete from conversation_members where profile_id = @p'),
        parameters: params,
      );
      for (final group in groups) {
        final conversation = {'c': group[0]};
        final members = await tx.execute(
          Sql.named(
            'select profile_id::text, role from conversation_members '
            'where conversation_id = @c order by joined_at, profile_id',
          ),
          parameters: conversation,
        );
        if (members.isEmpty) {
          await tx.execute(
            Sql.named('delete from conversations where id = @c'),
            parameters: conversation,
          );
        } else if (!members.any((m) => m[1] == 'admin')) {
          await tx.execute(
            Sql.named(
              "update conversation_members set role = 'admin' "
              'where conversation_id = @c and profile_id = @oldest',
            ),
            parameters: {...conversation, 'oldest': members.first[0]},
          );
        }
      }
      // Cascata: sessões, treinos, rotinas, checkpoints, onboarding, saúde,
      // prioridades, limitações, convites, amizades, mensagens e a conta.
      await tx.execute(
        Sql.named('delete from app_profiles where id = @p'),
        parameters: params,
      );
    }
    await tx.execute(
      Sql.named('delete from users where id = @id'),
      parameters: {'id': userId},
    );
    await tx.execute(
      Sql.named('insert into account_deletions (reason) values (@reason)'),
      parameters: {'reason': reason},
    );
  }
}
