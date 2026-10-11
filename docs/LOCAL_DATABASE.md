# Banco PostgreSQL local

O banco local `limitbreaker` usa o PostgreSQL instalado na máquina para desenvolvimento. As migrações ficam em `database/migrations/`.

## Tabelas

- `app_profiles`: dados básicos do perfil.
- `health_assessments`: perfil de treino, nível de atividade, consentimento e indicação de treino adaptado.
- `health_disclosures`: respostas pessoais e histórico familiar, incluindo a descrição fornecida pela pessoa.
- `workout_suggestions`: sugestão gerada para o perfil, modalidade e grupo muscular escolhidos.
- `health_assessments.consent_accepted_at` (migração `202608170004`): momento do aceite; a versão fica em `consent_version`.
- `onboarding_profiles`: objetivo principal (`primary_goal`: gain_muscle, lose_fat, conditioning, sports_performance, health, maintain_fitness) e `completed_at`; uma linha por perfil.
- `sport_priorities`: três modalidades por perfil (`priority` 1–3 com `weight_percent` 75/15/10, `sport` em strength, running, cycling, swimming, football, martial_arts), únicas por perfil e prioridade. Que existam exatamente três linhas é validado pela API na mesma transação (não há constraint).
- `physical_limitations`: limitações (`region`, `limitation_type`, `intensity` 0–10, `note`) ligadas a `health_assessments`. Dado de saúde: nunca em log.
- `users` e `local_sessions`: contas com nome de usuário, hash bcrypt e vínculo opcional ao perfil físico; sessões locais mantêm apenas o hash do token.
- `workout_sessions`, `workout_exercises` e `workout_sets`: lançamentos de treino, exercícios, séries, repetições e cargas.
- `exercise_categories` e `exercises`: catálogo de categorias musculares e exercícios de academia. `exercises.exercise_category_id` referencia `exercise_categories.id`.
- `routines`, `routine_exercises` e `routine_sets` (migração `202608170005_saved_routines.sql`): rotinas salvas de treino.
  - `routines`: `id`, `profile_id` (FK `app_profiles`, cascade), `name` (2–60, sem espaços nas pontas), `category` (strength|running|cycling|swimming, padrão strength), `created_at`, `updated_at`, `deleted_at` (exclusão lógica). Índice único parcial `(profile_id, lower(name)) where deleted_at is null`: nome único por perfil, sem diferenciar maiúsculas, entre rotinas não excluídas (o nome pode ser reutilizado após excluir). Índice `(profile_id, updated_at desc) where deleted_at is null`.
  - `routine_exercises`: `id`, `routine_id` (FK, cascade), `position` (1–50, único por rotina; mantém a ordem, que `workout_exercises` não tem), `exercise_name` (2–100), `muscle_group` (2–50).
  - `routine_sets`: `id`, `routine_exercise_id` (FK, cascade), `set_number` (1–100), `repetitions` (1–1000), `load_kg` (0–2000), único por `(routine_exercise_id, set_number)`.
  - Não há constraint de quantidade de rotinas por perfil nem de séries por exercício além dos limites acima; essa regra, se existir, fica na API. A migração é idempotente (`if not exists`).
  - Limites na API (não no banco): 50 rotinas ativas por perfil e 30 séries por exercício (422 com `fields`). Exclusão (`DELETE`) e restauração (`POST /routines/<id>/restore`, janela de 60 s) só alteram `deleted_at`; `updated_at` não muda, então a rotina volta à posição original na lista (ordenada por `updated_at desc`). `PATCH /routines/<id>` renomeia e renova `updated_at`.
