# Log de desenvolvimento

> Este arquivo é histórico: afirmações sobre trabalho "pendente" registram o estado na data de cada entrada. O estado corrente e a ordem de execução ficam em `BACKLOG.md`.

## 2026-09-14 — Bloco 3 iniciado

- A estrutura Flutter foi simplificada: contratos sem segunda implementação, métodos mortos, um repositório duplicado e a configuração Supabase inativa foram removidos.
- O perfil passou a carregar dados da sessão autenticada e permite editar nome, idade, altura e peso pela API local.
- A alteração de nome atualiza `app_profiles` e `users` na mesma transação; o e-mail permanece somente leitura.
- O levantamento paralelo definiu como próxima fatia a unificação das atividades persistidas com histórico e recordes.
- Corrida, ciclismo e natação passaram a usar as sessões do PostgreSQL como fonte única de histórico e recordes; o formulário antigo deixou de gravar em memória.
- O histórico passou a abrir o detalhe persistido, incluindo exercícios e séries, e permite exclusão confirmada com isolamento pelo perfil autenticado.

## 2026-09-09 — Ambiente local revalidado

- Flutter, Dart, Java, Android SDK, Chrome e PostgreSQL foram validados no Windows.
- A API local passou a localizar o Dart pelo `PATH`, aceitar a `DATABASE_URL` do ambiente como fallback e iniciar pelo wrapper versionado `flutter.bat`.
- A conexão da API com o PostgreSQL respondeu normalmente pelo endpoint de saúde.
- O projeto passou nos 23 testes e a referência visual foi atualizada para o Flutter 3.47.2.
- O APK de depuração foi compilado com sucesso usando Android SDK 37; as dependências nativas e o CMake necessários ficaram instalados localmente.
- A versão web foi carregada e navegou da abertura até a tela de login. A criação de um AVD Android permanece opcional enquanto os testes forem realizados no Chrome.

## 2026-09-09 — Persistência do onboarding e sugestões

- Objetivo, prioridades esportivas, nível de atividade, histórico familiar, limitações e versão do consentimento passaram a ser persistidos pelo perfil autenticado.
- A API calcula e armazena o perfil de treino de forma idempotente, sem expor a conexão PostgreSQL ao Flutter.
- Sugestões pré-definidas passaram a ser geradas pela API conforme modalidade e perfil de treino e registradas no PostgreSQL.
- Um ciclo descartável de integração validou cadastro, onboarding, criação e listagem de sugestão; os dados temporários foram removidos após o teste.

## 2026-08-06 — Fase 1

- Inicializado projeto Flutter 3.44.4 / Dart 3.12.2 para Android e iOS.
- Adicionados `go_router`, `flutter_riverpod` e `shared_preferences` via `flutter pub add`.
- Implementados arquitetura feature-first, tema, rotas, mocks, domínio de Ranking e vertical slice navegável.
- Implementados onboarding em seis etapas, Dashboard, Ranking, Amigos, Conquistas, Perfil e gráficos dinâmicos.
- Criados nove testes funcionais/de domínio e um golden mobile de regressão visual.
- `dart format`, `flutter analyze` e `flutter test` concluídos com sucesso.
- `flutter build apk --debug` foi tentado duas vezes, mas o processo Gradle não produziu resultado dentro de 2 e 5 minutos; revalidação pendente.

## 2026-08-06 — Fase 2 iniciada

- Iniciada a implementação incremental de treinos e atividades com armazenamento local em memória.
- Backend, autenticação e sincronização continuam fora do escopo até decisão técnica explícita.
- Implementados modelos de séries e exercícios realizados, repositório local de sessões e rotina demonstrativa editável.
- Implementadas telas para escolher rotina, iniciar treino, informar séries/repetições/carga e concluir localmente.
- Concluída a Fase 2 com registro de atividades, histórico e recorde pessoal de corrida, todos locais em memória.

## 2026-08-07 — Fase 3 iniciada

- Adicionados estados explícitos para convite de amizade e operações locais de envio, aceite e recusa.
- A tela Amigos agora diferencia convites recebidos e enviados; aceitar um recebido adiciona a pessoa ao círculo local. QR, código de convite e chat seguem demonstrativos até a integração do backend.

## 2026-08-07 — Fase 4 iniciada

