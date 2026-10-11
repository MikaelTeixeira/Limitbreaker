import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:bcrypt/bcrypt.dart';
import 'package:crypto/crypto.dart';
import 'package:limit_breaker_local_api/accounts/account_store.dart';
import 'package:limit_breaker_local_api/auth/register_conflict.dart';
import 'package:limit_breaker_local_api/auth/register_fields.dart';
import 'package:limit_breaker_local_api/auth/google_account_store.dart';
import 'package:limit_breaker_local_api/auth/google_token_verifier.dart';
import 'package:limit_breaker_local_api/checkpoints/checkpoint_store.dart';
import 'package:limit_breaker_local_api/database/local_database_initializer.dart';
import 'package:limit_breaker_local_api/chat/chat_store.dart';
import 'package:limit_breaker_local_api/friends/friend_code.dart';
import 'package:limit_breaker_local_api/friends/friend_store.dart';
import 'package:limit_breaker_local_api/http/account_routes.dart';
import 'package:limit_breaker_local_api/http/availability_routes.dart';
import 'package:limit_breaker_local_api/http/google_auth_routes.dart';
import 'package:limit_breaker_local_api/http/chat_routes.dart';
import 'package:limit_breaker_local_api/http/checkpoint_routes.dart';
import 'package:limit_breaker_local_api/http/friend_routes.dart';
import 'package:limit_breaker_local_api/http/cors.dart';
import 'package:limit_breaker_local_api/http/onboarding_routes.dart';
import 'package:limit_breaker_local_api/http/ranking_routes.dart';
import 'package:limit_breaker_local_api/http/routine_routes.dart';
import 'package:limit_breaker_local_api/ranking/ranking_store.dart';
import 'package:limit_breaker_local_api/http/workout_routes.dart';
import 'package:limit_breaker_local_api/onboarding/onboarding_store.dart';
import 'package:limit_breaker_local_api/routines/routine_store.dart';
import 'package:limit_breaker_local_api/workouts/workout_store.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';