- `workout_exercises.position` (migração `202608170006_workout_exercise_position.sql`, idempotente): ordem do exercício na sessão (>= 1, único por `(workout_session_id, position)`). Linhas antigas foram preenchidas por `id`, ordem que não era garantida; sessões novas gravam a ordem enviada. `GET /workouts`, `GET /workouts/last` e rotinas criadas a partir de treino leem por `position` e `set_number`.
- `workout_sessions.deleted_at` e `updated_at` (migração `202608170007_workout_history_edit.sql`, idempotente): `deleted_at timestamptz` nulo = ativa (exclusão lógica); `updated_at timestamptz not null default now()` (linhas antigas recebem a data da migração; a API deve atualizá-lo ao editar). Índice parcial `workout_sessions_profile_active_idx (profile_id, performed_at desc) where deleted_at is null` para o histórico. Editar uma sessão pode substituir exercícios e séries com segurança: `workout_exercises.workout_session_id` e `workout_sets.workout_exercise_id` têm `on delete cascade`; dentro de uma transação, `delete from workout_exercises where workout_session_id = ...` remove as séries em cascata e libera `(workout_session_id, position)` para reinserção (validado em banco descartável). A migração está registrada em `_migrationFiles` do inicializador (`server/lib/database/local_database_initializer.dart`).
- `POST /workouts` aceita, por exercício, o formato antigo (`sets` inteiro + `repetitions` + `loadKg`) ou `sets:[{repetitions,loadKg}]` com carga própria por série (1–100 séries, até 50 exercícios). `GET /workouts` agora devolve `exercises` em cada item.
- Histórico de treinos (implementado em `server/lib/http/workout_routes.dart` e `server/lib/workouts/workout_store.dart`; testes em `server/test/http/workout_routes_test.dart` e `server/test/workouts/postgres_workout_store_test.dart`). Todas as rotas exigem token e só enxergam treinos do próprio perfil; treino de outro perfil, inexistente ou com id que não é UUID responde 404 `workout_not_found`. Validação mantém o contrato do `POST`: 400 `{error:'Dados do treino inválidos.', code:'validation_failed', fields}`.
  - `GET /workouts?category=&limit=&before=`: ignora excluídos; ordena por `performed_at desc` (nunca por `updated_at`); `category` em strength/running/cycling/swimming; `limit` 1–100 (padrão 50, **novo**: antes não havia teto); `before` = ISO 8601 (URL-encoded), só `performed_at` anterior. Resposta `{items, next_before}`, com `next_before` = `performed_at` do último item quando a página veio cheia, senão `null`. Empates exatos de `performed_at` na fronteira de página não são tratados.
  - `PATCH /workouts/<id>`: corpo parcial com qualquer de `category`, `performedAt`, `durationSeconds`, `distanceMeters`, `exercises`; ausentes mantêm o valor atual; o resultado final passa pelas regras do `POST` (corrida/bike/natação exigem distância; `exercises` só vale em `strength`, nas outras categorias é descartado). `exercises` enviado substitui todos os exercícios e séries na ordem do array (delete + reinsert numa transação, `updated_at = now()`). `performedAt`: ISO 8601, a partir de 2000 e até 5 min no futuro. Corpo sem nenhum desses campos = 400 com `fields.body`. Resposta 200 com o treino completo.
  - `DELETE /workouts/<id>`: exclusão lógica (`deleted_at = now()`), 204; já excluído = 404. `POST /workouts/<id>/restore`: 200 com o treino se `deleted_at` tem até 60 s; senão 404. Excluir e restaurar não tocam `performed_at` nem `updated_at`, então o treino volta à posição original. `GET /workouts/last` e `POST /routines/from-workout/<id>` ignoram treinos excluídos.

## Disponibilidade no cadastro

`GET /auth/availability?email=<valor>&username=<valor>` é público. Aceita um ou os dois parâmetros, mas exige pelo menos um. Responde 200 com apenas as chaves pedidas: `{ "email": { "available": true }, "username": { "available": false } }`. A comparação ignora maiúsculas/minúsculas e usa a mesma normalização do cadastro (espaços nas pontas removidos; e-mail com 5–320 caracteres e `@`; usuário com 3–30 caracteres). Valor inválido, parâmetro repetido ou ausência de ambos responde 422 `{ "code": "validation_failed", "fields": { "email": "..." } }`, com os campos inválidos. O limite é de 60 consultas por minuto por IP, inclusive inválidas; o excesso responde 429 `{ "code": "rate_limited" }`. O limite fica em memória e reinicia com a API. O cadastro ainda pode responder 409 se outra conta tomar o identificador após a consulta. A rota aceita chamadas do cliente web em `http://127.0.0.1:8081` pela configuração CORS atual.

## Login Google na API local

