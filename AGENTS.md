# Limit Breaker — instruções de agentes

Leia primeiro o cartão da tarefa e os documentos indicados. Este arquivo é o índice operacional; detalhes vivem nos documentos e skills apontados abaixo.

## Regras essenciais

- Preserve a distinção entre **implementado**, **pendente** e **proposto**. Confirme no código antes de declarar algo implementado; plano e arquitetura descrevem também propostas.
- Leia proporcionalmente: use `docs/code-structure.md` para localizar arquivos; abra documentos de domínio apenas quando a tarefa precisar deles. Consulte `graphify-out/` antes de varrer o repositório para perguntas de dependências, se o grafo estiver disponível.
- Siga feature-first e crie camadas somente quando houver conteúdo real. Widgets usam providers Riverpod e não conhecem banco, HTTP ou Supabase.
- Erros devem ser explícitos; não use `catch` silencioso. Mensagens ao usuário não expõem detalhes técnicos nem dados de saúde.
- Não registre respostas de saúde ou localização em logs, erros ou analytics. Segredos e `server/.env` não entram no Git.
- Dependência nova requer ADR curta. `pubspec.yaml` e `pubspec.lock` pertencem a Yujiro; não os altere sem cartão/ADR.
- Não faça commit ou push. O Maestro integra.
- QA (Hanayama) é dono de `test/**` e `integration_test/**`; mudanças ali são solicitadas por cartão.
- Ao concluir, responda em até 300 palavras: mudanças com caminhos, verificação e pendências. Não despeje logs longos.

## Donos de caminhos (plano, seção 9.2)

| Caminho | Dono | Consultados / observação |
|---|---|---|
| `lib/features/*/presentation/**`, `lib/features/*/application/**`, `lib/app/router/**` | Baki | Retsu (visual), Yujiro |
| `lib/app/theme/**`, `lib/core/widgets/**`, `assets/**` | Retsu | Baki pede componentes, Yujiro |
| `lib/features/*/domain/**`, `docs/domain-rules.md`, `docs/ranking-system.md` | Biscuit | Baki, Jack via cartão |
| `lib/shared/models/**`, `lib/shared/repositories/repository_contracts.dart` | Yujiro | Contratos; mudanças via ADR/cartão |
| `lib/shared/data/local/**`, `lib/shared/sync/**`, `database/**`, `supabase/migrations/**` | Pickle | Jack, Baki |
| `lib/shared/data/remote/**`, `server/**`, `supabase/functions/**` | Jack | Pickle, Baki |
| `lib/integrations/**` | Alai | Baki, Jack |
| `test/**`, `integration_test/**` | Hanayama | Todos pedem testes |
| `android/**`, `ios/**`, `.github/**`, `.gitignore`, `flutter.bat` | Katsumi | Alai (permissões), Yujiro |
| `AGENTS.md`, `CLAUDE.md`, `docs/**` (restante), `graphify-out/**`, skills do projeto | Yuichiro | Todos via cartão |
| `docs/SECURITY.md`, `docs/threat-model.md`, `docs/privacidade/**` | Doppo | Todos via cartão |
| `pubspec.yaml`, `pubspec.lock` | Yujiro | Todos via ADR |

## Qualidade

Comandos de referência do README e plano:

```powershell
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-pub
flutter test --reporter=compact
flutter build apk --debug
```

Build Android depende de toolchain funcional. O plano registra o Gradle sem conclusão em cinco minutos e pede revalidação. `flutter analyze --no-pub` separado por pacote é proposta do plano; confira a configuração atual antes de assumir que está pronta.

## Mapa de leitura

- `README.md`: execução, estado declarado e comandos.
- `docs/architecture.md`, `docs/code-structure.md`: arquitetura e localização por arquivo.
- `docs/domain-rules.md`, `docs/ranking-system.md`: domínio e Ranking.
- `docs/BACKLOG.md`: trabalho pendente; `docs/LOCAL_DATABASE.md`: API e banco local.
- `docs/DECISIONS.md`: ADRs, quando disponível; propostas do plano não equivalem a ADR aprovada.
- Skills `limitbreaker-contexto`, `limitbreaker-flutter`, `limitbreaker-backend-dados`, `limitbreaker-dominio-treino`, `limitbreaker-qa`, `limitbreaker-docs`: carregue somente a pertinente.
