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