Configure no `server/.env` os IDs públicos `GOOGLE_CLIENT_ID` (cliente Web, audience principal) e `GOOGLE_ANDROID_CLIENT_ID` (cliente Android). Os valores de exemplo estão em `server/.env.example`. O app Android usa o ID Web como `serverClientId`. O fluxo recebe ID token e não usa client secret.

`POST /auth/google` é público e aceita `{"idToken":"<jwt>"}`. Com token Google válido, responde 200 com os campos do login local `{id,email,display_name,user_type,token}` mais `isNewAccount` e `onboardingComplete`. A conta é encontrada primeiro por `google_sub`, depois vinculada a um e-mail existente apenas se o token informar `email_verified=true`; se não existir, é criada sem senha, com username único e dados físicos pendentes para o onboarding. `isNewAccount` só é verdadeiro na criação; `onboardingComplete` consulta `onboarding_profiles`. O servidor cria sua própria sessão local de 30 dias. O endpoint aceita audience Web ou Android e valida `azp` quando presente.

Erros: 422 `validation_failed` para `idToken` ausente/inválido no corpo; 401 `invalid_google_token` para falha de assinatura ou claims; 403 `account_disabled`; 429 `rate_limited` após 20 tentativas por minuto por IP (memória); 503 `google_unavailable` se as chaves públicas não puderem ser obtidas. A migração `202610100007_google_login.sql` adiciona `app_profiles.google_sub` único e permite dados físicos e hash de senha nulos para a conta Google. `POST /auth/login` nunca aceita uma conta com hash nulo ou vazio.

Para conta sem senha, `DELETE /me` aceita `{"idToken":"<jwt>"}` como confirmação, exigindo o mesmo `google_sub` da conta e token emitido há no máximo dez minutos (`iat`, e `auth_time` quando presente). Conta com senha continua exigindo `{"password":"..."}`. A exclusão mantém o limite existente e a cascata de dados.

`GET /me` mantém os dados básicos do perfil e acrescenta `has_password` (booleano): `true` quando a conta tem senha local utilizável, `false` quando foi criada apenas pelo Google. O hash nunca é retornado. O cliente usa esse campo para escolher entre confirmação por senha e reautenticação Google na exclusão.

## Ranking oficial e progresso

Implementado na API Dart local em `server/lib/ranking/` e `server/lib/http/ranking_routes.dart`. Todas as rotas exigem sessão (401 `unauthorized` sem token). O servidor calcula os dados a partir de `sport_priorities`, `onboarding_profiles.performance_answers` e sessões de treino ativas; o cliente não envia pontuação.

- `GET /me/ranking` devolve `{totalScore, baseScore, achievementPoints, achievementBonus, provisional, stage:{label,metal,number}, categories:[{sport,weightPercent,activity,level,score}], calculatedAt}`. As três prioridades pesam 75/15/10; se houver menos, os pesos presentes são renormalizados. `activity` = mínimo entre 100 e sessões da modalidade nos 60 dias de calendário mais recentes, em `America/Sao_Paulo`, dividido por 24 e multiplicado por 100. Football e martial_arts não possuem sessões na API atual, portanto atividade zero. `level` = média das respostas aplicáveis do questionário esportivo multiplicada por 25; `na` não entra e ausência de respostas vale zero. Para cada modalidade, `score = 0.6*activity + 0.4*level`; `baseScore` é a soma ponderada. `achievementBonus = min(17, achievementPoints*0.1)`; `totalScore = clamp(baseScore + achievementBonus, 0, 100)` com duas casas. `provisional` é verdadeiro sem treino ativo. Os 18 estágios ocupam faixas iguais de 0 a 100: Ferro, Bronze, Prata, Ouro, Platina e Diamante, cada metal com níveis 1 a 3.
- As conquistas oficiais seguem `lib/features/achievements/domain/official_achievements.dart`: quantidade total de treinos, maior sequência histórica de dias, grupos musculares distintos, modalidades distintas e maior volume de uma sessão (repetições × carga; carga zero conta 1). Sessões excluídas logicamente ou futuras não pontuam. Dias, sequências e semanas usam `America/Sao_Paulo`.
- `GET /me/progress` e `GET /friends/<profileId>/progress` devolvem `{profileId, displayName, username, totalScore, stage:{label,metal,number}, streakDays, longestStreak, totalWorkouts, achievementsUnlocked, achievementPoints, sports:[{sport,weightPercent}], weeks:[{weekStart,workouts}]}`. `weeks` contém as últimas oito semanas, em ordem da mais antiga à atual, com `weekStart` na segunda feira (`YYYY-MM-DD`) e zeros quando não houve treino. A rota de terceiro exige amizade ativa; pessoa inexistente, ID inválido e pessoa que não é amiga recebem o mesmo 404 `friend_not_found`.
- `GET /friends` mantém `{me,items}` e os campos anteriores de cada pessoa, acrescentando `totalScore`, `stage:{label,metal,number}` e `achievementsUnlocked`. A API calcula todos os rankings da lista em lote, sem consultas por amigo.

