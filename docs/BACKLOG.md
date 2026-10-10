# Backlog

## Estado consolidado

- **Implementado — Fase 1:** fundação Flutter, navegação, onboarding, telas demonstrativas e ranking provisório.
- **Implementado — Fase 2:** registro e histórico de treinos; o fluxo hoje persiste na API PostgreSQL local.
- **Implementado — Fase 4A / blocos A–C:** onboarding via API, sugestões locais do servidor, rotinas salvas/repetição do último treino e histórico filtrável/paginado com edição e exclusão recuperável. Ver `docs/fases/F0-blocos-A-C.md`.
- **Pendente:** fechamento e revalidação do build Android no ambiente atual; revisar backlog social e de produto abaixo.
- **Adiado por decisão:** modo offline com Drift e integração Supabase (ADRs 012–013).

## Implementado — blocos A–C

- A: persistência autenticada do onboarding na API local e carregamento de sugestões servidas localmente; interface não exibe mensagem crua da API.
- B: CRUD de rotinas, repetição do último treino e séries/exercícios em ordem; exclusão recuperável por 60 s.
- C: histórico com filtro e paginação, edição por PATCH parcial, exclusão lógica e restauração por 60 s sem renovar a posição original; falha de restauração permanece recuperável na interface.

## Pendente

- Revalidar `flutter build apk --debug` com toolchain Android funcional.
- Completar convites, QR real, chat, grupos, conquistas e notificações.
- Definir normalização oficial do Ranking por modalidade e tratamento oficial para menos de três categorias.
- Definir conteúdo final de questionários, termos, níveis e nomes do Ranking.
- Produzir imagens reais de execução e completar edição de perfil/atividades conforme necessidade do produto.
- **Google OAuth: deve entrar no escopo futuro** (decisão do usuário em 2026-10-10; fora do escopo atual). Requer configurar credenciais, callbacks/deep links e atualizar os Termos (cláusula 13.4).
- Conformidade com o PDF de telas: ver `docs/qa/auditoria-pdf-telas.md` (blocos D–H propostos).
- Revisão jurídica dos Termos 0.2 (`docs/legal/TERMOS_DE_USO.md`) e preenchimento de controlador, DPO, foro e retenção.

## Proposto ou adiado

- Supabase, autenticação OAuth e sincronização remota: adiados (ADR-013); não declarar integração implementada.
- Offline-first com Drift: adiado por decisão do usuário (ADR-012); o protótipo depende da API local.
- IA para sugestões: proposta futura, condicionada a backend e chave segura; atualmente as sugestões são pré-definidas.

## Fora do MVP

Pagamentos, anúncios, diagnóstico, integrações com relógios/Google Fit/Apple Health, painel web e algoritmo fisiológico definitivo.
