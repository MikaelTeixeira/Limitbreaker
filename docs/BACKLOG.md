# Backlog

## Estado consolidado

- **Implementado — Fase 1:** fundação Flutter, navegação, onboarding, telas demonstrativas e ranking provisório.
- **Implementado — Fase 2:** registro e histórico de treinos; o fluxo hoje persiste na API PostgreSQL local.
- **Implementado — Fase 4A / blocos A–C:** onboarding via API, sugestões locais do servidor, rotinas salvas/repetição do último treino e histórico filtrável/paginado com edição e exclusão recuperável. Ver `docs/fases/F0-blocos-A-C.md`.
- **Implementado — blocos D–H (2026-10-10):** Perfil real e questionários → nível (D–E); conquistas oficiais e checkpoints (G); histórico de evolução e agenda editável (H); social real — amigos, convites, ranking provisório de amigos e chat individual/em grupo (F1–F2). Ver seções abaixo e `docs/qa/auditoria-pdf-telas.md`.
- **Implementado — exclusão de contas e migrations (`2bddcfa`):** exclusão da própria conta com senha e de conta padrão pelo administrador, telas no Perfil e painel admin, auditoria sem dados pessoais e controle de migrations com checksum e comandos `status/up/verify`. No banco local, a limpeza de sete contas de teste foi informada separadamente do commit.
- **Google login — servidor implementado, cliente em andamento (2026-10-10):** a API valida o ID token do Google e emite sessão local; o fluxo Flutter aguarda conclusão e teste.
- **Implementado em código — correções de UX/design (2026-10-10):** Dashboard com estatísticas derivadas dos treinos e saudação por horário; tema com pares de contraste calculados, controles de 48–54 dp, `StateCard`; splash com ação semântica e retomada de sessão; nomenclatura das telas, login com Enter/erro persistente, fontes locais ampliadas e ícones no lugar de “IMAGEM PENDENTE”. Detalhes e limites em `docs/qa/avaliacao-2a-avaliacao.md` (reavaliação do time).
- **Pendente:** teste no Chrome real; revisão de segurança e privacidade; push/websocket/anexos/moderação no chat; leitura de QR; ranking oficial (global e entre amigos) e integração dos pontos de conquistas; validação clínica e jurídica; migrations `202610100001`–`06` em outros ambientes (detalhes em "Pendente").
- **Adiado por decisão:** modo offline com Drift e integração Supabase (ADRs 012–013).

## Implementado — blocos A–C

- A: persistência autenticada do onboarding na API local e carregamento de sugestões servidas localmente; interface não exibe mensagem crua da API.
- B: CRUD de rotinas, repetição do último treino e séries/exercícios em ordem; exclusão recuperável por 60 s.
- C: histórico com filtro e paginação, edição por PATCH parcial, exclusão lógica e restauração por 60 s sem renovar a posição original; falha de restauração permanece recuperável na interface.

## Implementado — blocos D–E

- D (`3d5f81c`): Perfil com sequência, total de treinos e gráficos poligonais calculados dos treinos reais (`profile_stats.dart`).
- E (`5178913`): questionário de saúde PAR-Q adaptado (8) e esportivo (5); respostas em `onboarding_profiles.performance_answers`; nível inicial (Ferro 1 a Diamante 3, 18 estágios) no Perfil; pesos do Ranking renormalizados com menos de 3 modalidades (ADR-017). Textos **aprovados pelo usuário** em 2026-10-10 (sem validação clínica).

## Implementado — bloco H

- H (`ce7089d`): Histórico de evolução (`/evolution`, 8 semanas, treinos e volume) e agenda editável (`/schedule`) com `weekdays` nas rotinas (migration `202610100002`, `GET /routines/today`, `PATCH` de `weekdays`, erros 422).

## Implementado — bloco G

- G (`4471cbe`): conquistas oficiais derivadas dos treinos (catálogo de 10 itens com pontos; tela com pontos reais e progresso) e checkpoints pessoais (migration `202610100003`, `GET/POST/PATCH/DELETE /checkpoints`, limite 50, erros 422/409/404/401).

## Implementado — bloco F1

- F1 (`79782fd`): código de amigo real (`LB-XXXXXXXX`), convites entre contas, amizade, ranking de amigos **provisório** por treinos nos últimos 30 dias (não é o Ranking oficial), QR gerado no app, sino com selo por polling; limites de 200 amigos e 50 convites, rate limit de 20/h (migration `202610100004`). Ver `docs/SECURITY.md`.

