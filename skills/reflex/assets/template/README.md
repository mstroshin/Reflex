# Starter

Приложение на архитектуре Reflex: одно ядро на Swift и родной интерфейс на каждой платформе. Ядро описывает экраны, действия, навигацию и зависимости, а хосты только показывают его состояние и передают ему ввод пользователя. Тот же сценарий проходит headless CLI без интерфейса, а отладочные сборки приложений отвечают на те же запросы интроспекции через локальный сокет.

Сейчас в приложении стартовый сценарий из двух экранов: список заметок с полем для новой заметки (`notes`) и экран заметки с удалением (`note`). Заметки хранятся локально: в JSON-файле, а в браузере в `localStorage`.

| Слой | Где |
| --- | --- |
| Core: экраны, действия, навигация, контракты зависимостей | `core/Sources/AppCore` |
| Интроспекция | `core/Sources/AppIntrospection`, `core/Sources/IntrospectionKit`, `core/Sources/ReflexJSON` |
| Хранилище в файле | `core/Sources/AppStorage` |
| Headless CLI | `core/Sources/ReflexCLI` |
| Сценарные тесты | `tests` |

| Платформа | Интерфейс | Каталог | Debug-порт |
| --- | --- | --- | --- |
<!-- reflex:if ios -->
| iOS 26+ | UIKit | `apple/iOS` | `7331` |
<!-- reflex:end -->
<!-- reflex:if android -->
| Android | Jetpack Compose, ядро через swift-java | `android` | `7332` |
<!-- reflex:end -->
<!-- reflex:if macos -->
| macOS 26+ | AppKit | `apple/macOS` | `7333` |
<!-- reflex:end -->
<!-- reflex:if web -->
| Web | ElementaryUI, Embedded Swift в Wasm | `web` | `7334` через `tools/web_host.py` |
<!-- reflex:end -->
<!-- reflex:if linux -->
| Linux | GTK 4 через SwiftCrossUI | `desktop` | `7335` |
<!-- reflex:end -->
<!-- reflex:if windows -->
| Windows | WinUI 3 через SwiftCrossUI | `desktop` | `7336` |
<!-- reflex:end -->

Архитектура, контракты и правила описаны в навыке Reflex: `references/architecture.md` в репозитории Reflex. Агентам: `AGENTS.md`.

## Как устроено

Каждый экран — ViewModel в `AppCore` с публичным `state` только для чтения, типизированными действиями `Action` и одним входом `send(action:)`. Все изменения состояния проходят через приватный `update`: и действия экрана, и результаты работы зависимостей. Хранилище, сеть и другие внешние сервисы Core получает через протоколы в `AppDependencies`, а хосты передают реализации.

Навигацией владеет `AppNavigator`: корневой экран `notes` и стек маршрутов `stack` над ним. Хост показывает ровно этот стек и сообщает о системном жесте «назад» действием `goBack`. После удаления заметки экран закрывает сам Core.

Интроспекция находит активный экран: вершину стека или `notes`. Ответ содержит имя экрана, его состояние и доступные действия: сначала действия экрана, затем действия, которые ему явно передал навигатор (`goBack`, пока стек не пуст).

## Настройки Swift

Ядро и все хосты собираются последним Swift из установленного Xcode в языковом режиме Swift 6 с `SWIFT_STRICT_CONCURRENCY = complete`. Включены `NonisolatedNonsendingByDefault` и `InferIsolatedConformances`, предупреждения считаются ошибками. Настройки нельзя ослаблять ни в одной цели: ограничения библиотек решаются в коде.
<!-- reflex:if android -->

Для Android нужен тулчейн с swift.org той же версии, что в Xcode, и Swift SDK for Android: SDK работает только с этим тулчейном.
<!-- reflex:end -->
<!-- reflex:if web -->

Для Web нужен тулчейн с swift.org той же версии, что в Xcode, и Swift SDK для Wasm: SDK работает только с этим тулчейном.
<!-- reflex:end -->

## Проверка поведения

В `tests/expected` лежат ожидаемые ответы для каждого шага сценариев из `tests/test_behavior.py`. Тест сначала проверяет сами ожидаемые ответы, затем проводит каждый выбранный хост через те же шаги и сравнивает каждый ответ целиком. Хосты выбирает переменная `REFLEX_HOSTS` через запятую: `cli` по умолчанию, любые хосты из `LIVE_PORTS` в `tools/reflex.py` или `local` — CLI и все хосты, которые запускаются на Mac. CLI проверяется, только если он есть в списке. Перед каждым сценарием приложение перезапускается с отладочными параметрами: открыть сокет, вернуть исходные заметки, отклонить следующие N сохранений.

```sh
swift build --package-path core
swift test --package-path core
python3 -m unittest tests.test_behavior -v
```

На macOS headless-процесс работает под Seatbelt: при любой сетевой операции он завершается.
<!-- reflex:if windows -->
На Linux и Windows в CI Seatbelt нет, и тест запускается с `REFLEX_UNSANDBOXED=1`.
<!-- reflex:end -->
<!-- reflex:unless windows -->
На Linux в CI Seatbelt нет, и тест запускается с `REFLEX_UNSANDBOXED=1`.
<!-- reflex:end -->