As respostas de progresso e amigos nunca incluem cargas, volume, exercícios, e-mail, dados de saúde, respostas do questionário, peso, altura ou idade.

## Segurança

- O APK Flutter não recebe senha, string de conexão PostgreSQL, nem credenciais administrativas.
- A API local autenticada em `server/` valida a identidade e grava apenas os dados do perfil autenticado.
- `onboarding_profiles.performance_answers jsonb` (migração `202610100001_onboarding_performance.sql`, idempotente): respostas do questionário esportivo; dado de saúde, nunca em logs.
- `routines.weekdays smallint[] not null default '{}'` (migração `202610100002_routine_weekdays.sql`, idempotente): dias agendados, 1 = segunda ... 7 = domingo, sem repetidos, no máximo 7 (check `routines_weekdays_valid`, via função `routine_weekdays_valid`). API: `weekdays` opcional no `POST /routines` (padrão `[]`), devolvido em `GET /routines`, substituído por `PATCH /routines/<id>` (`name` e/ou `weekdays`); valor inválido = 422 `validation_failed`. `GET /routines/today` devolve `{weekday, items}`; `?weekday=1..7` força o dia, padrão = hoje em America/Sao_Paulo (UTC-3 fixo, calculado pela API, independente do fuso do servidor).
- `checkpoints` (migração `202610100003_checkpoints.sql`, idempotente): metas pessoais do usuário, **não alteram o ranking**. Colunas: `title` (2..80 após trim), `unit` (nulo ou até 20), `target_value numeric(12,2) > 0`, `current_value numeric(12,2) >= 0`, `completed_at` (definido pela API quando `current_value >= target_value`, nulo caso contrário), `created_at`, `updated_at`; `profile_id` com `on delete cascade`. API: `GET/POST /checkpoints`, `PATCH/DELETE /checkpoints/<id>` (exclusão física); máximo 50 por perfil (409 `checkpoint_limit_reached`); validação 422 `validation_failed`, JSON inválido 400, sem sessão 401, id de outro perfil 404.
- `app_profiles.friend_code`, `friend_requests` e `friendships` (migração `202610100004_friends.sql`, idempotente): amigos reais entre contas. `friend_code` é `LB-` + 8 caracteres de `A-Z2-9` sem 0/O/1/I/L, único, `not null`; a API gera com `Random.secure` no cadastro e o banco preenche perfis existentes (backfill) e inserções diretas via `default new_friend_code()` (gen_random_uuid). `friend_requests` (`pending`/`accepted`/`declined`) tem `check (from <> to)` e índice único parcial que impede dois pendentes no mesmo par em qualquer direção. `friendships` guarda o par ordenado (`profile_a < profile_b`, chave primária). API: `GET /me/friend-code`; `POST /friends/requests {code}`; `GET /friends/requests` (só pendentes); `POST /friends/requests/<id>/accept|decline` (só o destinatário; aceitar cria a amizade na mesma transação); `GET /friends` (`{me, items}` com `workoutsLast30Days`, `streakDays` e `lastWorkoutAt` calculados por SQL sobre sessões não excluídas, dias em America/Sao_Paulo); `DELETE /friends/<profileId>`. Limites: 200 amigos, 50 convites pendentes (409 `friend_limit_reached`), 20 convites por hora por perfil (429 `rate_limited`, em memória: reiniciar o servidor zera).
- Chat entre amigos (migração `202610100005_chat.sql`, idempotente; sem websocket, o cliente faz polling). Tabelas `conversations` (`kind` direct/group; grupo exige `title` 2..60; direta tem `direct_key` única = ids ordenados, garantindo uma por par), `conversation_members` (`role` member/admin, `last_read_at`, único por conversa+perfil) e `messages` (`body` 1..2000 após trim, `deleted_at` para exclusão lógica, índice `(conversation_id, created_at desc)`). **Contrato final** (todas exigem sessão, senão 401; conversa inexistente ou da qual não é membro = 404 `conversation_not_found`, idêntico):
  - `GET /conversations` → `{items:[{id, kind, title, members:[{profileId, displayName}], lastMessage:{body, senderProfileId, createdAt}|null, unreadCount, lastMessageAt}]}` por `lastMessageAt` desc; em conversa direta `title` = nome do outro; `unreadCount` = mensagens de outros após `last_read_at`.
  - `POST /conversations` `{kind:'direct', friendProfileId}` → 201 (nova) ou 200 (já existia), mesmo formato do item; `{kind:'group', title, memberProfileIds:[1..19]}` → 201 (criador vira admin; máx. 20 membros incluindo ele). Alvo que não é amigo (ou não existe) = 409 `not_friends`; campos inválidos = 422 `validation_failed`; JSON inválido = 400.
  - `GET /conversations/<id>/messages?limit=1..100 (padrão 50)&before=<ISO>` → `{items:[{id, senderProfileId, senderName, body, createdAt}], next_before}` mais recentes primeiro; `next_before` (ISO ou null) é o `createdAt` do último item quando há mais; marca a conversa como lida.
  - `POST /conversations/<id>/messages` `{body}` → 201 com a mensagem; 422 (vazio/>2000); 429 `rate_limited` (30 por minuto por perfil, em memória); 409 `not_friends` em conversa direta cuja amizade acabou (continua legível).
  - `POST /conversations/<id>/members` `{profileIds:[...]}` (admin de grupo; só amigos do admin; já membros são ignorados) → 200 com a conversa; 403 `forbidden` (não admin), 409 `not_friends`, 409 `member_limit_reached`, 409 `direct_conversation`.
  - `DELETE /conversations/<id>/members/<profileId>` → 204; admin remove outro membro (não admin = 403) e qualquer membro pode sair (o próprio id). Se o último admin sai, o membro mais antigo vira admin; sem membros a conversa é apagada. Membro inexistente = 404; conversa direta = 409 `direct_conversation`.
  - `DELETE /messages/<id>` → 204 (só o autor, ainda membro; exclusão lógica); senão 404 `message_not_found`.
