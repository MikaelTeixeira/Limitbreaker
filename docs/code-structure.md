# Estrutura do código

Este projeto usa uma organização simples por responsabilidade. A ideia é que o nome do arquivo já indique onde procurar cada assunto, sem exigir uma arquitetura grande demais para a fase atual.

## Entrada do aplicativo

- `lib/main.dart`: inicia o Flutter, prepara o Riverpod e carrega o aplicativo principal.
- `lib/app/app.dart`: configura o `MaterialApp`, o tema visual e o roteador.
- `lib/app/router/app_router.dart`: concentra as rotas de navegação, como login, onboarding, início, ranking, amigos, perfil, treinos e admin.
- `lib/app/theme/app_theme.dart`: define cores, fontes, botões, cards, campos e o tema escuro do app.

## Modelos compartilhados

- `lib/shared/models/models.dart`: arquivo índice. Ele só exporta os modelos menores para manter imports simples.
- `lib/shared/models/user_profile.dart`: dados principais do usuário, como e-mail, nome, idade, altura e peso.
- `lib/shared/models/sport_models.dart`: objetivos e modalidades esportivas do onboarding.
- `lib/shared/models/health_models.dart`: respostas de saúde, declarações, perfil de treino e consentimento.
- `lib/shared/models/workout_models.dart`: planos, exercícios, séries e sessões de treino.
- `lib/shared/models/activity_models.dart`: atividades esportivas, categorias, atributos de radar e recordes pessoais.
- `lib/shared/models/ranking_models.dart`: estruturas históricas e visuais relacionadas ao ranking.
- `lib/shared/models/achievement_models.dart`: conquistas e progresso de conquistas.
- `lib/shared/models/social_models.dart`: amigos, convites, conversas e mensagens.

## Dados e estado

- `lib/shared/data/local_api.dart`: cliente HTTP da API local. Faz login, cadastro, leitura/edição de perfil, onboarding, sugestões, chamadas administrativas e criação/listagem de treinos autenticados.
- `lib/shared/repositories/repositories.dart`: arquivo índice que mantém os imports das telas curtos.
- `lib/shared/repositories/local_onboarding_repository.dart`: salva localmente se o onboarding já foi concluído.
- `lib/shared/repositories/local_demo_repository.dart`: implementação temporária em memória para telas que ainda não usam backend completo.
- `lib/shared/repositories/app_repository_providers.dart`: providers Riverpod que conectam telas aos repositórios e à API local.

## Regras de domínio

- `lib/features/onboarding/domain/training_profile_calculator.dart`: calcula o perfil de treino a partir das respostas de saúde e rotina.
- `lib/features/activities/domain/personal_record_calculator.dart`: deriva recordes determinísticos das atividades persistidas.
- `lib/features/ranking/domain/ranking_calculator.dart`: normaliza categorias, ordena as três maiores e aplica os pesos 75%, 15% e 10%.
- `lib/features/exercises/data/exercise_catalog.dart`: catálogo provisório de exercícios e opções de atividades.

## Telas

- `lib/features/auth/presentation/access_screens.dart`: telas de login e acesso.
- `lib/features/onboarding/presentation/onboarding_screen.dart`: fluxo de cadastro inicial e perguntas do onboarding.
- `lib/features/dashboard/presentation/dashboard_screen.dart`: tela inicial com resumo de progresso.
- `lib/features/ranking/presentation/ranking_screen.dart`: tela de pontuação e estágio do ranking.
- `lib/features/friends/presentation/friends_screen.dart`: tela social de amigos e convites.
- `lib/features/profile/presentation/profile_screen.dart`: exibe os dados autenticados e permite editar nome, idade, altura e peso.
- `lib/features/workouts/presentation/workouts_screens.dart`: listagem e sessão de treinos.
- `lib/features/workouts/presentation/workout_registration_screen.dart`: registro manual de treinos e atividades.
- `lib/features/workouts/presentation/workout_detail_screen.dart`: detalhe persistido e exclusão confirmada de um treino do perfil autenticado.
- `lib/features/workouts/presentation/suggested_workout_screen.dart`: solicita à API uma rotina predefinida para a modalidade escolhida e apresenta a sugestão persistida.
- `lib/features/activities/presentation/activities_screen.dart`: histórico de atividades esportivas.
- `lib/features/exercises/presentation/exercises_screen.dart`: catálogo de exercícios.
- `lib/features/achievements/presentation/achievements_screen.dart`: conquistas.
- `lib/features/admin/presentation/admin_screen.dart`: administração de usuários, exercícios e eventos.

## Backend local

- `server/bin/server.dart`: API Dart local. Recebe `DATABASE_URL`, autentica usuários e acessa o PostgreSQL.
- `server/bin/initialize_database.dart`: comando para criar o banco local e aplicar migrações pendentes sem iniciar a API.
- `server/bin/seed_admin.dart`: comando que cria ou promove a conta administrativa configurada no ambiente local.
- `server/lib/http/cors.dart`: concentra os cabeçalhos CORS usados pela API, inclusive as operações administrativas `PATCH` e `DELETE`.
- `server/lib/database/admin_seed.dart`: valida a configuração de bootstrap e grava a conta administrativa com senha em hash BCrypt.
- `server/lib/database/local_database_initializer.dart`: camada de persistência que verifica a existência do banco, o cria quando necessário e controla as migrações aplicadas.
- `server/start_local_api.ps1`: prepara as dependências, aplica o seed opcional e inicia a API no Windows.
- `flutter.bat`: wrapper Windows versionado que encaminha o comando Flutter somente depois de a API local estar disponível.
- `database/migrations/`: migrações do PostgreSQL local usado no desenvolvimento.
- `supabase/migrations/`: migrações separadas para uma futura integração Supabase.

## Arquivos adicionados nos blocos A–C

- `lib/features/onboarding/application/onboarding_service.dart` e `onboarding_submission.dart`: envio e coordenação do onboarding com API local.
- `lib/features/workouts/application/routine_providers.dart`: providers das operações de rotinas e treinos.
- `lib/features/workouts/application/history_provider.dart`: estado de carregamento, paginação, edição e exclusão/restauração do histórico.
- `lib/features/workouts/presentation/routine_home_section.dart`: rotinas salvas e ações de repetição/remoção.
- `lib/features/workouts/presentation/workout_history_screen.dart` e `workout_history_edit.dart`: listagem e edição do histórico.
- `lib/shared/data/local_api.dart`: chamadas HTTP para onboarding, sugestões, rotinas, último treino e histórico.
- `server/lib/http/onboarding_routes.dart`, `server/lib/onboarding/{onboarding_data,onboarding_store,onboarding_validator,workout_catalog}.dart`: endpoints, validação, persistência e catálogo local do onboarding/sugestões.
- `server/lib/http/routine_routes.dart`, `server/lib/routines/{exercise_parser,routine_store}.dart`: API e persistência de rotinas/último treino.
- `server/lib/http/workout_routes.dart`, `server/lib/workouts/workout_store.dart`: criação, histórico paginado, PATCH parcial, exclusão lógica e restauração de treinos.
- `server/bin/server.dart`: composição das rotas da API local.
- `database/migrations/202608170004_onboarding_persistence.sql`, `202608170005_saved_routines.sql`, `202608170006_workout_exercise_position.sql`, `202608170007_workout_history_edit.sql`: esquema necessário para os fluxos descritos.

Os arquivos `server/test/**` e `test/**` cobrem esses fluxos, mas pertencem à trilha de QA. Veja `docs/DEVELOPMENT_LOG.md` para commits e estado dos blocos.