## Implementado — bloco F2

- F2 (`6a77a86`): chat individual e em grupo entre amigos (migration `202610100005`; `direct`/`group`, até 20 membros, admin, mensagens 1..2000, não lidas, polling de 5 s sem websocket, rate limit 30/min em memória, 404 idêntico, conversa direta legível após fim da amizade). Ver `docs/SECURITY.md` e `docs/LOCAL_DATABASE.md`.

## Implementado — exclusão de contas e controle de migrations

- `2bddcfa`: `DELETE /me` exige senha; `DELETE /admin/users/<id>` exige administrador e exclui contas padrão. Exclusão transacional em `server/lib/accounts/account_store.dart`, rotas em `server/lib/http/account_routes.dart`, UI em `lib/features/profile/presentation/` e `lib/features/admin/presentation/admin_screen.dart`.
- Migration `database/migrations/202610100006_account_deletion.sql`: `account_deletions` registra somente data e motivo (`self`/`admin`), sem identificador ou outros dados pessoais. `schema_migrations` registra versão e checksum; `server/bin/migrate.dart` fornece `status`, `up` e `verify` (`server/lib/database/migration_runner.dart`).
- Limpeza operacional informada para o banco local: sete contas de teste anteriores (`teste_a_`, `teste_b_` e `teste_c_` com sufixos `1791658667060` e `1791658678202`, mais `teste_android_659577`). Essa limpeza não é alteração versionada no commit; o estado do banco não foi reconsultado nesta atualização documental.

## Login com Google — servidor implementado; cliente em andamento

- O servidor implementa `POST /auth/google` com validação do ID token por chaves públicas do Google, vínculo ou criação da conta e emissão de sessão local (`server/lib/http/google_auth_routes.dart`, `server/lib/auth/google_token_verifier.dart`, `server/lib/auth/google_account_store.dart`). Não usa segredo de cliente. A migration `202610100007_google_login.sql` prepara o vínculo da identidade Google; sua aplicação em outros ambientes ainda precisa ser verificada.
- A interface e a integração Flutter estão em andamento com Baki. Marcar o cliente como implementado somente após sua conclusão e verificação.

## Correções de UX/design — implementado no código, QA complementar pendente

- Dashboard (`dashboard_screen.dart`): sequência e total vêm de `profileStatsProvider`, evolução semanal de `weeklyEvolutionProvider` e saudação de `DateTime.now()`; o estado de primeiro treino depende do histórico. `profileStatsProvider` ainda retorna estatísticas vazias quando a API falha, portanto erro de carregamento pode aparecer como zero.
- Tema e componentes (`app_theme.dart`, `state_card.dart`, `docs/design/design-system.md`): pares documentados de contorno/indicador superam 3:1 e texto sobre dourado supera 4,5:1 no cálculo de contraste; controles temáticos têm mínimo de 48 × 48 ou 54 dp, acima da meta de 44 px lógicos. `StateCard` com anúncio semântico e retry é usado em Dashboard, Ranking e Treinos. Verificação de todos os estados e alvos renderizados permanece com QA.
- Fluxos e linguagem: splash com `Semantics`/`InkWell` resolve destino pela sessão; login com `onSubmitted`, autofill e erro persistente; rótulos **MEU RANKING**, **PERFIL E ATRIBUTOS**, **EVOLUÇÃO DOS TREINOS**, **ATIVIDADES LOCAIS** e **INICIAR TREINO LIVRE**; fontes locais pequenas ampliadas e “IMAGEM PENDENTE” substituído por ícones com descrição semântica (`entry_screens.dart`, `access_screens.dart`, `ranking_screen.dart`, `dashboard_screen.dart`, `radar_chart.dart`, `exercises_screen.dart`, `workout_registration_screen.dart`).

## Pendente

