# Auditoria: app × PDF "Telas e explicações" (2026-10-10)

Fonte: `Limit Breaker info/Telas e explicações.pdf` e `LIMIT BREAKER - Documentação.pdf`. Legenda: ✅ implementado · 🟡 parcial/simulado · ❌ pendente.

| # | Requisito do PDF | Estado | Evidência / lacuna |
|---|---|---|---|
| 1 | Tela inicial: toque avança com fade-out | ✅ | `entry_screens.dart` (`FadeTransition`) |
| 2 | Tela de primeiro login | ✅ | `/welcome`, `/login` (`app_router.dart`) |
| 3–4 | Onboarding: objetivo, idade/altura/peso | ✅ | `onboarding_screen.dart`, persistido na API |
| 4 | Questionário de saúde | 🟡 | PAR-Q adaptado (8) em `questionnaires.dart`; texto **aprovado pelo usuário em 2026-10-10**, sem validação clínica |
| 4 | Histórico familiar e limitação física | 🟡 | Telas e persistência existem; histórico familiar é "pergunta demonstrativa" (`onboarding_screen.dart:527`); textos **aprovados pelo usuário em 2026-10-10** |
| 4 | Termos e consentimento | 🟡 | Termos 0.3 com leitor `/terms` e `termsVersion = '0.3'`; resumo **aprovado pelo usuário em 2026-10-10**; **sem revisão jurídica**; controlador/DPO/foro mantidos em branco por decisão do usuário (apresentação da faculdade) |
| 5 | Dashboard: treino do dia, histórico, sequência, ranking | ✅ | `dashboard_screen.dart`; card Ranking, Agenda, Atividades, Evolução navegam |
| 5 | Sem barra lateral (só barra inferior) | ✅ | `MainShell` usa `NavigationBar` |
| 5 | Gráfico de evolução renomeado "Atributos" | ✅ | Card "PERFIL E ATRIBUTOS" abre o Perfil com gráficos reais (`profile_stats.dart`) |
| 5 | Cards abrem "falsa página" (agenda editável, ranking, evolução) | ✅ | `/schedule`, `/ranking`, `/evolution` (bloco H, `ce7089d`) |
| 6 | Ranking: posição entre amigos | 🟡 | Aba AMIGOS real, mas **provisória** (treinos em 30 dias, não oficial); ranking oficial entre amigos pendente |
| 6 | Ranking: posição global | ❌ | A aba agora diz "MEU RANKING" (`ranking_screen.dart`); posição global real segue ausente |
| 6 | Pesos 75/15/10; só conquistas oficiais contam | 🟡 | Pesos e renormalização em `ranking_calculator.dart` (ADR-017); bônus de pontos oficiais **proposto/provisório** na ADR-019, ainda não integrado ao Ranking; normalização oficial pendente |
| 8 | Lista de amigos e posições | ✅ | `friends_screen.dart`, API de amizades (bloco F1, `79782fd`) |
| 8 | Chat individual | ✅ | `/chats/:id`, API `/conversations` (bloco F2, `6a77a86`); polling de 5 s, **sem push/websocket/anexos/moderação** |
| 8 | Grupos | ✅ | `/chats/new-group`, até 20 membros, admin (bloco F2); mesmas lacunas de chat |
| 8 | Adicionar amigo: QR + código copiável + "Colar código" | 🟡 | Código real `LB-XXXXXXXX`, copiar, colar e QR **gerado**; **leitura do QR pela câmera pendente** |
| 8 | Convite chega à outra conta e, ao aceitar, vira amizade | ✅ | Convites entre contas, limites 200/50, rate limit 20/h (F1) |
| 9 | Conquistas padronizadas e pessoais; só as oficiais pontuam | 🟡 | 10 oficiais derivadas dos treinos + checkpoints via API (bloco G, `4471cbe`); **pendente:** pontos não alimentam o Ranking (ADR-019 proposta); `LocalApi.updateCheckpoint` não limpa a unidade (`local_api.dart:237`) |
| 10 | Perfil: dois gráficos poligonais (músculos e categorias) | ✅ | `profile_stats.dart` (bloco D, `3d5f81c`) |
| 10 | Questionários de múltipla escolha geram gráficos e nível | ✅ | Nível inicial Ferro 1..Diamante 3 no Perfil (bloco E, `5178913`); regras e textos **aprovados pelo usuário em 2026-10-10** (sem validação clínica) |
| 10 | Perfil: estatísticas reais | ✅ | Sequência, total de treinos, conquistas derivadas (blocos D e G); nome real com fallback "SEU PERFIL" |
| — | Notificações (convites) | 🟡 | Sino com selo por polling e lista de convites (`showInvitesSheet`); **sem push** e sem outros tipos |
| — | Exclusão da própria conta e por administrador | ✅ | `DELETE /me` com senha, `DELETE /admin/users/<id>`, Perfil e painel admin (`2bddcfa`); migration `202610100006_account_deletion.sql` cria `account_deletions` sem dados pessoais |

