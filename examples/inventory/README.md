# Пример: инвентаризация

Эталонный пример архитектуры Reflex. Новые приложения создаёт генератор из [навыка Reflex](../../skills/reflex/SKILL.md), а этот пример показывает те же контракты на более длинном сценарии. Команды ниже запускаются из `examples/inventory`.

Одно ядро на Swift и нативный интерфейс на каждой платформе реализуют один сценарий инвентаризации: список товаров, карточка товара, изменение остатка, сохранение, ошибка сохранения с повтором и возврат к списку. Приложения хранят данные локально: в JSON-файле, а в браузере в `localStorage`. Headless-процесс получает данные из фикстуры и держит изменения в памяти до конца сеанса. [Архитектура Reflex от Shopify](https://shopify.engineering/reflex)

| Слой | Где |
| --- | --- |
| Core | `core/Sources/InventoryCore` |
| Интроспекция | `core/Sources/IntrospectionKit`, `core/Sources/InventoryIntrospection`, `core/Sources/ReflexJSON` |
| Хранилище в файле | `core/Sources/InventoryStorage` |
| Headless CLI | `core/Sources/ReflexCLI` |

| Платформа | Интерфейс | Каталог | Debug-порт |
| --- | --- | --- | --- |
| iOS 26+ | UIKit | `apple/iOS` | `7331` |
| Android | Jetpack Compose, ядро через swift-java | `android` | `7332` |
| macOS 26+ | AppKit | `apple/macOS` | `7333` |
| Web | ElementaryUI, Embedded Swift в Wasm | `web` | `7334` через `tools/web_host.py` |
| Linux | GTK 4 через SwiftCrossUI | `desktop` | `7335` |
| Windows | WinUI 3 через SwiftCrossUI | `desktop` | `7336` |

Каждый экран читает `state` и отправляет типизированные действия через `send`. ViewModel применяет действия и результаты работы хранилища в `update`. Навигацией владеет Core: хост показывает тот экран, который открыт в `InventoryNavigator`, и сообщает ему о системном жесте «назад» действием `goBack`. Интроспекция находит активный экран в дереве, возвращает его состояние и доступные действия. Навигатор явно передаёт экрану действие `goBack`.

Снимки экранов всех платформ лежат в `docs/screenshots`. Снимки Linux и Windows сделаны в CI, каждый запуск сохраняет новые как артефакты.

## Настройки Swift

Ядро и все хосты собираются последним Swift из установленного Xcode (6.4.2) в режиме языка Swift 6 со строгой проверкой конкурентности. Включены `NonisolatedNonsendingByDefault` и `InferIsolatedConformances`, предупреждения считаются ошибками. Для Wasm и Android нужен тулчейн с swift.org той же версии: SDK для этих платформ работают только с ним.

Ни одной цели не пришлось ослаблять настройки. Ограничения библиотек решены в коде:

- **Embedded Swift (Web).** Нет `weak`, key paths, Foundation, `Codable` и Observation. Ядро проверяет `hasFeature(Embedded)` в двух местах: обратные вызовы навигатора держат владельца сильной ссылкой, а `Codable` у `Product` есть только вне Embedded. JSON интроспекции разбирает и пишет собственный `ReflexJSON`, без Foundation.
- **ElementaryUI.** Представления не изолированы, а `MainActor.assumeIsolated` в Embedded Wasm завершает процесс. Поэтому `InventoryHost` в `web/Sources/ReflexWeb/InventoryHost.swift` проходит в главный актор через `onMainActor`. Это единственное небезопасное место: у wasip1 один поток, и весь код страницы работает на нём.
- **SwiftCrossUI.** Он отслеживает свои `ObservableObject`, а не стандартный `Observation`, поэтому `DesktopHost` копирует состояние экранов в `@Published` после каждого действия. SwiftPM 6.4 собирает зависимости `DefaultBackend` для всех платформ сразу, поэтому бэкенд задаётся явно: `SCUI_DEFAULT_BACKEND=GtkBackend` или `WinUIBackend`.
- **swift-java.** Сгенерированные jextract обёртки собираются с теми же строгими настройками. Экспортируемый класс не может называться как модуль: jextract называет так класс самого модуля. Поэтому класс ядра называется `InventorySession`.

## Почему эти библиотеки

**Web: ElementaryUI на Embedded Swift**, а не JavaScriptKit с интерфейсом на TypeScript. Весь интерфейс написан на Swift в декларативном стиле, а TypeScript только запускает модуль и в Debug-сборке передаёт запросы интроспекции. Embedded Swift даёт маленький бандл:

| Сборка | Файл | Без сжатия, байт | brotli -q 11, байт |
| --- | --- | --- | --- |
| Release, `web/dist` | wasm | 476 668 | 157 911 |
| Release | JS | 50 602 | 11 964 |
| Release | CSS | 2 264 | 745 |
| Release | всего | 529 534 | 170 620 |
| Debug с интроспекцией, `web/dist-debug` | wasm | 515 601 | 170 018 |
| Debug с интроспекцией | JS | 52 882 | 12 886 |

**Windows: SwiftCrossUI с WinUIBackend**, а не swift-winrt напрямую. Один код интерфейса в `desktop` работает на GTK 4 под Linux и на WinUI 3 под Windows, и каждый раз это нативные виджеты платформы. swift-winrt дал бы полный WinUI, но потребовал бы отдельного интерфейса только для Windows и собственной генерации проекций. SwiftCrossUI сам берёт проекции WinUI из swift-winui.

## Проверка поведения

В `tests/expected` лежат ожидаемые ответы для каждого шага трёх сценариев. `tests/test_behavior.py` сначала проверяет сами ожидаемые ответы, затем проводит каждый выбранный хост через те же шаги и сравнивает каждый ответ целиком. Хосты выбирает переменная `REFLEX_HOSTS`: `cli` по умолчанию, `ios`, `android`, `macos`, `web`, `linux`, `windows`. Перед каждым сценарием приложение перезапускается с отладочными параметрами: открыть сокет, вернуть исходные данные, отклонить следующие N сохранений.

```sh
swift build --package-path core
python3 -m unittest discover -s tests -v
```

На macOS headless-процесс работает под Seatbelt: при любой сетевой операции процесс завершается. На Linux и Windows в CI Seatbelt нет, и тест запускается с `REFLEX_UNSANDBOXED=1`.

После правки поведения перепишите ожидаемые ответы из CLI и просмотрите разницу. Проверки в тесте выполняются и для новых файлов.

```sh
REFLEX_UPDATE_EXPECTED=1 python3 -m unittest tests.test_behavior
```

Чтобы пройти сценарий вручную, запустите `tools/reflex.py cli`. Можно передать `--fixture PATH` с массивом `products` и необязательным числом `saveFailures`. Каждая строка запроса получает одну строку ответа. Состояние сохраняется до конца сеанса.

```sh
tools/reflex.py cli <<'JSON'
{"command":"ls"}
{"command":"run","action":"openProduct","input":{"id":"usb-c-cable"}}
{"command":"run","action":"setQuantity","input":{"quantity":5}}
{"command":"run","action":"save"}
{"command":"run","action":"goBack"}
JSON
```

В ответе `screen` содержит `name`, `state` и `actions` активного экрана. Сначала идут действия самого экрана, затем явно переданные действия ближайшего навигатора и его предков. При совпадении имён действует первое по порядку. После `run` протокол заново определяет активный экран.

Действия с аргументами публикуют `inputSchema`. При ошибке запроса ответ содержит `ok: false` и `error.code`. Хосты принимают целочисленные аргументы в диапазоне `Int32` и возвращают `invalid_input`, если аргумент не соответствует схеме. Если целый остаток вне допустимого диапазона, ViewModel сообщает об ошибке в `screen.state`, а запрос получает `ok: true`. Ошибки сохранения тоже видны в состоянии экрана.

## Приложения

Debug-сборки принимают отладочные параметры и открывают сокет интроспекции на loopback. Сокет принимает один запрос на TCP-соединение и отвечает на главном потоке. Действие из `run` сразу видно на экране, потому что интерфейс и сокет работают с одними ViewModel. В Release-сборках сокета и параметров нет.

| Параметр | iOS, macOS, Linux, Windows | Android, extra интента | Web, параметр адреса |
| --- | --- | --- | --- |
| Открыть сокет | `--reflex-debug` | `reflex_debug` | `reflex-debug` |
| Вернуть исходные данные | `--reflex-reset` | `reflex_reset` | `reflex-reset` |
| Отклонить N сохранений | `--reflex-save-failures N` | `reflex_save_failures` | `reflex-save-failures=N` |

```sh
tools/reflex.py macos ls
tools/reflex.py android run openProduct '{"id":"usb-c-cable"}'
```

### iOS и macOS

Проект `apple/Reflex.xcodeproj` собирается из `apple/project.yml` командой `xcodegen`. Схема `Reflex-iOS` собирает приложение на UIKit: список на `UICollectionView` с compositional layout и diffable data source, кнопки на `UIButton.Configuration` со стеклом iOS 26. Экраны обновляются в `updateProperties()`, где UIKit сам отслеживает `@Observable`. Клавиатура закрывается по нажатию на фон и при прокрутке. Схема `Reflex-macOS` собирает приложение на AppKit: `NSSplitViewController`, список товаров в боковой панели на `NSTableView` с diffable data source, панель инструментов и стеклянные кнопки.

```sh
xcodebuild -project apple/Reflex.xcodeproj -scheme Reflex-iOS -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath apple/build build
xcrun simctl install booted apple/build/Build/Products/Debug-iphonesimulator/Reflex.app
REFLEX_HOSTS=ios python3 -m unittest tests.test_behavior

xcodebuild -project apple/Reflex.xcodeproj -scheme Reflex-macOS -derivedDataPath apple/build build
REFLEX_HOSTS=macos python3 -m unittest tests.test_behavior
```

Симулятор использует сеть Mac, поэтому порт `7331` доступен напрямую. Тест запускает приложение через `simctl` в загруженном симуляторе или в симуляторе из `REFLEX_SIMULATOR`.

### Android

`android/bridge` одновременно пакет Swift и Android-библиотека. Плагин jextract из swift-java в режиме JNI генерирует Java-классы для `InventorySession`, а Gradle собирает разделяемые библиотеки Swift SDK для Android и кладёт их в APK вместе с рантаймом Swift и `libc++_shared.so`. Compose читает состояние экранов из Swift после каждого действия. Ядро изолировано в главном акторе, поэтому Kotlin вызывает его только на главном потоке, а запросы сокета передаёт туда через `Handler`.

Нужны тулчейн и Swift SDK для Android 6.4.2 с swift.org, NDK r30 (рантайм Swift 6.4.2 требует его `libc++`), JDK 17 и Android SDK 36. Один раз подключите NDK к SDK и опубликуйте SwiftKitCore в локальный Maven: swift-java пока не публикует его сам, а для сборки нужен JDK 25.

```sh
cd ~/Library/org.swift.swiftpm/swift-sdks/swift-6.4.2-RELEASE_android.artifactbundle/swift-android
ANDROID_NDK_HOME=~/Library/Android/sdk/ndk/30.0.16248370 ./scripts/setup-android-sdk.sh
cd -
swift package --package-path android/bridge resolve
JAVA_HOME=/path/to/jdk-25 android/bridge/.build/checkouts/swift-java/gradlew \
  --project-dir android/bridge/.build/checkouts/swift-java :SwiftKitCore:publishToMavenLocal

./android/gradlew -p android :mobile:assembleDebug
adb install -r android/mobile/build/outputs/apk/debug/mobile-debug.apk
REFLEX_HOSTS=android python3 -m unittest tests.test_behavior
```

По умолчанию собирается ABI `arm64-v8a`. Другие ABI задаёт свойство `-Preflex.abis=arm64-v8a,x86_64`. Путь к тулчейну задаёт `-Preflex.swift`, путь к SDK задаёт `-Preflex.swiftSdk`.

### Web

Сборка использует Swift SDK для Embedded Wasm. `npm run build` собирает Release в `web/dist`, `npm run build:debug` собирает Debug с интроспекцией в `web/dist-debug`. Страница не может слушать сокет, поэтому `tools/web_host.py` раздаёт Debug-сборку на `http://127.0.0.1:8734/?reflex-debug` и передаёт запросы с порта `7334` странице. Тест открывает страницу в headless Chromium через Playwright.

```sh
cd web && npm install && PATH=~/Library/Developer/Toolchains/swift-6.4.2-RELEASE.xctoolchain/usr/bin:$PATH npm run build:debug && cd ..
REFLEX_HOSTS=web python3 -m unittest tests.test_behavior
```

### Linux и Windows

`desktop` собирается на Linux с `libgtk-4-dev` и на Windows с Swift для Windows и Windows App Runtime 1.5. На macOS тот же код можно запустить с GTK из Homebrew: он слушает порт `7335`, как Linux.

```sh
SCUI_DEFAULT_BACKEND=GtkBackend swift build --package-path desktop
REFLEX_HOSTS=linux python3 -m unittest tests.test_behavior
```

CI в `.github/workflows/example.yml` в корне репозитория на Ubuntu и Windows собирает и тестирует ядро, проходит сценарии через CLI, собирает хост, проходит сценарии через живое приложение на виртуальном дисплее или рабочем столе раннера и сохраняет снимки экрана. Платформы Apple, Android и Web проверяются локально на Mac. CI запускается только при изменениях в `examples/inventory`, кроме `docs` и Markdown-файлов.

Архитектура и правила описаны в навыке Reflex: [skills/reflex/references/architecture.md](../../skills/reflex/references/architecture.md). Агенты загружают его как `/reflex` в Claude Code и `$reflex` в Codex.