/// Inicializa o banco, registra as rotas e inicia a API local na porta 8080.
Future<void> main() async {
  final url = Platform.environment['DATABASE_URL'];
  if (url == null || url.isEmpty) throw StateError('Defina DATABASE_URL.');
  await LocalDatabaseInitializer.ensureCreated(url);
  final db = await Connection.openFromUrl(
    url.contains('?') ? '$url&sslmode=disable' : '$url?sslmode=disable',
  );
  final api = LocalApi(db);
  final googleVerifier = GoogleIdTokenVerifier(
    webClientId: Platform.environment['GOOGLE_CLIENT_ID'] ?? '',
    androidClientId: Platform.environment['GOOGLE_ANDROID_CLIENT_ID'] ?? '',
  );
  final google = GoogleAuthRoutes(
    verifier: googleVerifier,
    accounts: GoogleAccountStore(db),
    createSession: api._session,
  );
  final availability = AvailabilityRoutes(db);
  final onboarding = OnboardingRoutes(
    resolveProfile: api._profileId,
    store: PostgresOnboardingStore(db),
  );
  final routines = RoutineRoutes(
    resolveProfile: api._profileId,
    store: PostgresRoutineStore(db),
  );
  final checkpoints = CheckpointRoutes(
    resolveProfile: api._profileId,
    store: PostgresCheckpointStore(db),
  );
  final friends = FriendRoutes(
    resolveProfile: api._profileId,
    store: FriendStore(db),
  );
  final chat = ChatRoutes(resolveProfile: api._profileId, store: ChatStore(db));
  final ranking = RankingRoutes(
    resolveProfile: api._profileId,
    store: RankingStore(db),
    friends: FriendStore(db),
  );
  final accounts = AccountRoutes(
    store: AccountStore(db),
    googleVerifier: googleVerifier,
  );
  final workouts = WorkoutRoutes(
    resolveProfile: api._profileId,
    store: PostgresWorkoutStore(db),
  );
  final router = Router()
    ..get('/health', api.health)
    ..post('/auth/register', api.register)
    ..post('/auth/google', google.login)
    ..get('/auth/availability', availability.check)
    ..post('/auth/login', api.login)
    ..get('/me', api.me)
    ..delete('/me', accounts.deleteMe)
    ..get('/me/ranking', ranking.ranking)
    ..get('/me/progress', ranking.myProgress)
    ..get('/me/onboarding', onboarding.get)
    ..put('/me/onboarding', onboarding.put)
    ..get('/me/workout-suggestions', onboarding.suggestions)
    ..get('/workouts', workouts.list)
    ..post('/workouts', workouts.create)
    ..get('/workouts/last', routines.lastWorkout)
    ..patch('/workouts/<id>', workouts.update)
    ..delete('/workouts/<id>', workouts.delete)
    ..post('/workouts/<id>/restore', workouts.restore)
    ..get('/routines/today', routines.today)
    ..get('/routines', routines.list)
    ..post('/routines', routines.create)
    ..post('/routines/from-workout/<sessionId>', routines.fromWorkout)
    ..post('/routines/<id>/restore', routines.restore)
    ..patch('/routines/<id>', routines.rename)
    ..delete('/routines/<id>', routines.delete)
    ..get('/checkpoints', checkpoints.list)
    ..post('/checkpoints', checkpoints.create)
    ..patch('/checkpoints/<id>', checkpoints.update)
    ..delete('/checkpoints/<id>', checkpoints.delete)
    ..get('/me/friend-code', friends.code)
    ..get('/friends', friends.list)
    ..delete('/friends/<profileId>', friends.remove)
    ..get('/friends/<profileId>/progress', ranking.friendProgress)
    ..get('/friends/requests', friends.listRequests)
    ..post('/friends/requests', friends.sendRequest)
    ..post('/friends/requests/<id>/accept', friends.accept)
    ..post('/friends/requests/<id>/decline', friends.decline)
    ..get('/conversations', chat.list)
    ..post('/conversations', chat.create)
    ..get('/conversations/<id>/messages', chat.messages)
    ..post('/conversations/<id>/messages', chat.send)
    ..post('/conversations/<id>/members', chat.addMembers)
    ..delete('/conversations/<id>/members/<profileId>', chat.removeMember)
    ..delete('/messages/<id>', chat.deleteMessage)
    ..get('/admin/exercises', api.adminExercises)
    ..get('/admin/categories', api.adminCategories)
    ..post('/admin/exercises', api.createExercise)
    ..patch('/admin/exercises/<id>', api.renameExercise)
    ..delete('/admin/exercises/<id>', api.deleteExercise)
    ..get('/admin/users', api.adminUsers)
    ..patch('/admin/users/<id>', api.updateUser)
    ..delete('/admin/users/<id>', accounts.deleteUser)
    ..post('/admin/events', api.createEvent)
    ..patch('/admin/events/<id>/start', api.startEvent)
    ..patch('/admin/events/<id>/finish', api.finishEvent);
  final handler = const Pipeline()
      .addMiddleware(corsMiddleware)
      .addMiddleware((inner) {
        final logged = logRequests()(inner);
        return (request) => request.url.path == 'auth/availability'
            ? inner(request)
            : logged(request);
      })
      .addHandler(router.call);
  final server = await shelf_io.serve(
    handler,
    InternetAddress.loopbackIPv4,
    8080,
  );
  stdout.writeln('API local em http://${server.address.host}:${server.port}');
}

/// Implementa os endpoints da API e concentra o acesso autenticado ao banco.
class LocalApi {
  /// Recebe a conexão PostgreSQL usada por todos os endpoints da API.
  LocalApi(this.db);
  final Connection db;

  /// Confirma que a API consegue consultar o banco de dados.
  Future<Response> health(Request _) async {
    await db.execute('select 1');
    return _ok({'database': 'connected'});
  }

