# Segurança — auditoria do protótipo (Bloco D)

**Escopo:** API local Dart + PostgreSQL e app Flutter, commits `43e9ca0`..`57590bf`. **Auditor:** Doppo (somente leitura). **Veredito:** sem achados críticos; adequado para protótipo local, **não** para produção.

## Verificações positivas

- Rotas de onboarding, treinos e rotinas exigem token e usam o perfil da sessão; `/workouts/<id>` e `/routines/<id>` filtram por ID **e** `profile_id` (item alheio devolve 404) — `server/lib/http/workout_routes.dart:99`, `server/lib/workouts/workout_store.dart:76`, `server/lib/routines/routine_store.dart:290`.
- SQL com parâmetros nomeados; senhas com BCrypt; token aleatório de 32 bytes guardado como SHA-256, expira em 30 dias (`server/bin/server.dart:358`).
- Nenhum log explícito de resposta de saúde; `logRequests()` não registra corpo. API escuta em loopback IPv4. `.env` ignorado pelo Git. Token do app em `FlutterSecureStorage`.
- Exceções públicas intencionais: login, cadastro e `/health`.

## Achados

| Sev. | Local | Problema | Correção sugerida | Aceitável no protótipo? |
|---|---|---|---|---|
| Alto | `lib/shared/data/local_api.dart:16` | HTTP expõe credenciais, token e dados de saúde na rede | HTTPS e política Android de rede segura | Não (em produção) |
| Médio | `server/bin/server.dart:159` | Login sem limite de tentativas | Rate limit e atraso/bloqueio | Não (em produção) |
| Médio | `server/bin/server.dart:102` | Senha com mínimo de 8 caracteres | Política mais forte e bloqueio de senhas comuns | Sim |
| Médio | `server/lib/http/cors.dart:6` | CORS aceita qualquer origem (`*`) | Restringir às origens autorizadas | Sim |
| Médio | `android/app/src/main/AndroidManifest.xml:2` | `allowBackup` não definido | Definir política e excluir dados sensíveis | Sim |
| Baixo | `android/app/src/main/AndroidManifest.xml:2` | `usesCleartextTraffic` não definido | Desativar cleartext em builds reais | Não (em produção) |
| Baixo | `server/bin/server.dart:364` | Sessão de 30 dias sem revogação automática | Reduzir duração, revogar/rotacionar | Sim |

IDOR em `/workouts/<id>` e `/routines/<id>`: **não encontrado** (itens alheios filtrados).

## Antes de qualquer versão real

HTTPS, rate limit de login, política de senha, CORS restrito, `allowBackup`/cleartext definidos e revisão jurídica dos textos de saúde e LGPD (plano, seção 13). Textos finais exigem profissional habilitado.

## Código de amigo (Bloco F1)

Cada perfil tem um `friend_code` (`LB-` + 8 caracteres sem ambíguos, ~39 bits, gerado com `Random.secure`) que serve só para receber convites de amizade; não dá acesso a dados. Para dificultar enumeração, `POST /friends/requests` limita 20 tentativas por hora por perfil (inclui as que falham; limite em memória, zera ao reiniciar), devolve a mesma resposta 404 para qualquer código inexistente e não aceita busca por e-mail ou usuário. Amigos veem apenas nome, usuário e contagens de treino; nunca e-mail, saúde ou perfil físico. O código não é segredo forte: quem o conhece pode enviar convite, mas só o destinatário aceita. Limites de capacidade: 200 amigos e 50 convites pendentes por perfil. Em produção, o limite deve passar para armazenamento compartilhado e o código poder ser regenerado.

## Chat entre amigos (Bloco F2)

Conversas diretas só existem entre amigos e grupos só reúnem amigos do criador (ou do admin que adiciona). Toda rota de chat filtra pelo perfil da sessão e pelo pertencimento à conversa: conversa inexistente e conversa alheia respondem o mesmo 404, e ids de perfil vindos do cliente só valem após checar amizade (inexistente e não amigo respondem o mesmo 409 `not_friends`). Mensagens são texto puro (1..2000 caracteres), o corpo da requisição tem limite de tamanho, há limite de 30 mensagens por minuto por perfil (em memória) e a exclusão é lógica e restrita ao autor. Fim da amizade bloqueia novas mensagens em conversa direta, que continua legível. As respostas expõem apenas nome de exibição, nunca e-mail ou dados de saúde. Pendente (não implementado): notificação push, websocket, anexos/imagens e moderação/denúncia. Pendente para produção: mensagens em texto claro no banco (sem criptografia em repouso), sem moderação/denúncia/bloqueio e rate limit compartilhado entre instâncias.

## Exclusão de conta (LGPD)

Implementada em `DELETE /me` e `DELETE /admin/users/<id>` (contrato em `docs/LOCAL_DATABASE.md`). `DELETE /me` exige a senha (BCrypt), limita a 5 tentativas por hora por conta e nunca apaga o último administrador ativo; a rota administrativa só alcança contas standard. A exclusão roda em uma transação e remove dados de saúde, treinos, social e credenciais; a auditoria `account_deletions` guarda só data e motivo, sem identificador de conta. Backups e logs do PostgreSQL fora do banco ativo não são tratados aqui (pendente para produção). O limite de tentativas é em memória, o que não vale para várias instâncias.

## Disponibilidade de cadastro

Trade-off aceito: `GET /auth/availability` permite consultar em tempo real se um e-mail ou usuário existe. A resposta revela somente `available`, sem dados de conta. A rota limita a 60 consultas por minuto por IP, conta também entradas inválidas e não registra a URL da consulta no log da API, para evitar guardar e-mails ali. O limite em memória zera ao reiniciar e não coordena várias instâncias; em produção, requer armazenamento compartilhado e revisão do risco de enumeração. A consulta não reserva o identificador: o cadastro final mantém o 409 em caso de corrida.

## Login Google — decisão técnica e ameaças

Decisão de dependência: `server/` usa `dart_jsonwebtoken` para verificar RS256 localmente com o JWKS público de `https://www.googleapis.com/oauth2/v3/certs`. O cache respeita `Cache-Control: max-age` e um `kid` desconhecido força atualização. Falha ao obter chaves responde 503; não há fallback para `tokeninfo` nem dependência de rede em cada login. O servidor valida assinatura, emissor, audience/`azp`, expiração (60 s de tolerância), `email_verified` e `sub`. A decisão atual inclui OAuth Google na API local; o adiamento de Supabase da ADR-013 permanece.

Um ID token interceptado pode ser reutilizado até expirar; a API não registra tokens e só emite sua própria sessão após validação. Para excluir conta sem senha, exige token recente (até dez minutos) do mesmo `google_sub`, reduzindo replay de token antigo. Audience Web e Android são permitidos explicitamente para evitar confusão entre clientes; outros IDs são rejeitados. Vincular por e-mail verificado simplifica a migração de conta local, mas transfere acesso à conta para quem controla esse e-mail no Google; um perfil já vinculado a outro `google_sub` não é substituído. IDs de cliente são públicos. O fluxo ID token não precisa do client secret Web, que não é pedido nem armazenado. O rate limit por IP é em memória e precisa ser compartilhado entre instâncias antes de produção.