После изменения поведения перепишите ожидаемые ответы из CLI и просмотрите разницу. Проверки в `ExpectedReplies` выполняются и для новых файлов.

```sh
REFLEX_UPDATE_EXPECTED=1 python3 -m unittest tests.test_behavior
git diff tests/expected
```

Чтобы пройти сценарий вручную, запустите `tools/reflex.py cli`. Каждая строка запроса получает одну строку ответа, состояние сохраняется до конца сеанса.

```sh
tools/reflex.py cli <<'JSON'
{"command":"ls"}
{"command":"run","action":"setDraft","input":{"text":"Buy milk"}}
{"command":"run","action":"add"}
{"command":"run","action":"openNote","input":{"id":"3"}}
{"command":"run","action":"delete"}
JSON
```

Ошибка запроса возвращает `ok: false` и `error.code`: `invalid_request`, `unknown_action` или `invalid_input`. Ошибки предметной области, например неудачное сохранение, видны в `screen.state.error`, а запрос получает `ok: true`.

Перед отчётом сценарии проходят одним запуском на CLI и всех хостах, которые поднимаются на этом Mac:

```sh
REFLEX_HOSTS=local python3 -m unittest tests.test_behavior
```
<!-- reflex:if ios -->

Если загружено несколько симуляторов, добавьте `REFLEX_SIMULATOR=<UDID>`.
<!-- reflex:end -->

## Приложения

Debug-сборки принимают отладочные параметры и открывают сокет интроспекции на `127.0.0.1`. Сокет принимает один запрос на соединение и отвечает на главном потоке, поэтому действие из `run` сразу видно на экране. В Release-сборках сокета и параметров нет.

Параметры запуска: `--reflex-debug` открывает сокет, `--reflex-reset` возвращает исходные заметки, `--reflex-save-failures N` отклоняет следующие N сохранений.
<!-- reflex:if android -->
На Android это extras интента `reflex_debug`, `reflex_reset` и `reflex_save_failures`.
<!-- reflex:end -->
<!-- reflex:if web -->
В Web это параметры адреса: `?reflex-debug&reflex-reset&reflex-save-failures=N`.
<!-- reflex:end -->

```sh
tools/reflex.py <хост> ls
tools/reflex.py <хост> run openNote '{"id":"1"}'
```
<!-- reflex:if ios macos -->

### Xcode-проект

Проект `apple/Starter.xcodeproj` собирается из `apple/project.yml` командой `xcodegen` (запустите её в `apple` после изменения `project.yml` или добавления файлов).
<!-- reflex:if ios -->

#### iOS

Схема `Starter-iOS` — приложение на современном UIKit для iOS 26: список на `UICollectionView` с compositional layout и diffable data source, кнопки на `UIButton.Configuration` со стеклом, поле новой заметки на Liquid Glass над клавиатурой. Экраны обновляются в `updateProperties()`, где UIKit сам отслеживает `@Observable`. Клавиатура скрывается по нажатию на фон и при прокрутке списка.

```sh
xcrun simctl create "Starter iPhone 17" "iPhone 17"     # печатает UDID
xcrun simctl boot <UDID>
xcodebuild -project apple/Starter.xcodeproj -scheme Starter-iOS -destination 'platform=iOS Simulator,id=<UDID>' -derivedDataPath apple/build build
xcrun simctl install <UDID> apple/build/Build/Products/Debug-iphonesimulator/Starter.app
REFLEX_SIMULATOR=<UDID> REFLEX_HOSTS=ios python3 -m unittest tests.test_behavior
```

Симулятор использует сеть Mac, поэтому порт `7331` доступен напрямую. Отдельный симулятор не путается с другими загруженными, а `REFLEX_SIMULATOR` указывает тестам на него. Тесты на iPhone владельца не запускаются; после изменений iOS-приложения на подключённый iPhone ставится Release-сборка:

```sh
xcodebuild -project apple/Starter.xcodeproj -scheme Starter-iOS -configuration Release -destination 'generic/platform=iOS' -derivedDataPath apple/build -allowProvisioningUpdates build
xcrun devicectl list devices
xcrun devicectl device install app --device <UDID> apple/build/Build/Products/Release-iphoneos/Starter.app
```
<!-- reflex:end -->
<!-- reflex:if macos -->

#### macOS

Схема `Starter-macOS` — приложение на AppKit для macOS 26: `NSSplitViewController`, заметки в боковой панели на `NSTableView` с diffable data source, заметка в основной панели, стеклянные кнопки.

```sh
xcodebuild -project apple/Starter.xcodeproj -scheme Starter-macOS -derivedDataPath apple/build build
REFLEX_HOSTS=macos python3 -m unittest tests.test_behavior
```
<!-- reflex:end -->
<!-- reflex:end -->
<!-- reflex:if android -->

### Android