  /// Valida o cadastro, cria o perfil e armazena a senha com hash BCrypt.
  Future<Response> register(Request request) async {
    final body = await _body(request);
    if (body == null) return _bad('Dados inválidos.');
    final username = registrationUsername(body['username']);
    final email = registrationEmail(body['email']);
    final displayName = _text(body['displayName'], 2, 50);
    final password = _text(body['password'], 8, 128);
    final age = _int(body['age'], 13, 120);
    final height = _number(body['heightCm'], 80, 250);
    final weight = _number(body['weightKg'], 20, 400);
    if (username == null ||
        email == null ||
        displayName == null ||
        password == null ||
        age == null ||
        height == null ||
        weight == null)
      return _bad('Confira os campos do cadastro.');
    try {
      final profile = await db.runTx((tx) async {
        final inserted = await tx.execute(
          Sql.named(
            'insert into app_profiles (email, display_name, age, height_cm, weight_kg, friend_code) values (@email, @name, @age, @height, @weight, @friendCode) returning id::text as id, email, display_name',
          ),
          parameters: {
            'email': email,
            'name': displayName,
            'age': age,
            'height': height,
            'weight': weight,
            'friendCode': generateFriendCode(),
          },
        );
        final account = await tx.execute(
          Sql.named(
            'insert into users (profile_id, username, display_name, password_hash) values (@id, @username, @name, @hash) returning id::text as user_id, user_type::text as user_type',
          ),
          parameters: {
            'id': inserted.first[0],
            'username': username,
            'name': displayName,
            'hash': BCrypt.hashpw(password, BCrypt.gensalt()),
          },
        );
        return {
          ...inserted.first.toColumnMap(),
          ...account.first.toColumnMap(),
        };
      });
      return _ok({
        ...profile,
        'user_type': profile['user_type'],
        'token': await _session(
          userId: profile['user_id'].toString(),
          profileId: profile['id'].toString(),
        ),
      }, status: 201);
    } on ServerException catch (error) {
      final field = registerConflictField(error.code, error.constraintName);
      if (field == null) rethrow;
      return _ok({
        'error': switch (field) {
          'email' => 'Este e-mail já está cadastrado.',
          'username' => 'Este nome de usuário já está em uso.',
          _ => 'E-mail ou nome de usuário já cadastrado.',
        },
        'code': 'duplicate_$field',
      }, status: 409);
    }
  }

  /// Valida as credenciais e cria uma sessão para a conta autenticada.
  Future<Response> login(Request request) async {
    final body = await _body(request);
    final identifier = _text(body?['identifier'], 3, 320)?.toLowerCase();
    final password = _text(body?['password'], 8, 128);
    if (identifier == null || password == null)
      return _bad('Informe acesso e senha.');
    final result = await db.execute(
      Sql.named(
        'select u.id as user_id, u.user_type::text as user_type, u.is_active, u.profile_id, u.password_hash, p.id as profile_id_result, p.email, p.display_name from users u left join app_profiles p on p.id = u.profile_id where u.username = @value or p.email = @value limit 1',
      ),
      parameters: {'value': identifier},
    );
    final hash = result.isEmpty
        ? null
        : result.first.toColumnMap()['password_hash'] as String?;
    if (hash == null || hash.isEmpty || !BCrypt.checkpw(password, hash))
      return _unauthorized();
    final profile = result.first.toColumnMap();
    if (profile['is_active'] != true) return _unauthorized();
    return _ok({
      'id': profile['user_id'].toString(),
      'email': profile['email']?.toString(),
      'display_name': profile['display_name']?.toString(),
      'user_type': profile['user_type'].toString(),
      'token': await _session(
        userId: profile['user_id'].toString(),
        profileId: profile['profile_id']?.toString(),
      ),
    });
  }

  /// Retorna os dados básicos do perfil vinculado à sessão atual.
  Future<Response> me(Request request) async {
    final id = await _profileId(request);
    if (id == null) return _unauthorized();
    final result = await db.execute(
      Sql.named(
        'select p.id, p.email, p.display_name, p.age, p.height_cm, p.weight_kg, '
        'exists(select 1 from users u where u.profile_id = p.id '
        "and u.password_hash is not null and u.password_hash <> '') as has_password "
        'from app_profiles p where p.id = @id',
      ),
      parameters: {'id': id},
    );
    return result.isEmpty ? _unauthorized() : _ok(result.first.toColumnMap());
  }

  /// Lista exercícios e suas categorias para usuários administradores.
  Future<Response> adminExercises(Request request) async {
    if (await _adminContext(request) == null) return _unauthorized();
    final rows = await db.execute(
      'select e.id::text as id, e.name, c.id::text as category_id, c.name as category_name from exercises e join exercise_categories c on c.id = e.exercise_category_id order by c.name, e.name',
    );
    return _ok({'items': rows.map((row) => row.toColumnMap()).toList()});
  }

  /// Lista as categorias de exercícios disponíveis para administração.
  Future<Response> adminCategories(Request request) async {
    if (await _adminContext(request) == null) return _unauthorized();
    final rows = await db.execute(
      'select id::text as id, name from exercise_categories order by name',
    );
    return _ok({'items': rows.map((row) => row.toColumnMap()).toList()});
  }