- Adicionada base de Supabase/PostgreSQL: configuração segura por `--dart-define`, exemplo de ambiente e migração inicial com RLS.
- Nenhum projeto externo, URL ou chave foi configurado; a aplicação segue usando dados locais até a conexão ser fornecida.
- Google Auth foi priorizado para a Fase 4, após criação do projeto Supabase e configuração segura de OAuth (Client ID, Client Secret, callbacks e deep links).

## 2026-08-07 — Ambiente Android

- Instaladas as Android Command-line Tools oficiais e aceitas as licenças do Android SDK.
- `flutter doctor` passou a validar o toolchain Android.
- O AVD existente `Medium_Phone` permaneceu offline após cold boot; recriação/ajuste do AVD fica pendente.

## 2026-08-10 — Persistência local iniciada

- Criado o banco PostgreSQL local `limitbreaker` e aplicada a migração inicial de perfis, avaliações de saúde, respostas descritivas e sugestões de treino.
- A aplicação Flutter ainda não acessa o banco diretamente: a próxima fatia cria uma API local autenticada, sem senha de banco no APK.
- Definida e testada a classificação autorrelatada dos quatro perfis de treino.

## 2026-08-10 — Estados iniciais e modalidades

- Removidos os dados fictícios pré-carregados de treino, amigos, conquistas, ranking e gráficos. Uma conta nova inicia com zero registros e posição global inicial #1 enquanto não houver outra pessoa cadastrada.
- Adicionado carrossel de modalidades no onboarding, com seleção obrigatória e sem repetição para os pesos 75/15/10.
- Adicionadas ilustrações temporárias geradas por IA em preto e branco para musculação, corrida, ciclismo, natação, futebol e lutas.
- Incluído campo obrigatório de e-mail no onboarding; o esquema PostgreSQL já garante unicidade por perfil.

## 2026-08-11 — Registro manual de treinos

- A navegação inferior substituiu Conquistas por Treinos, com ícone de halter. Conquistas permanecem disponíveis na seção Perfil.
- Criado fluxo de lançamento manual: escolha de modalidade, pace para corrida/ciclismo, distância para natação e montagem de musculação por grupo muscular.
- A musculação permite pesquisar no catálogo, adicionar exercícios e informar séries, repetições e carga antes de finalizar. Antebraço foi incluído entre os grupos musculares.
- As imagens de execução permanecem explicitamente marcadas como “Imagem pendente” até a entrega das fotos reais.
- Nenhum treino é criado por demonstração: o histórico só é atualizado após “Finalizar treino”. Nesta fatia, os lançamentos ainda vivem no repositório local em memória; a persistência pelo servidor PostgreSQL continua como próximo passo de backend.

## 2026-08-17 — Persistência local concluída

- Aplicada migração de sessões, treinos, exercícios, séries e cargas no PostgreSQL local.
- Implementada API local autenticada para cadastro, login e lançamentos de treino; senhas usam bcrypt, tokens de sessão são aleatórios e apenas seus hashes são persistidos.
- O Flutter envia o cadastro/login à API e usa armazenamento seguro do dispositivo para o token. “Finalizar treino” envia musculação, corrida, ciclismo ou natação ao PostgreSQL, sem dados de demonstração.
- Histórico de treinos consulta a API local. `flutter test` e a checagem de conexão da API com PostgreSQL foram concluídos com sucesso.

## 2026-08-17 — Estágios de Ranking

- Definidos e implementados 15 estágios: Bronze, Prata, Ouro, Diamante e Platina, cada um em I, II e III.
- A apresentação usa a escala normalizada provisória de 0–100, dividida em faixas iguais até que a normalização oficial por modalidade seja definida.

## 2026-08-17 — Catálogo de exercícios

- Criadas as tabelas `exercise_categories` e `exercises`, com chave estrangeira, restrições de unicidade e índices de consulta.
- Incluídos 86 exercícios de academia em 10 categorias, sem inserir exercícios, treinos ou contas fictícias.

## 2026-08-17 — Contas locais

- Criada a tabela `users` como fonte de autenticação local, separada do perfil físico e com vínculo opcional via chave estrangeira.
- Inserida a conta local solicitada para Mikael Teixeira; apenas o hash bcrypt da senha foi armazenado.

## 2026-08-17 — Fluxo único de cadastro

- Removida a tela duplicada de dados básicos antes do onboarding.
- O cadastro abre diretamente o onboarding, cuja primeira etapa reúne nome de exibição, e-mail, nome de usuário, senha, idade, altura em cm e peso em kg.

