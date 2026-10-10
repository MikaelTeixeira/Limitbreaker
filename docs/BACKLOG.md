# Backlog

## Estado consolidado

- **Implementado — Fase 1:** fundação Flutter, navegação, onboarding, telas demonstrativas e ranking provisório.
- **Implementado — Fase 2:** registro e histórico de treinos; o fluxo hoje persiste na API PostgreSQL local.
- **Implementado — Fase 4A / blocos A–C:** onboarding via API, sugestões locais do servidor, rotinas salvas/repetição do último treino e histórico filtrável/paginado com edição e exclusão recuperável. Ver `docs/fases/F0-blocos-A-C.md`.
- **Implementado — blocos D–E (2026-10-10):** Perfil real e questionários → nível (ver abaixo).
- **Pendente:** fechamento e revalidação do build Android no ambiente atual; revisar backlog social e de produto abaixo.
- **Adiado por decisão:** modo offline com Drift e integração Supabase (ADRs 012–013).

## Implementado — blocos A–C

- A: persistência autenticada do onboarding na API local e carregamento de sugestões servidas localmente; interface não exibe mensagem crua da API.
- B: CRUD de rotinas, repetição do último treino e séries/exercícios em ordem; exclusão recuperável por 60 s.
- C: histórico com filtro e paginação, edição por PATCH parcial, exclusão lógica e restauração por 60 s sem renovar a posição original; falha de restauração permanece recuperável na interface.

## Implementado — blocos D–E

- D (`3d5f81c`): Perfil com sequência, total de treinos e gráficos poligonais calculados dos treinos reais (`profile_stats.dart`).
- E (`5178913`): questionário de saúde PAR-Q adaptado (8) e esportivo (5); respostas em `onboarding_profiles.performance_answers`; nível inicial (Ferro 1 a Diamante 3, 18 estágios) no Perfil; pesos do Ranking renormalizados com menos de 3 modalidades (ADR-017). Textos ainda **propostos**.

## Implementado — bloco H

- H (`ce7089d`): Histórico de evolução (`/evolution`, 8 semanas, treinos e volume) e agenda editável (`/schedule`) com `weekdays` nas rotinas (migration `202610100002`, `GET /routines/today`, `PATCH` de `weekdays`, erros 422).

## Implementado — bloco G

- G (`4471cbe`): conquistas oficiais derivadas dos treinos (catálogo de 10 itens com pontos; tela com pontos reais e progresso) e checkpoints pessoais (migration `202610100003`, `GET/POST/PATCH/DELETE /checkpoints`, limite 50, erros 422/409/404/401).

## Implementado — bloco F1

- F1 (`79782fd`): código de amigo real (`LB-XXXXXXXX`), convites entre contas, amizade, ranking de amigos **provisório** por treinos nos últimos 30 dias (não é o Ranking oficial), QR gerado no app, sino com selo por polling; limites de 200 amigos e 50 convites, rate limit de 20/h (migration `202610100004`). Ver `docs/SECURITY.md`.

## Pendente

- Revalidar `flutter build apk --debug` com toolchain Android funcional.
- Chat individual e grupos (bloco F2 em andamento; não implementado) e notificações além do selo de convites.
- Leitura do QR pela câmera (hoje o QR só é gerado) e ranking **oficial** entre amigos.
- **Pontos das conquistas oficiais ainda não alimentam o cálculo do Ranking** (decisão de produto pendente).
- Lacuna do cliente: `LocalApi.updateCheckpoint` não consegue limpar a unidade (`lib/shared/data/local_api.dart:237`).
- Definir normalização oficial do Ranking por modalidade (o tratamento de menos de três categorias foi decidido: renormalizar, ADR-017).
- **Validação clínica** dos textos dos questionários de saúde e esportivo (hoje propostos) e revisão jurídica dos termos.
- **Aplicar as migrations** `202610100001_onboarding_performance.sql`, `202610100002_routine_weekdays.sql` e `202610100003_checkpoints.sql` e `202610100004_friends.sql` em outros ambientes.
- Produzir imagens reais de execução e completar edição de perfil/atividades conforme necessidade do produto.
- **Google OAuth: deve entrar no escopo futuro** (decisão do usuário em 2026-10-10; fora do escopo atual). Requer configurar credenciais, callbacks/deep links e atualizar os Termos (cláusula 13.4).
- Conformidade com o PDF de telas: ver `docs/qa/auditoria-pdf-telas.md` (F1 implementado; F2 chat/grupos em andamento; D, E, G e H implementados).
- Revisão jurídica dos Termos 0.2 (`docs/legal/TERMOS_DE_USO.md`) e preenchimento de controlador, DPO, foro e retenção.

## Proposto ou adiado

- Supabase, autenticação OAuth e sincronização remota: adiados (ADR-013); não declarar integração implementada.
- Offline-first com Drift: adiado por decisão do usuário (ADR-012); o protótipo depende da API local.
- IA para sugestões: proposta futura, condicionada a backend e chave segura; atualmente as sugestões são pré-definidas.

## Fora do MVP

Pagamentos, anúncios, diagnóstico, integrações com relógios/Google Fit/Apple Health, painel web e algoritmo fisiológico definitivo.