  /// Cria um exercício na categoria escolhida por um administrador.
  Future<Response> createExercise(Request request) async {
    if (await _adminContext(request) == null) return _unauthorized();
    final body = await _body(request);
    final name = _text(body?['name'], 2, 100);
    final categoryId = _text(body?['categoryId'], 36, 36);
    if (name == null || categoryId == null)
      return _bad('Informe nome e categoria.');
    try {
      final row = await db.execute(
        Sql.named(
          'insert into exercises (name, exercise_category_id) values (@name, @category) returning id::text as id, name, exercise_category_id::text as exercise_category_id',
        ),
        parameters: {'name': name, 'category': categoryId},
      );
      return _ok(row.first.toColumnMap(), status: 201);
    } on ServerException catch (_) {
      return _conflict('Exercício duplicado ou categoria inválida.');
    }
  }

  /// Atualiza o nome de um exercício existente.
  Future<Response> renameExercise(Request request, String id) async {
    if (await _adminContext(request) == null) return _unauthorized();
    final name = _text((await _body(request))?['name'], 2, 100);
    if (name == null) return _bad('Informe um nome válido.');
    final result = await db.execute(
      Sql.named(
        'update exercises set name = @name where id = @id returning id::text as id, name',
      ),
      parameters: {'id': id, 'name': name},
    );
    return result.isEmpty
        ? Response.notFound('Não encontrado.')
        : _ok(result.first.toColumnMap());
  }

  /// Remove um exercício quando solicitado por um administrador.
  Future<Response> deleteExercise(Request request, String id) async {
    if (await _adminContext(request) == null) return _unauthorized();
    final result = await db.execute(
      Sql.named('delete from exercises where id = @id returning id'),
      parameters: {'id': id},
    );
    return result.isEmpty
        ? Response.notFound('Não encontrado.')
        : Response(204, headers: apiHeaders);
  }

  /// Lista contas e permissões visíveis para a área administrativa.
  Future<Response> adminUsers(Request request) async {
    if (await _adminContext(request) == null) return _unauthorized();
    final rows = await db.execute(
      'select id::text as id, username, display_name, user_type::text as user_type, is_active, created_at::text as created_at from users order by created_at desc',
    );
    return _ok({'items': rows.map((row) => row.toColumnMap()).toList()});
  }

  /// Atualiza situação, permissão ou senha de uma conta administrativa.
  Future<Response> updateUser(Request request, String id) async {
    final admin = await _adminContext(request);
    if (admin == null) return _unauthorized();
    final body = await _body(request);
    final active = body?['isActive'];
    final type = body?['userType'];
    final password = body?['password'];
    if (active is! bool && type is! String && password is! String)
      return _bad('Nenhuma alteração válida foi informada.');
    if (id == admin.userId && active == false)
      return _bad('Uma conta não pode desativar a si mesma.');
    if (type is String && !const {'standard', 'administrator'}.contains(type))
      return _bad('Tipo de conta inválido.');
    if (password is String && _text(password, 8, 128) == null)
      return _bad('A nova senha deve ter ao menos 8 caracteres.');
    final result = await db.execute(
      Sql.named(
        'update users set is_active = coalesce(@active, is_active), user_type = coalesce(cast(@type as user_type), user_type), password_hash = coalesce(@hash, password_hash) where id = @id returning id::text as id, username, display_name, user_type::text as user_type, is_active',
      ),
      parameters: {
        'id': id,
        'active': active,
        'type': type,
        'hash': password is String
            ? BCrypt.hashpw(password, BCrypt.gensalt())
            : null,
      },
    );
    return result.isEmpty
        ? Response.notFound('Não encontrado.')
        : _ok(result.first.toColumnMap());
  }

  /// Cria um evento com status inicial de agendado.
  Future<Response> createEvent(Request request) async {
    final admin = await _adminContext(request);
    if (admin == null) return _unauthorized();
    final title = _text((await _body(request))?['title'], 3, 100);
    if (title == null) return _bad('Informe o título do evento.');
    final result = await db.execute(
      Sql.named(
        "insert into app_events (title, status, created_by) values (@title, 'scheduled', @admin) returning id::text as id, title, status",
      ),
      parameters: {'title': title, 'admin': admin.userId},
    );
    return _ok(result.first.toColumnMap(), status: 201);
  }

  /// Marca um evento agendado como ativo.
  Future<Response> startEvent(Request request, String id) async =>
      _changeEventStatus(request, id, 'active');

  /// Marca um evento ativo como finalizado.
  Future<Response> finishEvent(Request request, String id) async =>
      _changeEventStatus(request, id, 'finished');