## 2026-08-17 — Administração local

- Adicionado tipo de conta `standard`/`administrator`, estado de ativação e sessões vinculadas à conta.
- Mikael Teixeira foi configurado como administrador.
- Criado painel administrativo exclusivo para criar eventos, administrar exercícios e ativar/desativar contas, promover/rebaixar administradores e redefinir senhas.

## 2026-09-13 — Inicialização local reproduzível

- Corrigido o preflight CORS para permitir `PATCH` e `DELETE` no painel administrativo web.
- Versionado o wrapper Windows que prepara a API local antes de encaminhar `flutter run`.
- Adicionado seed idempotente por `server/.env` para criar ou promover a conta administrativa sem versionar senha.

## 2026-10-07 — Blocos A–C: fechamento do protótipo Android

- **Bloco A** — `43e9ca0`, `0b219ac`, `5ef4879`: onboarding persistido por endpoints autenticados da API local, sugestões servidas pelo backend e mensagem segura em falha de API. O código confirma submissão e carregamento; dados sensíveis seguem as regras locais do backend.
- **Bloco B** — `9705be2`, `6924f54`, `c989e3d`: rotinas salvas, último treino, séries ordenadas e exclusão recuperável; correção de falha de restauração e diálogo de renomeação.
- **Bloco C** — `2286d2e`, `8b0a0c8`, `57590bf`: histórico com filtros/paginação, edição, exclusão lógica e restauração em janela de 60 s; PATCH parcial e falha de restauração recuperável.
- Verificações automatizadas correspondentes foram acrescentadas nos commits do servidor e app; este registro não executa QA novo.
- Offline-first com Drift e integração Supabase permanecem adiados por decisão do usuário (ADRs-012/013).

## 2026-10-10 — Cadastro: conflito de e-mail/usuário

- `POST` de cadastro agora distingue duplicidade de e-mail e de nome de usuário (409 com `code` `duplicate_email`/`duplicate_username`) via `server/lib/auth/register_conflict.dart`; erros de banco não relacionados deixam de ser mascarados como conflito.
- Teste de unidade do servidor e teste `onboarding_signup_live_test.dart` adicionados; registro validado manualmente no Chrome.
- Verificação desta data: `flutter analyze` sem problemas, `flutter test` 68 passando (2 ignorados), `dart test` do servidor 60 passando.
- **Pendente:** validar o cadastro no emulador Android e `flutter build apk --debug`; mudanças ainda sem commit.

## 2026-10-10 — Termos 0.2 e auditoria contra o PDF

- Redigidos Termos de Uso e Política de Privacidade 0.2 (`docs/legal/`, asset `assets/legal/`), com tela `/terms` e link no onboarding; versão de aceite passa a `0.2`. **Rascunho sem revisão jurídica.**
- Auditoria completa do app contra o PDF de telas: `docs/qa/auditoria-pdf-telas.md`.
- Ajustes: saudação sem nome fixo, card Ranking no Dashboard, remoção de dados fictícios em Conquistas, copiar código em Amigos; golden do Dashboard atualizado.
- Google OAuth registrado como escopo futuro (backlog). Verificação: `flutter analyze` limpo, `flutter test` 68 passando.

## 2026-10-10 — Blocos D e E: Perfil real, questionários e nível inicial

- **Bloco D** — `3d5f81c`: Perfil com sequência, total de treinos e gráficos poligonais (músculos e categorias) calculados dos treinos reais (`lib/features/profile/domain/profile_stats.dart`); ranking com estágios estilo jogo e domínio de pontuação de questionários.
- **Bloco E** — `5178913`: questionário de saúde PAR-Q adaptado (8 perguntas sim/não) e questionário esportivo (5 perguntas, pontos 0–4, `null` = não se aplica) em `lib/features/onboarding/domain/questionnaires.dart`; respostas persistidas em `onboarding_profiles.performance_answers` (`database/migrations/202610100001_onboarding_performance.sql`); nível inicial exibido no Perfil; ranking renormaliza os pesos 75/15/10 quando há menos de 3 modalidades; catálogo Ferro/Bronze/Prata/Ouro/Platina/Diamante × 3 (18 estágios).
- Decisões do usuário registradas na ADR-017. Textos para revisão: PDF "Textos dos questionarios.pdf" gerado no Desktop (fora do repositório).
- **Pendente:** validação clínica dos textos dos questionários; revisão jurídica dos Termos; aplicar a migration `202610100001` em outros ambientes. Este registro não executou QA novo.

