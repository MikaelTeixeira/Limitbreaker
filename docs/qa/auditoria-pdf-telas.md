# Auditoria: app × PDF "Telas e explicações" (2026-10-10)

Fonte: `Limit Breaker info/Telas e explicações.pdf` e `LIMIT BREAKER - Documentação.pdf`. Legenda: ✅ implementado · 🟡 parcial/simulado · ❌ pendente.

| # | Requisito do PDF | Estado | Evidência / lacuna |
|---|---|---|---|
| 1 | Tela inicial: toque avança com fade-out | ✅ | `entry_screens.dart` (`FadeTransition`) |
| 2 | Tela de primeiro login | ✅ | `/welcome`, `/login` |
| 3–4 | Onboarding: objetivo, idade/altura/peso | ✅ | `onboarding_screen.dart`, persistido na API |
| 4 | Questionário de saúde, histórico familiar, limitação física, termos | 🟡 | Telas existem; saúde = PAR-Q adaptado (8) em `questionnaires.dart`; histórico familiar e limitações seguem demonstrativos; **textos propostos, sem validação clínica**. Termos 0.2 redigidos (`docs/legal/`), **sem revisão jurídica** |
| 5 | Dashboard: treino do dia, histórico, sequência, ranking | 🟡 | Treino do dia e sequência ok; cards de Agenda/Ranking/Atividades navegam; Histórico de evolução em `/evolution` (bloco H, `ce7089d`) |
| 5 | Sem barra lateral (só barra inferior) | ✅ | `MainShell` usa `NavigationBar` |
| 5 | Gráfico de evolução renomeado "Atributos" | 🟡 | Card "ATRIBUTOS" abre o Perfil, cujos gráficos agora usam dados dos treinos (ver 10) |
| 5 | Cards abrem "falsa página" em tela cheia (agenda editável, ranking, evolução) | ✅ | Agenda editável (`/schedule`, `weekdays` nas rotinas), Ranking e Evolução (`/evolution`) abrem telas próprias (bloco H, `ce7089d`); migration `202610100002` pendente em outros ambientes |
| 6 | Ranking: posição global e entre amigos | 🟡 | Aba Amigos usa dados reais com ranking **provisório** por treinos nos últimos 30 dias (bloco F1, `79782fd`); **ranking oficial entre amigos pendente** |
| 6 | Pesos 75/15/10; só conquistas oficiais contam | ✅ (cálculo) | `ranking_calculator.dart`; normalização oficial pendente |
| 8 | Lista de amigos, posições, chats individuais e grupos | 🟡 | Lista de amigos real (bloco F1, `79782fd`); **chats individuais e grupos pendentes** (F2 em andamento, não implementado) |
| 8 | Adicionar amigo: QR + código copiável + "Colar código" | 🟡 | Código real `LB-XXXXXXXX`, copiar, "Colar código" e QR gerado no app (bloco F1, `79782fd`); **leitura do QR pela câmera pendente** |
| 8 | Convite chega à outra conta e, ao aceitar, vira amizade | ✅ | Convite entre contas, aceite vira amizade; limites 200 amigos/50 convites e rate limit 20/h (bloco F1, `79782fd`); migration `202610100004` pendente em outros ambientes |
| 9 | Conquistas padronizadas e pessoais; só as oficiais pontuam | 🟡 | Conquistas oficiais derivadas dos treinos (10 itens, pontos reais) e checkpoints pessoais via API (bloco G, `4471cbe`); **pendente:** pontos oficiais ainda não alimentam o Ranking (decisão de produto), `updateCheckpoint` não limpa a unidade e migration `202610100003` em outros ambientes. |
| 10 | Perfil: dois gráficos poligonais (músculos e categorias) | ✅ | Gráficos calculados dos treinos reais (`profile_stats.dart`, bloco D, `3d5f81c`) |
| 10 | Questionários de múltipla escolha geram gráficos e nível | ✅ | Nível inicial (Ferro 1 a Diamante 3) calculado das respostas e exibido no Perfil (bloco E, `5178913`); regras e textos **propostos**, sem validação clínica |
| 10 | Perfil: estatísticas reais | 🟡 | Sequência e total de treinos reais (bloco D); conquistas oficiais derivadas dos treinos (bloco G) |
| — | Notificações (convites) | 🟡 | Sino com selo de convites atualizado por polling (bloco F1); sem outros tipos de notificação |

## Correções aplicadas nesta data
- Saudação do Dashboard deixou de usar nome fixo; card "Ranking atual" adicionado.
- Conquistas: removidos "12 PONTOS" e a meta fictícia "Correr 10 km · 52%".
- Amigos: botão de copiar código adicionado.
- Termos 0.2 acessíveis a partir do onboarding (`/terms`).

## Blocos propostos para fechar a conformidade (pendente de aprovação de escopo)
- ✅ **D (implementado, `3d5f81c`) — Dados do Perfil/Atributos:** calcular gráficos de músculos e categorias a partir de treinos/atividades; estatísticas reais do Perfil; nome real.
- ✅ **E (implementado, `5178913`) — Questionários → nível** (ADR-017); pendente validação clínica e migration em outros ambientes.
- 🟡 **F — Social real (F1 implementado, `79782fd`; F2 chat/grupos em andamento, pendente):** código/QR de usuário, convites entre contas, notificações, amizade, chat individual e grupos (backend + migrações).
- ✅ **G (implementado, `4471cbe`) — Conquistas e checkpoints:** motor de conquistas oficiais, CRUD de checkpoints pessoais.
- ✅ **H (implementado, `ce7089d`) — Dashboard:** card/tela de Histórico de evolução e agenda editável.