  /// Altera o status e registra o horário de início ou encerramento do evento.
  Future<Response> _changeEventStatus(
    Request request,
    String id,
    String status,
  ) async {
    if (await _adminContext(request) == null) return _unauthorized();
    final timestamp = status == 'active'
        ? 'started_at = now()'
        : 'finished_at = now()';
    final result = await db.execute(
      Sql.named(
        'update app_events set status = @status, $timestamp where id = @id and status <> \'finished\' returning id::text as id, title, status',
      ),
      parameters: {'id': id, 'status': status},
    );
    return result.isEmpty
        ? Response.notFound('Não encontrado.')
        : _ok(result.first.toColumnMap());
  }

  /// Gera, armazena apenas o hash e devolve um token de sessão temporário.
  Future<String> _session({required String userId, String? profileId}) async {
    final bytes = List<int>.generate(32, (_) => Random.secure().nextInt(256));
    final token = base64UrlEncode(bytes).replaceAll('=', '');
    await db.execute(
      Sql.named(
        'insert into local_sessions (token_hash, user_id, profile_id, expires_at) values (@hash, @user, @profile, now() + interval \'30 days\')',
      ),
      parameters: {
        'hash': sha256.convert(utf8.encode(token)).toString(),
        'user': userId,
        'profile': profileId,
      },
    );
    return token;
  }

  /// Obtém o identificador do perfil associado ao token enviado na requisição.
  Future<String?> _profileId(Request request) async {
    final header = request.headers['authorization'];
    if (header == null || !header.startsWith('Bearer ')) return null;
    final hash = sha256.convert(utf8.encode(header.substring(7))).toString();
    final row = await db.execute(
      Sql.named(
        'select profile_id from local_sessions where token_hash = @hash and expires_at > now()',
      ),
      parameters: {'hash': hash},
    );
    return row.isEmpty ? null : row.first[0]?.toString();
  }

  /// Confirma que a sessão pertence a uma conta administradora ativa.
  Future<_AuthContext?> _adminContext(Request request) async {
    final header = request.headers['authorization'];
    if (header == null || !header.startsWith('Bearer ')) return null;
    final hash = sha256.convert(utf8.encode(header.substring(7))).toString();
    final row = await db.execute(
      Sql.named(
        'select s.user_id, u.user_type::text as user_type, u.is_active from local_sessions s join users u on u.id = s.user_id where s.token_hash = @hash and s.expires_at > now()',
      ),
      parameters: {'hash': hash},
    );
    if (row.isEmpty) return null;
    final values = row.first.toColumnMap();
    if (values['user_type'].toString() != 'administrator' ||
        values['is_active'] != true)
      return null;
    return _AuthContext(values['user_id'].toString());
  }
}

/// Guarda o identificador da conta autorizada para operações administrativas.
class _AuthContext {
  /// Cria o contexto com a conta já autorizada para administrar o sistema.
  const _AuthContext(this.userId);
  final String userId;
}

/// Lê o corpo JSON da requisição ou retorna nulo quando ele for inválido.
Future<Map<String, dynamic>?> _body(Request request) async {
  try {
    final value = jsonDecode(await request.readAsString());
    return value is Map<String, dynamic> ? value : null;
  } catch (_) {
    return null;
  }
}

/// Valida e limpa um texto dentro do tamanho permitido.
String? _text(Object? value, int min, int max) {
  final text = value is String ? value.trim() : '';
  return text.length >= min && text.length <= max ? text : null;
}

/// Converte e valida um número inteiro dentro dos limites informados.
int? _int(Object? value, int min, int max) {
  final number = value is num ? value.toInt() : int.tryParse('$value');
  return number != null && number >= min && number <= max ? number : null;
}

/// Converte e valida um número decimal dentro dos limites informados.
double? _number(Object? value, double min, double max) {
  final number = value is num ? value.toDouble() : double.tryParse('$value');
  return number != null && number >= min && number <= max ? number : null;
}

/// Cria uma resposta JSON de sucesso com o código HTTP informado.
Response _ok(Object body, {int status = 200}) =>
    Response(status, body: jsonEncode(body), headers: apiHeaders);

/// Cria uma resposta JSON para dados inválidos.
Response _bad(String text) => _ok({'error': text}, status: 400);

/// Cria uma resposta JSON para conflito de dados existentes.
Response _conflict(String text) => _ok({'error': text}, status: 409);

/// Cria uma resposta JSON quando a sessão não é autorizada.
Response _unauthorized() =>
    _ok({'error': 'Acesso não autorizado.'}, status: 401);