## 2026-10-10 — Bloco H: Histórico de evolução e agenda editável

- **Bloco H** — `ce7089d`: tela `/evolution` (8 semanas, treinos e volume; `lib/features/evolution/`) e agenda editável `/schedule` (`lib/features/schedule/`) com dias da semana nas rotinas. Migration `database/migrations/202610100002_routine_weekdays.sql`; `GET /routines/today`; `PATCH` de `weekdays` com erros 422 para valores inválidos (`server/lib/http/routine_routes.dart`, `routine_store.dart`). Testes de app e servidor incluídos no commit; este registro não executou QA novo.
- **Pendente:** aplicar as migrations `202610100001` e `202610100002` em outros ambientes.

## 2026-10-10 — Bloco G: Conquistas oficiais e checkpoints pessoais

- **Bloco G** — `4471cbe`: conquistas oficiais derivadas dos treinos (catálogo de 10 itens com pontos em `lib/features/achievements/domain/official_achievements.dart`); tela com pontos reais e progresso; checkpoints pessoais com migration `database/migrations/202610100003_checkpoints.sql` e `GET/POST/PATCH/DELETE /checkpoints` (limite de 50 por perfil; erros 422/409/404/401; `server/lib/http/checkpoint_routes.dart`). Testes de app e servidor incluídos no commit; este registro não executou QA novo.
- **Pendente:** os pontos oficiais **ainda não alimentam o cálculo do Ranking** (decisão de produto); `LocalApi.updateCheckpoint` não consegue limpar a unidade (`lib/shared/data/local_api.dart:237`); aplicar a migration `202610100003` em outros ambientes.

## 2026-10-10 — Bloco F1: Social real (amigos, convites e ranking provisório)

- **Bloco F1** — `79782fd`: código de amigo real (`LB-XXXXXXXX`), convites entre contas, amizade, ranking de amigos **provisório** (treinos nos últimos 30 dias; **não é o Ranking oficial**), QR gerado no app (`qr_flutter`) e sino do Dashboard com selo atualizado por polling. Limites: 200 amigos e 50 convites; rate limit de 20 tentativas/hora em `POST /friends/requests`. Migration `database/migrations/202610100004_friends.sql`; servidor em `server/lib/friends/`, `server/lib/http/friend_routes.dart`; app em `lib/features/friends/`. Testes de app e servidor incluídos no commit; este registro não executou QA novo.
- **Pendente:** leitura do QR pela câmera; ranking oficial entre amigos; aplicar a migration `202610100004` em outros ambientes; chat e grupos (bloco F2 em andamento — **não implementado**). A dependência `qr_flutter` entrou em `pubspec.yaml`; AGENTS.md exige ADR curta para dependência nova (não localizada em `docs/DECISIONS.md`).

## 2026-10-10 — Bloco F2: Chat individual e em grupo

- **Bloco F2** — `6a77a86`: conversas `direct`/`group` entre amigos (migration `database/migrations/202610100005_chat.sql`; até 20 membros, admin de grupo, mensagens de 1 a 2000 caracteres, exclusão lógica pelo autor, contagem de não lidas); polling de 5 s, **sem websocket**; rate limit de 30 mensagens/min por perfil em memória; 404 idêntico para conversa inexistente/alheia; conversa direta continua legível após o fim da amizade (envio bloqueado, 409). Servidor: `server/lib/chat/`, `server/lib/http/chat_routes.dart`; app: `lib/features/chat/`, rotas `/chats`. Testes de app e servidor incluídos no commit; este registro não executou QA novo.
- **Pendente (não implementado):** notificação push; websocket/tempo real; anexos/imagens; moderação/denúncia/bloqueio; leitura do QR pela câmera; ranking oficial entre amigos; aplicar a migration `202610100005` em outros ambientes.
- Passada de reconciliação de `docs/qa/auditoria-pdf-telas.md` com o código atual e atualização do Estado consolidado do `docs/BACKLOG.md`.

## 2026-10-10 — Aprovação dos textos dos questionários

