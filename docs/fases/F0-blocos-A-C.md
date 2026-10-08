# F0 — Blocos A–C

## Resumo do protótipo Android

**Estado:** implementado nos commits `43e9ca0` a `57590bf` (2026-10-07). A aplicação Flutter conversa com uma API local autenticada, que persiste no PostgreSQL local.

### Bloco A — Onboarding

Os endpoints autenticados persistem e recuperam o onboarding; o Flutter submete os dados e carrega sugestões pré-definidas fornecidas pela API local. Erros visíveis usam mensagem segura, sem expor texto cru da API. A existência desses fluxos é confirmada em `server/lib/http/onboarding_routes.dart`, `server/lib/onboarding/` e `lib/features/onboarding/application/`.

### Bloco B — Rotinas

A pessoa pode salvar e renomear rotinas, repetir o último treino e manter exercícios/séries em ordem. Exclusões são lógicas e restauráveis por 60 segundos. Implementação em `server/lib/routines/`, `server/lib/http/routine_routes.dart` e `lib/features/workouts/`.

### Bloco C — Histórico

Histórico de treinos oferece filtro, paginação, edição e exclusão lógica com restauração em até 60 segundos. A edição usa PATCH parcial: campos omitidos permanecem; `exercises`, quando enviado, substitui a lista. Restaurar não altera a data original do treino nem sua posição cronológica. Implementação em `server/lib/http/workout_routes.dart`, `server/lib/workouts/workout_store.dart` e `lib/features/workouts/`.

## Limites e estado seguinte

O backend do protótipo é a API/PostgreSQL local. Não há operação offline; Drift está adiado por decisão do usuário (ADR-012). Supabase/OAuth e sincronização remota estão adiados (ADR-013). Ranking global, social completo e conquistas permanecem demonstrativos ou incompletos. O build Android deve ser revalidado no toolchain atual. Consulte `docs/BACKLOG.md` para pendências e `docs/DEVELOPMENT_LOG.md` para commits.
