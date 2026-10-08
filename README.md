# Limit Breaker

Aplicativo Flutter para acompanhar evolução física e esportiva com disciplina, clareza e gamificação sóbria.

## Estado atual

O protótipo Android já cobre onboarding persistido pela API PostgreSQL local, cadastro e acesso locais, rotinas de musculação salvas, repetição do último treino e histórico de treinos com filtro/paginação, edição e exclusão lógica recuperável por 60 segundos. Os commits dos blocos A–C estão registrados em `docs/DEVELOPMENT_LOG.md`.

O app usa a API local como fonte dos dados desses fluxos. O PostgreSQL não é acessado diretamente pelo Flutter. Onboarding e sugestões são persistidos/carregados pelo backend local; respostas de saúde são mantidas no backend conforme a implementação atual. O projeto ainda não oferece modo offline: Drift foi adiado por decisão do usuário. Supabase também foi adiado.

## Executar

Requisitos: Flutter/Dart compatíveis com `pubspec.yaml`, Android SDK para Android e PostgreSQL local configurado. No Windows, `flutter.bat` prepara a API local antes de encaminhar `flutter run`.

```bash
flutter pub get
flutter run
```

Configure `server/.env` a partir de `server/.env.example`; veja [docs/LOCAL_DATABASE.md](docs/LOCAL_DATABASE.md). Comandos de referência:

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-pub
flutter test --reporter=compact
flutter build apk --debug
```

O build Android depende de toolchain funcional. O histórico registra uma tentativa Gradle anterior sem conclusão em cinco minutos; valide novamente no ambiente atual.

## Limitações e próximos passos

- Ranking global, amigos, chat e conquistas completas continuam locais, provisórios ou demonstrativos.
- Normalização do Ranking por modalidade, regras para menos de três categorias e conteúdo jurídico/de saúde ainda precisam de decisão de produto.
- Imagens reais de execução, QR real, notificações, OAuth Google e sincronização remota estão pendentes/propostos.
- Sem armazenamento offline ou sincronização; Drift está adiado. Supabase está adiado.
- iOS requer macOS; o fechamento atual é do protótipo Android.

Consulte [backlog](docs/BACKLOG.md), [decisões](docs/DECISIONS.md), [log](docs/DEVELOPMENT_LOG.md) e [estrutura do código](docs/code-structure.md).