- O usuário **aprovou** o PDF "Textos dos questionarios" (Desktop, fora do repositório) para uso como está: PAR-Q adaptado, questionário esportivo, regra de nível, textos de histórico familiar/limitações/consentimento e resumo dos Termos 0.2.
- **Sem validação clínica nem revisão jurídica.** O usuário decidiu manter o documento sem controlador/DPO/foro, por ser para apresentação da faculdade.
- Apenas documentação atualizada (`docs/BACKLOG.md`, `docs/DECISIONS.md` ADR-017, `docs/qa/auditoria-pdf-telas.md`); nenhuma tela ou código alterado; sem QA novo. O conteúdo final do Ranking por modalidade segue pendente.

## 2026-10-10 — Validação QA: Android, API real e web

- **Android (emulador `limitbreaker_pixel`):** `flutter build apk --debug --dart-define=LOCAL_API_BASE_URL=http://10.0.2.2:8080` concluído; cadastro completo (8 etapas, incluindo PAR-Q de 8 perguntas, questionário esportivo de 5, termos com `/terms`) validado até o Dashboard. Perfil mostrou "Nível inicial: Platina 1"; Amigos mostrou QR e código de amigo. Conduzido por `adb`, sem portal de dispositivo.
- **Bugs achados no teste Android e corrigidos:** (1) a rota `/achievements` não existia, então a tela de Conquistas era inalcançável (agora acessível pelo Perfil e pelo item CONQUISTAS do Dashboard); (2) o card de ranking do Dashboard exibia texto fixo "#1 · Primeira pessoa cadastrada" (agora "SEM PONTUAÇÃO · Registre um treino para entrar no ranking.").
- **API real (127.0.0.1:8080):** fluxo ponta a ponta validado por `test/e2e/api_flow_live_test.dart` (cadastro/login/onboarding com `performance`, treino e rotina com weekdays, checkpoint, amigos, chat direto e em grupo, falhas 401/404/409). Pula sozinho sem API.
- **Não executado:** teste no Chrome real. A extensão claude-in-chrome não estava disponível e o portal do Maestri não digita em campos Flutter web. `flutter test --platform chrome` travou por ambiente (sem saída em 10 min; sem resultado, não é falha de teste).
- **Totais:** `flutter analyze` limpo; 288 testes Flutter (4 ao vivo pulados sem `LIMITBREAKER_LIVE_API=1`); 114 testes do servidor.
- **Usuários de teste deixados no banco local** (não há rota para excluir contas): `teste_a_`, `teste_b_` e `teste_c_` com sufixos `1791658667060` e `1791658678202`; e `teste_android_659577`.

## 2026-10-10 — Exclusão de contas e controle de migrations

- **Implementado no commit `2bddcfa`:** `DELETE /me` com confirmação por senha e `DELETE /admin/users/<id>` para administradores; exclusão transacional dos dados da conta em `server/lib/accounts/account_store.dart`, rotas em `server/lib/http/account_routes.dart` e ações de UI no Perfil e painel administrativo. A migration `database/migrations/202610100006_account_deletion.sql` cria `account_deletions` com apenas data e motivo (`self`/`admin`), sem dados pessoais ou identificador da conta. Testes de exclusão foram incluídos no commit; este registro não executa QA novo.
- **Implementado no commit `2bddcfa`:** `schema_migrations` passa a controlar versão e checksum do arquivo SQL; `server/bin/migrate.dart` oferece `status`, `up` e `verify` por meio de `server/lib/database/migration_runner.dart`. Testes do runner foram incluídos no commit.
- **Operação local informada, fora do commit:** removidas sete contas de teste citadas na entrada de validação QA acima (seis `teste_a_`/`teste_b_`/`teste_c_` dos dois sufixos e `teste_android_659577`). O banco local não foi reconsultado nesta atualização documental.
- **Pendente de decisão do usuário:** nove contas `teste_` com sufixos `1791660073060`, `1791660127426` e `1791660180142`, mais `testemaestro`, `zz_probe1`, `zz_probe3`, `zz_probe5` e `qa_1791572099671`. Backups e logs do PostgreSQL fora do banco ativo não foram tratados. Aplicação da migration `202610100006` em outros ambientes também não foi verificada.
- **Proposto/provisório:** ADR-019 registra a fórmula de Ranking oficial calculado no servidor, incluindo bônus de pontos das conquistas oficiais; não equivale à implementação concluída.

## 2026-10-10 — Regra de carga total

- **Regra decidida pelo usuário; implementação EM ANDAMENTO:** `loadKg` é sempre a carga total movimentada (ambos os lados + barra quando houver; 30 + 30 + 20 = 80 kg) em registro, edição, rotinas, histórico, volume (`repetições × carga`), conquistas e ranking; texto/rótulo de ajuda só será marcado implementado após conclusão pelo Baki (`docs/domain-rules.md`).