## Correções aplicadas nesta data
- Saudação do Dashboard deixou de usar nome fixo; card "Ranking atual" adicionado.
- Conquistas: removidos "12 PONTOS" e a meta fictícia "Correr 10 km · 52%".
- Amigos: botão de copiar código adicionado.
- Termos 0.2 acessíveis a partir do onboarding (`/terms`).

## Blocos de conformidade (D–H implementados)
- ✅ **D (`3d5f81c`)** Perfil/Atributos reais · ✅ **E (`5178913`)** questionários → nível (ADR-017) · ✅ **F1 (`79782fd`)** amigos, convites, QR gerado, ranking provisório · ✅ **F2 (`6a77a86`)** chat individual e em grupo · ✅ **G (`4471cbe`)** conquistas oficiais e checkpoints · ✅ **H (`ce7089d`)** evolução e agenda.
- Migrations `202610100001`–`202610100006` pendentes de verificação e aplicação em outros ambientes.

## Atualização após o commit `2bddcfa`

- **Implementado:** exclusão de conta nas duas interfaces e na API; `schema_migrations` com checksum e comandos `server/bin/migrate.dart status/up/verify`. A migration `202610100006_account_deletion.sql` registra somente data e motivo da exclusão. Aplicação em outros ambientes não verificada.
- **Operação local informada:** sete contas de teste anteriores removidas do banco ativo; nove `teste_` dos sufixos `1791660073060`, `1791660127426` e `1791660180142`, `testemaestro`, `zz_probe1/3/5` e `qa_1791572099671` aguardam decisão do usuário. Backups e logs do PostgreSQL fora do banco ativo não foram tratados; o banco não foi reconsultado nesta auditoria documental.
- **Proposto/provisório:** Ranking oficial calculado no servidor com bônus das conquistas (ADR-019); integração e posições oficiais ainda pendentes.

## Reavaliação documental de UX/design — equipe, 2026-10-10

- **Corrigido no código:** Dashboard usa estatísticas dos treinos da API e evolução semanal, com saudação por horário; a mensagem de primeiro treino considera o histórico. `profileStatsProvider` devolve estado vazio em falha da API, limite ainda a observar. Evidência: `dashboard_screen.dart`, `app_repository_providers.dart`, `evolution_provider.dart`.
- **Corrigido nos pares calculados do tema:** contornos/indicador de UI documentados ≥ 3:1 e texto sobre dourado ≥ 4,5:1 (`app_theme.dart`, `docs/design/contrast_check.py`). O tema configura alvos de 48–54 dp para controles específicos, acima da meta de 44 px lógicos; medição dos demais alvos renderizados segue com Hanayama. `StateCard` compartilhado cobre loading/erro/vazio/sucesso e está integrado a Dashboard, Ranking e Treinos.
- **Corrigido no fluxo e nos rótulos:** splash semântico com `InkWell` consulta sessão e direciona a login/onboarding/home/admin; login usa Enter (`onSubmitted`), autofill e erro persistente. Estão no código **MEU RANKING**, **PERFIL E ATRIBUTOS**, **EVOLUÇÃO DOS TREINOS**, **ATIVIDADES LOCAIS** e **INICIAR TREINO LIVRE**. Radar usa 11 px, data da evolução 12 px; exercícios e seletor exibem ícones semânticos em vez de “IMAGEM PENDENTE”. Evidência: `entry_screens.dart`, `session_destination.dart`, `access_screens.dart`, `ranking_screen.dart`, `dashboard_screen.dart`, `radar_chart.dart`, `evolution_screen.dart`, `exercises_screen.dart`, `workout_registration_screen.dart`.
- **Pendente:** a rota `/workouts/:planId` permanece porque Dashboard e Treinos a abrem; `/activities` usa dados em memória e avisa sobre perda ao reiniciar. Think Aloud com 2–3 usuários reais é responsabilidade da equipe e não foi executado; Hanayama cobre foco/ordem de teclado e testes com texto a 200%. Esta reavaliação não altera a avaliação original nem atribui nova nota.