`android/bridge` одновременно пакет Swift и Android-библиотека. Плагин jextract из swift-java в режиме JNI генерирует Java-классы для `AppSession`, а Gradle собирает разделяемые библиотеки Swift SDK for Android и кладёт их в APK вместе с рантаймом Swift. Compose читает состояние экранов из Swift после каждого действия. Ядро изолировано в главном акторе, поэтому Kotlin вызывает его только на главном потоке. Клавиатура скрывается по нажатию на фон и при прокрутке списка.

Нужны тулчейн и Swift SDK for Android с swift.org, NDK r30, JDK 17 и Android SDK 36. Один раз подключите NDK к SDK и опубликуйте SwiftKitCore в локальный Maven (для этого нужен JDK 25):

```sh
cd ~/Library/org.swift.swiftpm/swift-sdks/swift-6.4.2-RELEASE_android.artifactbundle/swift-android
ANDROID_NDK_HOME=~/Library/Android/sdk/ndk/30.0.16248370 ./scripts/setup-android-sdk.sh
cd -
swift package --package-path android/bridge resolve
JAVA_HOME=/path/to/jdk-25 android/bridge/.build/checkouts/swift-java/gradlew \
  --project-dir android/bridge/.build/checkouts/swift-java :SwiftKitCore:publishToMavenLocal
```

```sh
JAVA_HOME=/path/to/jdk-17 ANDROID_HOME=~/Library/Android/sdk ./android/gradlew -p android :app:assembleDebug
~/Library/Android/sdk/platform-tools/adb install -r android/app/build/outputs/apk/debug/app-debug.apk
REFLEX_HOSTS=android python3 -m unittest tests.test_behavior
```

По умолчанию собирается ABI `arm64-v8a`. Другие ABI задаёт `-Preflex.abis=arm64-v8a,x86_64`, путь к тулчейну — `-Preflex.swift`, путь к SDK — `-Preflex.swiftSdk`.
<!-- reflex:end -->
<!-- reflex:if web -->

### Web

Весь интерфейс написан на Swift с ElementaryUI и собирается Swift SDK для Embedded Wasm. TypeScript только запускает модуль, скрывает клавиатуру по нажатию на фон и при прокрутке, нажимает кнопку «назад» по Esc, а в Debug-сборке передаёт запросы интроспекции. Страница не может слушать сокет, поэтому `tools/web_host.py` раздаёт Debug-сборку на `http://127.0.0.1:8734/?reflex-debug` и передаёт ей запросы с порта `7334`. Тест открывает страницу в headless Chromium через Playwright. Первая сборка идёт 10–15 минут: SwiftPM собирает swift-syntax для макросов ElementaryUI.

```sh
cd web && npm install && npx playwright install chromium
PATH=~/Library/Developer/Toolchains/swift-6.4.2-RELEASE.xctoolchain/usr/bin:$PATH npm run build:debug
cd .. && REFLEX_HOSTS=web python3 -m unittest tests.test_behavior
```

`npm run build` собирает Release в `web/dist`.
<!-- reflex:end -->
<!-- reflex:if linux windows -->

<!-- reflex:if linux -->
<!-- reflex:if windows -->
### Linux и Windows

`desktop` — один код интерфейса на SwiftCrossUI: GTK 4 на Linux и WinUI 3 на Windows.
<!-- reflex:end -->
<!-- reflex:unless windows -->
### Linux

`desktop` — интерфейс на SwiftCrossUI с GTK 4.
<!-- reflex:end -->
<!-- reflex:end -->
<!-- reflex:unless linux -->
### Windows

`desktop` — интерфейс на SwiftCrossUI с WinUI 3.
<!-- reflex:end -->
Бэкенд задаётся явно, потому что SwiftPM 6.4 собирает зависимости `DefaultBackend` для всех платформ сразу.
<!-- reflex:if linux -->
На macOS тот же код запускается с GTK из Homebrew и слушает порт `7335`, как Linux.

```sh
brew install gtk4
SCUI_DEFAULT_BACKEND=GtkBackend swift build --package-path desktop
REFLEX_HOSTS=linux python3 -m unittest tests.test_behavior
```
<!-- reflex:end -->
<!-- reflex:if windows -->

На Windows нужны Swift для Windows той же версии и Windows App Runtime 1.5:

```powershell
$env:SCUI_DEFAULT_BACKEND = "WinUIBackend"
swift build --package-path desktop
$env:REFLEX_HOSTS = "windows"; $env:REFLEX_UNSANDBOXED = "1"; python -m unittest tests.test_behavior
```
<!-- reflex:end -->
<!-- reflex:end -->

## CI

`.github/workflows/ci.yml` на `ubuntu-latest` собирает и тестирует ядро и проходит сценарии через CLI.
<!-- reflex:if linux -->
Там же собирается GTK-хост, сценарии проходят через живое приложение на виртуальном дисплее, а снимки экрана сохраняются как артефакты.
<!-- reflex:end -->
<!-- reflex:if windows -->
Задача на `windows-latest` делает то же для WinUI-хоста.
<!-- reflex:end -->
<!-- reflex:if ios macos android web -->
Остальные платформы проверяются локально на Mac.
<!-- reflex:end -->
macOS-раннеры не используются: минуты CI на приватных репозиториях ограничены. Изменения только в Markdown и `docs` CI не запускают.
