# Protótipo Android — diagnóstico e preparação

## Diagnóstico desta máquina (2026-10-07)

`flutter doctor -v` identifica Flutter stable 3.47.2 em `C:\tools\flutter` (Dart 3.13.2) e Windows 11. O Android toolchain falha com “Unable to locate Android SDK”; não há `ANDROID_HOME`/`ANDROID_SDK_ROOT`, `adb`, SDK em `C:\Android\Sdk` ou `%LOCALAPPDATA%\Android\Sdk`, nem Android Studio/JBR nos caminhos padrão. Só aparecem Windows, Chrome e Edge como dispositivos. Portanto cmdline-tools, platform-tools, platform SDK, licenças, emulador/AVD e JDK não foram confirmados; primeiro instale o Android Studio e deixe o Setup Wizard instalar/configurar esses componentes. Flutter pode usar o JDK empacotado pelo Android Studio; não há JDK standalone detectável no PATH.

`flutter build apk --debug` foi tentado (limite solicitado: 10 minutos), terminou em cerca de 10 segundos antes de invocar Gradle: `[!] No Android SDK found. Try setting the ANDROID_HOME environment variable.` Nenhum APK foi produzido. Depois de instalar, `flutter doctor --android-licenses` aceita as licenças interativamente; confirme `flutter doctor -v`, `flutter devices` e só então repita `flutter build apk --debug`.

Há um aviso separado de PATH: `flutter` resolve primeiro para o wrapper versionado `flutter.bat`, e `dart` para `C:\tools\dart-sdk`; o SDK Flutter detectado recomenda pôr `C:\tools\flutter\bin` antes deles. O doctor também aponta componentes C++ ausentes para build Windows desktop, sem relação com Android.

## Configuração Android existente

- `android/app/build.gradle.kts` usa `compileSdk`, `minSdk`, `targetSdk` e NDK fornecidos pelo Flutter; Java e Kotlin estão configurados para JVM 17. O build `release` ainda usa assinatura debug, portanto não é configuração de publicação.
- `INTERNET` está nos manifests de `android/app/src/debug/AndroidManifest.xml` e `android/app/src/profile/AndroidManifest.xml`; não está no manifest `main`, então o merge dá acesso à rede em debug/profile, não em release.
- `usesCleartextTraffic` não está declarado em main/debug/profile nem em Gradle. Como a API usa HTTP sem TLS, o uso em Android debug precisa ser validado após instalar SDK; para restringir tráfego claro ao debug, a configuração de manifesto precisa ser adicionada ao source set debug (e não ao main). Isso ainda não foi implementado.

## API local e conectividade

`lib/shared/data/local_api.dart` lê `LOCAL_API_BASE_URL`; o padrão é `http://127.0.0.1:8080`. Emulador Android deve usar o host da máquina via `http://10.0.2.2:8080`, conforme `docs/LOCAL_DATABASE.md`:

```powershell
flutter run --dart-define=LOCAL_API_BASE_URL=http://10.0.2.2:8080
```

No aparelho físico, use `http://<IP-LAN-do-PC>:8080` e passe essa URL no mesmo define. Porém a API em `server/bin/server.dart` faz bind em `InternetAddress.loopbackIPv4` (127.0.0.1), e `server/start_local_api.ps1` verifica saúde nesse loopback. Logo, nem o aparelho físico nem o emulador conseguem alcançar o servidor por 10.0.2.2/IP LAN enquanto ele estiver limitado ao loopback. Além disso, `flutter.bat` apenas inicia/verifica a API e encaminha o Flutter: não escolhe URL Android nem abre o bind para a rede. Para celular físico, será necessário decidir e implementar bind LAN (0.0.0.0 ou IP da interface), regra de firewall para TCP 8080 e URL LAN; só em rede confiável. Para emulador, 10.0.2.2 requer que o servidor aceite conexão não-loopback também.

## Passos reproduzíveis / decisões pendentes

