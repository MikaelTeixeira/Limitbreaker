# Auditoria: app × PDF "Telas e explicações" (2026-10-10)

Fonte: `Limit Breaker info/Telas e explicações.pdf` e `LIMIT BREAKER - Documentação.pdf`. Legenda: ✅ implementado · 🟡 parcial/simulado · ❌ pendente.

| # | Requisito do PDF | Estado | Evidência / lacuna |
|---|---|---|---|
| 1 | Tela inicial: toque avança com fade-out | ✅ | `entry_screens.dart` (`FadeTransition`) |
| 2 | Tela de primeiro login | ✅ | `/welcome`, `/login` |
| 3–4 | Onboarding: objetivo, idade/altura/peso | ✅ | `onboarding_screen.dart`, persistido na API |
| 4 | Questionário de saúde, histórico familiar, limitação física, termos | 🟡 | Telas existem; **conteúdo final das perguntas pendente de decisão do produto**. Termos 0.2 redigidos (`docs/legal/`), **sem revisão jurídica** |
| 5 | Dashboard: treino do dia, histórico, sequência, ranking | 🟡 | Treino do dia e sequência ok; cards de Agenda/Ranking/Atividades navegam; **"Histórico de evolução" ainda é aviso "em desenvolvimento"** |
| 5 | Sem barra lateral (só barra inferior) | ✅ | `MainShell` usa `NavigationBar` |
| 5 | Gráfico de evolução renomeado "Atributos" | 🟡 | Card "ATRIBUTOS" existe e abre o Perfil; **dados vazios** (ver 10) |
| 5 | Cards abrem "falsa página" em tela cheia (agenda editável, ranking, evolução) | 🟡 | Agenda/Ranking abrem telas próprias; Evolução ausente; edição de agenda não validada contra o PDF |
| 6 | Ranking: posição global e entre amigos | 🟡 | Abas Global/Amigos existem; amigos e posição **sem dados reais** (sem backend social) |
| 6 | Pesos 75/15/10; só conquistas oficiais contam | ✅ (cálculo) | `ranking_calculator.dart`; normalização oficial pendente |
| 8 | Lista de amigos, posições, chats individuais e grupos | ❌ | Dados **simulados**; chat é aviso "demonstrativo"; sem grupos |
| 8 | Adicionar amigo: QR + código copiável + "Colar código" | 🟡 | Sheet existe com campo "Colar código" e botão copiar; **QR é ícone fixo e o código é fixo de demonstração** |
| 8 | Convite chega à outra conta e, ao aceitar, vira amizade | ❌ | Convites só locais; sem entrega entre contas/notificação |
| 9 | Conquistas padronizadas e pessoais; só as oficiais pontuam | 🟡 | Separação existe na UI; **criar checkpoint não funciona** e não há motor de conquistas |
| 10 | Perfil: dois gráficos poligonais (músculos e categorias) | 🟡 | `RadarChart` pronto; repositório devolve **listas vazias** (não calcula a partir dos treinos) |
| 10 | Questionários de múltipla escolha geram gráficos e nível | ❌ | Respostas são salvas, mas **nenhum cálculo de nível/gráfico** as usa |
| 10 | Perfil: estatísticas reais | 🟡 | Sequência/treinos/conquistas fixos em 0 e nome genérico "SEU PERFIL" |
| — | Notificações (convites) | ❌ | Sino do Dashboard sem ação |

## Correções aplicadas nesta data
- Saudação do Dashboard deixou de usar nome fixo; card "Ranking atual" adicionado.
- Conquistas: removidos "12 PONTOS" e a meta fictícia "Correr 10 km · 52%".
- Amigos: botão de copiar código adicionado.
- Termos 0.2 acessíveis a partir do onboarding (`/terms`).

## Blocos propostos para fechar a conformidade (pendente de aprovação de escopo)
- **D — Dados do Perfil/Atributos:** calcular gráficos de músculos e categorias a partir de treinos/atividades; estatísticas reais do Perfil; nome real.
- **E — Questionários → nível:** definir conteúdo e regra de pontuação (decisão de produto) e calcular nível.
- **F — Social real:** código/QR de usuário, convites entre contas, notificações, amizade, chat individual e grupos (backend + migrações).
- **G — Conquistas e checkpoints:** motor de conquistas oficiais, CRUD de checkpoints pessoais.
- **H — Dashboard:** card/tela de Histórico de evolução e agenda editável.
