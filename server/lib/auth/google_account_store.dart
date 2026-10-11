import 'dart:math';

import 'package:postgres/postgres.dart';

import '../friends/friend_code.dart';
import 'google_token_verifier.dart';

class GoogleAccountConflict implements Exception {}

class GoogleAccount {
  const GoogleAccount({
    required this.userId,
    required this.profileId,
    required this.email,
    required this.displayName,
    required this.userType,
    required this.isActive,
    required this.isNewAccount,
    required this.onboardingComplete,
  });
  final String userId;
  final String profileId;
  final String email;
  final String displayName;
  final String userType;
  final bool isActive;
  final bool isNewAccount;
  final bool onboardingComplete;
}

/// Vincula uma identidade verificada a uma conta local de forma transacional.
class GoogleAccountStore {
  GoogleAccountStore(this._db, {String Function(String)? usernameForEmail})
    : _usernameForEmail = usernameForEmail ?? generatedGoogleUsername;

  final Connection _db;
  final String Function(String) _usernameForEmail;

  Future<GoogleAccount> resolve(GoogleIdentity identity) async {
    for (var attempt = 0; attempt < 6; attempt++) {
      try {
        return await _db.runTx((tx) async {
          final bySub = await tx.execute(
            Sql.named(
              'select id::text from app_profiles where google_sub = @sub for update',
            ),
            parameters: {'sub': identity.sub},
          );
          if (bySub.isNotEmpty) {
            return _account(tx, bySub.single[0]! as String, false);
          }

          final byEmail = await tx.execute(
            Sql.named(
              'select id::text, google_sub from app_profiles '
              'where lower(email) = @email for update',
            ),
            parameters: {'email': identity.email},
          );
          String profileId;
          var isNew = false;
          if (byEmail.isNotEmpty) {
            final existingSub = byEmail.single[1] as String?;
            if (existingSub != null && existingSub != identity.sub) {
              throw GoogleAccountConflict();
            }
            profileId = byEmail.single[0]! as String;
            await tx.execute(
              Sql.named(
                'update app_profiles set google_sub = @sub where id = @id',
              ),
              parameters: {'sub': identity.sub, 'id': profileId},
            );
          } else {
            final local = identity.email.split('@').first;
            final name = (identity.name ?? local).trim();
            final displayName = name.length < 2
                ? 'Google user'
                : name.substring(0, min(name.length, 50));
            final inserted = await tx.execute(
              Sql.named(
                'insert into app_profiles '
                '(email, display_name, google_sub, friend_code) '
                'values (@email, @name, @sub, @friendCode) returning id::text',
              ),
              parameters: {
                'email': identity.email,
                'name': displayName,
                'sub': identity.sub,
                'friendCode': generateFriendCode(),
              },
            );
            profileId = inserted.single[0]! as String;
            isNew = true;
          }
          final user = await tx.execute(
            Sql.named('select id::text from users where profile_id = @id'),
            parameters: {'id': profileId},
          );
          if (user.isEmpty) {
            final name = identity.name?.trim();
            final displayName = name == null || name.length < 2
                ? 'Google user'
                : name.substring(0, min(name.length, 50));
            await tx.execute(
              Sql.named(
                'insert into users '
                '(profile_id, username, display_name, password_hash) '
                'values (@id, @username, @name, null)',
              ),
              parameters: {
                'id': profileId,
                'username': _usernameForEmail(identity.email),
                'name': displayName,
              },
            );
          }
          return _account(tx, profileId, isNew);
        });
      } on ServerException catch (error) {
        if (error.code != '23505' && error.code != '40001') rethrow;
        if (attempt == 5) rethrow;
      }
    }
    throw StateError('Não foi possível resolver a conta Google.');
  }

  Future<GoogleAccount> _account(
    TxSession tx,
    String profileId,
    bool isNew,
  ) async {
    final rows = await tx.execute(
      Sql.named(
        'select u.id::text, p.email, p.display_name, '
        'u.user_type::text, u.is_active, '
        'exists(select 1 from onboarding_profiles o '
        'where o.profile_id = p.id and o.completed_at is not null) '
        'from app_profiles p join users u on u.profile_id = p.id '
        'where p.id = @id',
      ),
      parameters: {'id': profileId},
    );
    if (rows.isEmpty) throw StateError('Perfil Google sem conta local.');
    final row = rows.single;
    return GoogleAccount(
      userId: row[0]! as String,
      profileId: profileId,
      email: row[1]! as String,
      displayName: row[2]! as String,
      userType: row[3]! as String,
      isActive: row[4] == true,
      isNewAccount: isNew,
      onboardingComplete: row[5] == true,
    );
  }
}

String generatedGoogleUsername(String email) {
  final local = email.split('@').first.toLowerCase();
  final cleaned = local
      .replaceAll(RegExp('[^a-z0-9]+'), '_')
      .replaceAll(RegExp('^_+|_+\$'), '');
  final base = cleaned.length < 3 ? 'user' : cleaned;
  const alphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final random = Random.secure();
  final suffix = List.generate(
    6,
    (_) => alphabet[random.nextInt(alphabet.length)],
  ).join();
  return '${base.substring(0, min(base.length, 23))}_$suffix';
}