- A migração local é separada da migração Supabase em `supabase/migrations/`, pois a segunda depende de `auth.users` e RLS do Supabase.
- Não registre respostas de saúde em logs, analytics ou mensagens de erro.

## Criar o banco e aplicar migrações

O arquivo `server/bin/initialize_database.dart` é o ponto único de criação.
Ele cria o banco indicado em `DATABASE_URL` quando ele não existe e registra as
migrações já aplicadas na tabela `schema_migrations`. Pode ser executado mais de
uma vez sem apagar dados. Na primeira execução, o usuário PostgreSQL precisa da
permissão `CREATEDB`.

```powershell
Set-Location server
dart pub get
$env:DATABASE_URL='postgresql://USUARIO:SENHA@127.0.0.1:5432/limitbreaker'
dart run bin/initialize_database.dart
```

Não inclua a senha no comando, em arquivos versionados ou no aplicativo.

O servidor (`start_local_api.ps1`) e o `initialize_database.dart` aplicam
automaticamente todo `database/migrations/*.sql` ainda não registrado, em ordem
de nome; **não há mais lista a manter**. Basta criar o arquivo novo.

### Controle de migrações (`schema_migrations`)

`schema_migrations(version text primary key, checksum text, applied_at timestamptz)`
guarda, para cada migração aplicada, a versão (nome do arquivo sem `.sql`) e o
SHA-256 do conteúdo (CRLF normalizado para LF). Bancos criados com o formato
antigo (`filename`) são convertidos no primeiro uso, sem reaplicar nada, e os
checksums que faltam são preenchidos com o arquivo atual (backfill).