1. Instalar Android Studio (versão estável atual) e, pelo Setup Wizard/SDK Manager, instalar Android SDK Platform (a plataforma compatível indicada pelo Flutter), Android SDK Platform-Tools, Android SDK Command-line Tools (latest), Android Emulator e uma imagem de sistema x86_64 para criar/iniciar um AVD. Manter o JDK bundled do Android Studio (17 ou compatível com Gradle/AGP do projeto).
2. Definir `ANDROID_HOME` para a pasta real do SDK e adicionar `platform-tools` ao PATH; configurar Flutter se necessário com `flutter config --android-sdk <caminho>`. Abrir terminal novo.
3. Rodar `flutter doctor --android-licenses`, aceitar licenças, depois `flutter doctor -v` e `flutter devices`. Criar/iniciar AVD no Device Manager ou habilitar depuração USB e autorizar o PC no celular.
4. Decidir alvo: emulador (`10.0.2.2`) ou aparelho físico (IP LAN, bind da API e firewall ainda precisam de alteração). HTTP local também requer configuração cleartext em debug; hoje não existe `usesCleartextTraffic`.
5. Com API/PostgreSQL local operantes, executar `flutter run --dart-define=LOCAL_API_BASE_URL=http://10.0.2.2:8080` no emulador (ou trocar pelo IP LAN quando o servidor suportar) e `flutter build apk --debug`. O APK esperado fica em `build/app/outputs/flutter-apk/app-debug.apk`.

Não foram instalados componentes nem alterados Gradle, manifests, API ou código de produto. A permissão de rede está configurada para debug/profile; conectividade HTTP Android e build permanecem pendentes de SDK e das mudanças de bind/cleartext acima.

## Estado validado (2026-10-08)

Ambiente instalado e **app rodando no emulador** `limitbreaker_pixel` (Pixel 7, Android 35, x86_64):

- Android Studio (JDK embutido em `C:\Program Files\Android\Android Studio\jbr`), SDK em `C:\Android\Sdk` com plataformas 35, 36 e 37.0, build-tools 35.0.1/36.0.0, platform-tools, emulador e licenças. `ANDROID_HOME`, `ANDROID_SDK_ROOT` e `JAVA_HOME` definidos para o usuário; `flutter config --android-sdk` e `--jdk-dir` apontam para eles.
- `flutter_secure_storage` 11 exige `compileSdk 37`: `android/app/build.gradle.kts` usa `compileSdk = 37`. O SDK instala a plataforma como `android-37.0`, mas o plugin procura `android-37`; foi criado um link de diretório: `mklink /J C:\Android\Sdk\platformsndroid-37 C:\Android\Sdk\platformsndroid-37.0`. Recrie-o se reinstalar o SDK.
- `android/gradle.properties` limita o Gradle a 3 GB de heap (era 8 GB, que esgotou a memória de uma máquina de 15 GB com o emulador aberto).
- HTTP sem TLS liberado apenas em `android/app/src/debug/AndroidManifest.xml`.

Como rodar:

```powershell
emulator -avd limitbreaker_pixel
powershell -File server\start_local_api.ps1
flutter run -d emulator-5554 --dart-define=LOCAL_API_BASE_URL=http://10.0.2.2:8080
```

`10.0.2.2` é o `127.0.0.1` do PC visto pelo emulador, então a API continua só em loopback.

Verificado no emulador: abertura, login contra a API, carga do perfil e abertura do onboarding quando `GET /me/onboarding` devolve 404. Não verificado no aparelho: onboarding completo, rotinas e histórico (cobertos por testes automatizados, não por teste manual). Celular físico continua exigindo a API fora de loopback e liberação no firewall.

## Validação de cadastro no Android (2026-10-10)

- `flutter build apk --debug --dart-define=LOCAL_API_BASE_URL=http://10.0.2.2:8080` gerou `build/app/outputs/flutter-apk/app-debug.apk` (cerca de 112 s). Sem o define, o app usa `127.0.0.1`, inalcançável no emulador.
- No `limitbreaker_pixel`, o cadastro completo (8 etapas, com termos abrindo `/terms`) chegou ao Dashboard. Perfil exibiu o nível inicial (Platina 1) e Amigos exibiu QR e código de amigo. Teste manual por `adb`.
- Bugs achados e já corrigidos: rota `/achievements` ausente (tela inalcançável) e texto fixo do card de ranking do Dashboard.
- Pendente/não verificado: Conquistas no Android após a correção, rotinas e histórico no aparelho, aparelho físico. Teste no Chrome real não foi feito (extensão indisponível; `flutter test --platform chrome` travou por ambiente).
- Usuário de teste deixado no banco local: `teste_android_659577` (sem rota para excluir contas).