## 2026-10-10 — Login com Google e Termos 0.3

- **Decisão do usuário:** login com Google entrou no escopo; ADR-013 revisada. O servidor já contém `POST /auth/google`, validação do ID token com chaves públicas do Google, vínculo/criação de conta e sessão local, sem segredo de cliente (`server/lib/http/google_auth_routes.dart`, `server/lib/auth/google_token_verifier.dart`, `server/lib/auth/google_account_store.dart`). O cliente Flutter está em andamento com Baki; não foi marcado como implementado.
- **Documentação:** backlog atualizado; Termos 0.3 sincronizados em `docs/legal/TERMOS_DE_USO.md` e `assets/legal/termos_de_uso.md`, com dados do Google e regra de senha local. **Pendente para Baki:** atualizar `termsVersion` de `0.2` para `0.3` em `lib/features/legal/presentation/terms_screen.dart`, pois essa constante registra a versão aceita no onboarding.
- **Pendente para publicação:** tela de consentimento fora do modo Teste, SHA-1 de release e política de privacidade pública. Os escopos `openid`, `email` e `profile` não exigem verificação de escopos sensíveis; Supabase e sincronização remota seguem adiados. Esta entrada documenta o estado do código; não executou teste novo do fluxo Google.

## 2026-10-10 — Correções de UX/design: reavaliação documental da equipe

- **Implementado no código:** Dashboard com métricas derivadas da API, evolução semanal e saudação por horário; pares de contraste de UI ≥ 3:1 e texto sobre dourado ≥ 4,5:1 calculados; tema com controles de 48–54 dp para a meta de 44 px lógicos; splash semântico com retomada de sessão; `StateCard` em Dashboard/Ranking/Treinos; login com Enter, autofill e erro persistente. Rótulos **MEU RANKING**, **PERFIL E ATRIBUTOS**, **EVOLUÇÃO DOS TREINOS**, **ATIVIDADES LOCAIS**, **INICIAR TREINO LIVRE**; fontes locais ampliadas e ícones semânticos substituem “IMAGEM PENDENTE” (`lib/app/theme/app_theme.dart`, `lib/core/widgets/`, `lib/features/`).
- **Documentação revista:** `docs/design/design-system.md` foi conferido contra tema/widgets, sem reescrita; `docs/BACKLOG.md` e `docs/qa/auditoria-pdf-telas.md` atualizados. Uma seção final de reavaliação da equipe foi adicionada a `docs/qa/avaliacao-2a-avaliacao.md`, preservando notas e seções originais do avaliador.
- **Pendente:** `/workouts/:planId` preservada por origens ativas; `/activities` ainda em memória; Think Aloud com 2–3 usuários reais cabe à equipe. Hanayama cobre foco/ordem de teclado, medição de alvos e testes a 200%; esta revisão de docs não executou teste visual nem alterou código.

## 2026-11-19 — Portfólio de UX e evidências WCAG

- **Verificado:** Lighthouse 13.6.0 no commit `f73a028` e no workspace atual (100/100 em ambos, 0 falhas automáticas e 10 itens manuais), 9 pares de contraste e 59 testes direcionados aprovados. Relatórios e documentação estão em `docs/ux/`.
- **Documentação:** avaliação heurística cruzada com resposta do grupo e teste A/B simplificado em `docs/ux/avaliacao-heuristica-e-teste-ab.md`; os números do A/B permanecem identificados como simulação acadêmica.
- **Entrega em dupla:** PDF único passou a reunir Limit Breaker e PETSKY, cada um com 10 heurísticas, severidade, resposta do grupo e um teste A/B.
- **Portfólio completo da dupla:** nova entrega reúne validação, WCAG, design system, arquitetura da informação, produto, changelog e apresentação dos dois sistemas; gravações e evidências externas permanecem marcadas como pendentes.
- **Simulado/pendente:** card sorting, tree testing, personas e jornada estão marcados como simulações acadêmicas; NVDA real, capturas de daltonismo em tela completa e biblioteca Figma continuam pendentes.
- **Roteiro de apresentação:** foi gerado um PDF curto para demonstrar telas, visual, autenticação, CRUD de checkpoints, integração principal, testes e exclusão de conta; o roteiro preserva a pendência dos fluxos ainda em memória.