```powershell
Set-Location server
dart run bin/migrate.dart status   # aplicada / pendente / ALTERADA / SEM ARQUIVO
dart run bin/migrate.dart up       # cria o banco se faltar e aplica as pendentes
dart run bin/migrate.dart verify   # exit 1 se arquivo aplicado mudou, sumiu ou há lacuna
```

A conexão vem de `DATABASE_URL` (variável de ambiente ou `server/.env`); a URL
nunca é impressa. Cada migração roda em uma transação própria com lock
consultivo (`pg_advisory_xact_lock`), então duas execuções simultâneas não se
atropelam. `up` recusa continuar se `verify` achar problema. **Nunca edite uma
migração já aplicada**: crie uma nova. `verify` serve como porta de CI.

### Aplicar em outro ambiente (staging, produção, máquina nova)

1. Faça backup do banco de destino (`pg_dump -Fc`).
2. Aponte `DATABASE_URL` para o destino (usuário com `CREATEDB` apenas se o
   banco ainda não existir; `pgcrypto` precisa estar disponível).
3. `dart run bin/migrate.dart status` e confira o que está pendente.
4. `dart run bin/migrate.dart up` (aplica na ordem dos nomes, uma transação por arquivo).
5. `dart run bin/migrate.dart verify` deve imprimir `OK`.
6. Suba a API apenas depois, para o `initialize` não competir com o passo 4.

**Rollback manual** (não existe `down`): a falha de uma migração desfaz só ela
(transação), as anteriores permanecem. Para desfazer uma já aplicada, restaure o
backup do passo 1 ou escreva uma migração nova que reverta o efeito; só em
último caso apague a linha em `schema_migrations` depois de reverter o SQL à mão.

### Migrações 202610100001..6

| Versão | Conteúdo |
|---|---|
| `202610100001_onboarding_performance` | respostas de desempenho (`performance_answers jsonb`) |
| `202610100002_routine_weekdays` | dias da semana das rotinas |
| `202610100003_checkpoints` | metas/checkpoints por perfil |
| `202610100004_friends` | `friend_code`, `friend_requests`, `friendships` |
| `202610100005_chat` | `conversations`, `conversation_members`, `messages` |
| `202610100006_account_deletion` | `account_deletions` (só motivo e data); `users.profile_id` e `app_events.created_by` com FK ajustada |

### Exclusão de conta (LGPD, implementado)

`DELETE /me` (corpo `{password}`) e `DELETE /admin/users/<id>` apagam a conta e
**todos** os dados do perfil em uma transação (`server/lib/accounts/account_store.dart`).
Cascata por FK: sessões, treinos/séries, rotinas, checkpoints, onboarding, saúde,
limitações, prioridades, sugestões, convites, amizades, participações e
mensagens do usuário. Explícito no código: conversas diretas do usuário são
apagadas inteiras; em grupos o membro sai, o membro mais antigo é promovido se
não restar administrador, e o grupo vazio é apagado. Eventos criados por um
administrador excluído permanecem (`created_by` nulo). `account_deletions`
registra apenas `deleted_at` e `reason` (`self`/`admin`).

| Situação | Resposta |
|---|---|
| sucesso | 204 |
| sem sessão | 401 |
| senha errada | 403 `invalid_password` |
| corpo inválido | 422 `validation_failed` |
| 6ª tentativa na hora (por conta) | 429 `rate_limited` |
| último administrador ativo se excluindo | 409 `last_admin` |
| admin: chamador não é administrador | 403 `forbidden` |
| admin: alvo é administrador | 409 `cannot_delete_admin` |
| admin: alvo é ele mesmo | 409 `use_self_delete` |
| admin: alvo inexistente | 404 |

Limite de tentativas é em memória (reiniciar a API zera). Testes:
`server/test/accounts/account_deletion_test.dart` (banco PostgreSQL descartável).

## API local de desenvolvimento

A ponte fica em `server/` e é o único componente que pode receber `DATABASE_URL`. O Flutter não recebe essa variável.

