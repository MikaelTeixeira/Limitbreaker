# A4 — bugs do fluxo de onboarding

## S2 — Erro remoto pode expor conteúdo reservado no aviso do onboarding

- **Estado A4b:** corrigido e reverificado em 2026-10-07. `onboarding_screen.dart` agora mostra `Não foi possível salvar. Tente novamente.` para `LocalApiException`, sem incluir a mensagem da exceção. O teste com marcador sintético passou; `flutter test --reporter=compact`: 32/32 testes aprovados. **Parecer QA: LIBERAR; S1: 0, S2: 0 abertos, S3: 0, S4: 0.**
- **Versão/commit:** `0b219ac` (`feat(app): persist onboarding through the local API and load server suggestions`).
- **Aparelho/SO:** teste de widget Flutter, Windows; sem aparelho físico.
- **Passos:**
  1. Abrir `/onboarding` com uma conta existente e preencher as sete etapas com valores sintéticos.
  2. Na gravação, fazer o serviço responder com `LocalApiException` contendo um marcador sintético reservado.
  3. Tocar em **CONCLUIR**.
- **Esperado:** mostrar erro genérico, manter a etapa disponível para nova tentativa e não apresentar o conteúdo da exceção ao usuário.
- **Obtido antes da correção:** o `SnackBar` mostrava integralmente a mensagem da exceção, inclusive o marcador. A etapa permanecia disponível para nova tentativa.
- **Evidência redigida:** `onboarding_flow_test.dart`, caso `erro remoto não exibe marcador reservado ao usuário`; antes da correção, o teste falhava porque encontrava o marcador sintético na mensagem. Após a correção, passou. Nenhum dado real foi usado.
- **Severidade:** S2, possível exposição de detalhe técnico ou conteúdo sensível se a API o incluir no erro.
- **Dono sugerido:** Baki (`lib/features/onboarding/presentation/onboarding_screen.dart`), com Jack consultado sobre o contrato de erros da API.
