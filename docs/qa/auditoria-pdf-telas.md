# Auditoria: app × PDF "Telas e explicações" (2026-10-10)

Fonte: `Limit Breaker info/Telas e explicações.pdf` e `LIMIT BREAKER - Documentação.pdf`. Legenda: ✅ implementado · 🟡 parcial/simulado · ❌ pendente.

| # | Requisito do PDF | Estado | Evidência / lacuna |
|---|---|---|---|
| 1 | Tela inicial: toque avança com fade-out | ✅ | `entry_screens.dart` (`FadeTransition`) |
| 2 | Tela de primeiro login | ✅ | `/welcome`, `/login` (`app_router.dart`) |
| 3–4 | Onboarding: objetivo, idade/altura/peso | ✅ | `onboarding_screen.dart`, persistido na API |
| 4 | Questionário de saúde | 🟡 | PAR-Q adaptado (8) em `questionnaires.dart`; texto **aprovado pelo usuário em 2026-10-10**, sem validação clínica |
| 4 | Histórico familiar e limitação física | 🟡 | Telas e persistência existem; histórico familiar é "pergunta demonstrativa" (`onboarding_screen.dart:527`); textos **aprovados pelo usuário em 2026-10-10** |
| 4 | Termos e consentimento | 🟡 | Termos 0.2 com leitor `/terms`; resumo **aprovado pelo usuário em 2026-10-10**; **sem revisão jurídica**; controlador/DPO/foro mantidos em branco por decisão do usuário (apresentação da faculdade) |
| 5 | Dashboard: treino do dia, histórico, sequência, ranking | ✅ | `dashboard_screen.dart`; card Ranking, Agenda, Atividades, Evolução navegam |
| 5 | Sem barra lateral (só barra inferior) | ✅ | `MainShell` usa `NavigationBar` |
| 5 | Gráfico de evolução renomeado "Atributos" | ✅ | Card "ATRIBUTOS" abre o Perfil com gráficos reais (`profile_stats.dart`) |
| 5 | Cards abrem "falsa página" (agenda editável, ranking, evolução) | ✅ | `/schedule`, `/ranking`, `/evolution` (bloco H, `ce7089d`) |
| 6 | Ranking: posição entre amigos | 🟡 | Aba AMIGOS real, mas **provisória** (treinos em 30 dias, não oficial); ranking oficial entre amigos pendente |
| 6 | Ranking: posição global | 🟡 | Aba GLOBAL mostra `#1` fixo (`ranking_screen.dart`); sem posição global real |
| 6 | Pesos 75/15/10; só conquistas oficiais contam | 🟡 | Pesos e renormalização em `ranking_calculator.dart` (ADR-017); **pontos de conquistas oficiais ainda não alimentam o Ranking** (decisão de produto); normalização oficial pendente |
| 8 | Lista de amigos e posições | ✅ | `friends_screen.dart`, API de amizades (bloco F1, `79782fd`) |
| 8 | Chat individual | ✅ | `/chats/:id`, API `/conversations` (bloco F2, `6a77a86`); polling de 5 s, **sem push/websocket/anexos/moderação** |
| 8 | Grupos | ✅ | `/chats/new-group`, até 20 membros, admin (bloco F2); mesmas lacunas de chat |
| 8 | Adicionar amigo: QR + código copiável + "Colar código" | 🟡 | Código real `LB-XXXXXXXX`, copiar, colar e QR **gerado**; **leitura do QR pela câmera pendente** |
| 8 | Convite chega à outra conta e, ao aceitar, vira amizade | ✅ | Convites entre contas, limites 200/50, rate limit 20/h (F1) |
| 9 | Conquistas padronizadas e pessoais; só as oficiais pontuam | 🟡 | 10 oficiais derivadas dos treinos + checkpoints via API (bloco G, `4471cbe`); **pendente:** pontos não alimentam o Ranking; `LocalApi.updateCheckpoint` não limpa a unidade (`local_api.dart:237`) |
| 10 | Perfil: dois gráficos poligonais (músculos e categorias) | ✅ | `profile_stats.dart` (bloco D, `3d5f81c`) |
| 10 | Questionários de múltipla escolha geram gráficos e nível | ✅ | Nível inicial Ferro 1..Diamante 3 no Perfil (bloco E, `5178913`); regras e textos **aprovados pelo usuário em 2026-10-10** (sem validação clínica) |
| 10 | Perfil: estatísticas reais | ✅ | Sequência, total de treinos, conquistas derivadas (blocos D e G); nome real com fallback "SEU PERFIL" |
| — | Notificações (convites) | 🟡 | Sino com selo por polling e lista de convites (`showInvitesSheet`); **sem push** e sem outros tipos |

## Correções aplicadas nesta data
- Saudação do Dashboard deixou de usar nome fixo; card "Ranking atual" adicionado.
- Conquistas: removidos "12 PONTOS" e a meta fictícia "Correr 10 km · 52%".
- Amigos: botão de copiar código adicionado.
- Termos 0.2 acessíveis a partir do onboarding (`/terms`).

## Blocos de conformidade (D–H implementados)
- ✅ **D (`3d5f81c`)** Perfil/Atributos reais · ✅ **E (`5178913`)** questionários → nível (ADR-017) · ✅ **F1 (`79782fd`)** amigos, convites, QR gerado, ranking provisório · ✅ **F2 (`6a77a86`)** chat individual e em grupo · ✅ **G (`4471cbe`)** conquistas oficiais e checkpoints · ✅ **H (`ce7089d`)** evolução e agenda.
- Migrations `202610100001`–`202610100005` pendentes em outros ambientes (não verificado em quais ambientes já foram aplicadas).