No Windows, o comando `flutter run -d chrome` executado na raiz do projeto
inicia essa API automaticamente quando ela ainda não estiver saudável. O
arquivo versionado `flutter.bat` encontra o Flutter instalado no `PATH` (ou em
`FLUTTER_ROOT`), chama `server/start_local_api.ps1` e só então repassa o comando
original ao Flutter. O script lê somente o arquivo local e ignorado
`server/.env`; assim, o navegador continua recebendo apenas a URL da API local,
nunca a senha do PostgreSQL.

Antes do primeiro uso, crie `server/.env` a partir de `server/.env.example` e
preencha `DATABASE_URL`. Depois disso, basta iniciar o Flutter pela raiz do
projeto. O script restaura as dependências do servidor, prepara o banco e
aguarda o endpoint de saúde antes de iniciar o Flutter. Para investigar a API
separadamente, ainda é possível executá-la manualmente:

```powershell
Set-Location server
dart pub get
$env:DATABASE_URL='postgresql://USUARIO:SENHA@127.0.0.1:5432/limitbreaker'
dart run bin/server.dart
```

Ao iniciar, a API executa a mesma preparação automaticamente. O comando de
inicialização é útil para validar o banco antes de subir a API.

## Administrador local inicial

`ADMIN_USERNAME` é opcional. Quando ele aponta para uma conta já existente, o
seed a ativa e a promove para `administrator`, sem mudar a senha. Para criar a
conta em uma base vazia, preencha também `ADMIN_DISPLAY_NAME`, `ADMIN_EMAIL`,
`ADMIN_PASSWORD`, `ADMIN_AGE`, `ADMIN_HEIGHT_CM` e `ADMIN_WEIGHT_KG` no
`server/.env` local.

O seed pode ser executado várias vezes sem duplicar a conta. A senha só é
substituída quando `ADMIN_RESET_PASSWORD=true` estiver definido explicitamente.
Não versione `server/.env` nem compartilhe suas credenciais.

Use `http://127.0.0.1:8080/health` para verificar a integração PostgreSQL. A API local expõe cadastro, login, perfil autenticado e criação/listagem de treinos. Os endpoints de treino exigem `Authorization: Bearer <token>` e gravam somente no perfil da sessão autenticada.

## Endpoints de onboarding (implementado, `server/lib/http/onboarding_routes.dart`)

Todos exigem `Authorization: Bearer <token>`; o perfil vem sempre da sessão, e `profileId`/`userId` no corpo são ignorados. Sem token válido: `401`. Erros seguem `{error, code, fields?}`; `fields` traz só mensagens fixas, nunca o valor enviado.

- `GET /me/onboarding`: `200` com objetivo, perfil físico, modalidades (prioridade e peso 75/15/10), saúde e consentimento; `404 onboarding_not_found` se ainda não concluído.
- `PUT /me/onboarding`: substitui tudo de forma atômica e atualiza idade/altura/peso em `app_profiles`. Corpo: `goal`, `profile{age,heightCm,weightKg}`, `sports[3]` (distintas, primária primeiro), `health{activityBaseline,requiresGentleTraining,trainingProfile 1-4 (4 só com treino adaptado),personal[],family[],limitations[]?}` (cada declaração: `questionId`, `status` no_problem|reported, `description` 3-1000 apenas se reported) e `consent{accepted:true,version}`; o horário do aceite é do servidor. `422 validation_failed`, `400 invalid_json`, `413` acima de 64 KB.
- `GET /me/workout-suggestions`: rotinas fixas (sem IA) por modalidade principal; o perfil de treino define intensidade e duração. `404` sem onboarding.
- CORS libera `PUT`. Erros internos retornam `500 internal_error` genérico.
- Pendente: os testes em `server/test/http/onboarding_routes_test.dart` usam repositório em memória; o SQL de `PostgresOnboardingStore` não foi exercitado contra um PostgreSQL real.

Para rodar no Windows ou navegador, o Flutter usa `http://127.0.0.1:8080` por padrão. Em emulador Android, use:

```powershell
flutter run --dart-define=LOCAL_API_BASE_URL=http://10.0.2.2:8080
```