- Teste manual no Chrome real ainda não executado; build APK debug e fluxo de cadastro no emulador foram validados em 2026-10-10 (`docs/DEVELOPMENT_LOG.md`).
- Chat: notificação push, websocket/tempo real, anexos/imagens e moderação/denúncia/bloqueio; notificações além do selo de convites.
- Leitura do QR pela câmera (hoje o QR só é gerado) e ranking **oficial** entre amigos.
- **Pontos das conquistas oficiais ainda não alimentam o cálculo do Ranking.** Fórmula com bônus de conquistas **proposta/provisória** na ADR-019; integração e validação pendentes.
- Lacuna do cliente: `LocalApi.updateCheckpoint` não consegue limpar a unidade (`lib/shared/data/local_api.dart:237`).
- Ranking **global** ainda sem posição real; a aba foi renomeada para **MEU RANKING** em `ranking_screen.dart`. Ranking oficial entre amigos segue pendente.
- Definir normalização oficial do Ranking por modalidade (o tratamento de menos de três categorias foi decidido: renormalizar, ADR-017).
- Textos dos questionários e conteúdo de níveis: **aprovados pelo usuário em 2026-10-10** (ADR-017), sem validação clínica nem revisão jurídica. Conteúdo final do Ranking por modalidade segue pendente.
- **Aplicar as migrations** `202610100001`–`202610100006` em outros ambientes; usar `server/bin/migrate.dart status/up/verify` e verificar cada destino.
- Contas de teste restantes no banco local aguardam decisão do usuário: nove `teste_` com sufixos `1791660073060`, `1791660127426` e `1791660180142`, além de `testemaestro`, `zz_probe1`, `zz_probe3`, `zz_probe5` e `qa_1791572099671`. Backups e logs do PostgreSQL fora do banco ativo não foram tratados pela exclusão.
- Produzir imagens reais de execução e completar edição de perfil/atividades conforme necessidade do produto.
- **Google login:** concluir e testar o cliente Flutter; publicar a tela de consentimento (sair do modo Teste), cadastrar o SHA-1 de release e disponibilizar uma política de privacidade pública no consentimento. Os escopos `openid`, `email` e `profile` não exigem verificação de escopos sensíveis; escopos sensíveis ou restritos futuros exigiriam verificação do Google.
- **UX/QA:** `/workouts/:planId` foi preservada porque Dashboard e Treinos ainda a abrem; `/activities` continua em memória e avisa sobre perda ao reiniciar. Think Aloud com 2–3 usuários reais é responsabilidade da equipe, ainda não executado. Hanayama está cobrindo foco/ordem de teclado, alvos renderizados e testes de texto a 200%; não declarar esses cenários validados até haver resultado.
- Conformidade com o PDF de telas: ver `docs/qa/auditoria-pdf-telas.md` (blocos D–H implementados; pendências por linha).
- Revisão jurídica dos Termos 0.3 (`docs/legal/TERMOS_DE_USO.md`): resumo aprovado pelo usuário em 2026-10-10 para apresentação da faculdade; controlador, DPO, foro e retenção ficam deliberadamente sem preenchimento (decisão do usuário). Ajustar `termsVersion` no cliente para registrar o aceite da versão 0.3.

## Proposto ou adiado

- Supabase e sincronização remota: adiados (ADR-013); não declarar integração implementada.
- Offline-first com Drift: adiado por decisão do usuário (ADR-012); o protótipo depende da API local.
- IA para sugestões: proposta futura, condicionada a backend e chave segura; atualmente as sugestões são pré-definidas.
- Ranking oficial calculado no servidor, com atividade, nível do questionário e bônus de conquistas: **proposto/provisório** na ADR-019; implementação ainda em conclusão.

## Prioridades do restante

1. **Teste manual no Chrome real** — valida a experiência web que ainda não foi exercitada; exige o usuário ou a extensão `claude-in-chrome`.
2. **Revisão de segurança e privacidade antes de qualquer publicação** — examinar rate limits persistentes, CORS e segredos com as skills `vibe-security` e `security-and-hardening` antes de expor dados e endpoints.
3. **Tempo real no chat e notificações push** — substitui a atualização por polling e permite avisos fora da tela aberta.
4. **Leitura de QR pela câmera** — completa o fluxo de adicionar amigos pelo QR já gerado.
5. **Moderação e denúncia no chat, bloqueio de usuário** — fornece meios de resposta a abuso antes de ampliar o uso social.
6. **Anexos/imagens no chat** — amplia as conversas após as regras de segurança e moderação.
7. **Imagens reais de execução de exercícios e edição de perfil** — conclui conteúdo e controles ainda incompletos nas telas.
8. **Concluir Google login e planejar deploy em outro ambiente** — terminar e testar o cliente, publicar o consentimento e cadastrar o SHA-1 de release; Supabase permanece adiado (ADR-013).
9. **Validação clínica e revisão jurídica dos textos antes de uso público** — confirma questionários e termos aprovados apenas para a apresentação da faculdade.

## Fora do MVP

Pagamentos, anúncios, diagnóstico, integrações com relógios/Google Fit/Apple Health, painel web e algoritmo fisiológico definitivo.
