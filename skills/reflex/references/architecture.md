# Архитектура Reflex

Одно ядро на Swift описывает поведение приложения: экраны, их состояние, действия пользователя, навигацию и контракты внешних зависимостей. Хост каждой платформы показывает состояние ядра родными средствами платформы и передаёт ядру ввод пользователя. То же ядро без интерфейса работает в headless CLI, а отладочные сборки приложений отвечают на те же JSON-запросы интроспекции через локальный сокет. Поэтому один сценарий проверяет поведение на всех платформах, и агент может управлять любым приложением без экрана. Основа — [архитектура Reflex от Shopify](https://shopify.engineering/reflex).

Эталонная реализация — шаблон `assets/template` в этом навыке. Это приложение Starter, из которого генератор создаёт новые приложения. Пути ниже даны для приложения, созданного генератором. В репозитории Reflex, откуда установлен навык, есть и второй пример с более длинным сценарием — `examples/inventory`; для работы он не нужен.

## Слои

| Слой | Где | Что в нём | Зависит от |
| --- | --- | --- | --- |
| Core | `core/Sources/AppCore` | ViewModel экранов, `AppNavigator`, модели предметной области, протоколы зависимостей | только стандартная библиотека Swift |
| Интроспекция | `core/Sources/AppIntrospection`, `IntrospectionKit`, `ReflexJSON` | JSON-проекция экранов, описания действий, протокол запросов, тестовые обёртки зависимостей | Core |
| Адаптеры | `core/Sources/AppStorage`, хосты | реализации зависимостей: файл, `localStorage`, сеть, системные сервисы | Core, Foundation там, где он есть |
| Headless CLI | `core/Sources/ReflexCLI` | Core с фикстурами, NDJSON через stdin и stdout | Core, интроспекция |
| Хосты | `apple`, `android`, `desktop`, `web` | родной интерфейс, сборка Core с настоящими зависимостями, debug-сокет | Core, интроспекция, адаптеры |
| Тесты | `core/Tests`, `tests` | модульные тесты Core, сценарии по протоколу интроспекции | CLI, debug-сокеты |

Зависимости идут только сверху вниз по таблице. Core не знает о хостах, интроспекции и Foundation. Интроспекция не знает о хостах. Хост не принимает решений о поведении.

Core пишется без Foundation всегда, даже если Web не выбран: тогда платформу можно добавить позже без переписывания ядра. Ядро собирается и для Embedded Swift (Web), поэтому в нём действуют ограничения из раздела «Embedded Swift».

## Core

### Экран — это ViewModel

```swift
@MainActor
#if canImport(Observation)
@Observable
#endif
public final class NoteViewModel {
    public struct State: Equatable, Sendable {
        public fileprivate(set) var note: Note
        public fileprivate(set) var error: String?
    }

    public enum Action: Sendable {
        case delete
    }

    private enum Message {
        case viewAction(Action)
        case deleted
        case deleteFailed
    }

    private enum Effect {
        case delete(Note.ID)
    }

    public private(set) var state: State

    public func send(action: Action) {
        guard let effect = update(state: &state, message: .viewAction(action)) else { return }
        // Выполняет effect и возвращает результат в update как Message.
    }

    private func update(state: inout State, message: Message) -> Effect? {
        switch message {
        case .viewAction(.delete): return .delete(state.note.id)
        case .deleted: state.error = nil
        case .deleteFailed: state.error = "Couldn’t delete the note. Try again."
        }
        return nil
    }
}
```

- **`state`** — структура-значение, `Equatable` и `Sendable`, снаружи только для чтения. В ней всё, что показывает экран и что видит интроспекция: данные, черновики полей ввода, производные флаги вроде `canAdd`, ошибки готовым текстом. Хост ничего не вычисляет из состояния, кроме форматирования.
- **`Action`** — публичный `enum`, `Sendable`, по одному случаю на намерение пользователя, аргументы типизированы. Имена случаев совпадают с именами действий в интроспекции.
- **`send(action:)`** — единственный публичный вход в экран.
- **`update(state:message:) -> Effect?`** — приватный и единственное место, где меняется состояние. Он ничего не делает сам: не пишет на диск, не ходит в сеть и не вызывает обратные вызовы. В нём живут проверки и запреты: например, `add` с пустым черновиком ничего не меняет.
- **`Message`** — приватный: `viewAction(Action)` и результаты эффектов. Результат эффекта никогда не становится публичным действием.
- **`Effect`** — приватное описание работы: хранилище, сеть, переход на другой экран. Эффект выполняется вне `update`, его результат возвращается в `update` как `Message`.
- Ошибки предметной области лежат в `state.error` готовым текстом для пользователя. Тексты живут в Core, поэтому все платформы показывают одно и то же.
- Текст, который зависит от значений, тоже готовит Core: формы множественного числа («1 note», «2 notes»), подписи с числами. Хост не склоняет и не собирает фразы.
- Подтверждение опасного действия — тоже состояние Core: действие `clearAll` переводит экран в `confirmingClear`, а `confirmClear` и `cancelClear` завершают его. Хост показывает системный диалог, пока это состояние есть, и отправляет ответ действием. Так подтверждение видно в интроспекции и проверяется сценарием.
- Весь Core изолирован в `@MainActor`. `@Observable` стоит под `#if canImport(Observation)`, потому что в Embedded Swift нет Observation.

### Навигация

Навигацией владеет `AppNavigator`:

- корневой экран (`notes`), создаётся лениво и помечен `@ObservationIgnored`;
- `stack: [Route]` — экраны над корнем, снаружи только для чтения;
- `enum Route` с ViewModel в ассоциированном значении и `id: ObjectIdentifier` этой ViewModel. По `id` хост узнаёт экран, который уже показывает;
- `enum Action { case goBack }` и `send(action:)`;
- время жизни дочерних ViewModel: навигатор создаёт их со всеми зависимостями и обратными вызовами и отпускает, когда убирает маршрут.

Экран просит перейти через эффект: ViewModel вызывает обратный вызов, полученный от навигатора (`open: callback(self) { $0.open($1) }`). Навигатор сам решает, что открыть и что закрыть: например, после удаления заметки он убирает её экран и сообщает списку. Хост показывает ровно `stack` и сообщает о системном «назад» (кнопка, жест, Esc, `BackHandler`) действием `goBack`. Хост никогда не добавляет и не убирает экраны сам.

`callback(owner, body)` держит владельца слабой ссылкой, а в Embedded Swift сильной: там нет `weak`, а Web создаёт один `AppModel` на всё время жизни страницы.

Модальные окна, вкладки и панели — тоже состояние навигатора: `sheet: Route?`, `tab: Tab`. Навигатор передаёт интроспекции действия вроде `dismiss` или `selectTab`.

### Зависимости

Всё внешнее — хранилище, сеть, время, генераторы идентификаторов, системные сервисы — Core получает через протоколы. Протоколы объявлены в Core, `@MainActor`, `AnyObject`, и собраны в `AppDependencies`, который передаётся в `AppModel(dependencies:)`. Реализации живут вне Core:

| Реализация | Где | Кто использует |
| --- | --- | --- |
| `FileNoteStore` | `core/Sources/AppStorage` | хосты с файловой системой и Foundation |
| `BrowserNoteStore` | `web/Sources/AppWeb` | Web, `localStorage` |
| `FixtureStore` | `core/Sources/ReflexCLI` | headless CLI, данные из фикстуры в памяти |
| `SaveFailureInjector` | `core/Sources/AppIntrospection` | обёртка для Debug-сборок и CLI: отклоняет следующие N сохранений |

Всё, что влияет на ответ интроспекции, должно быть детерминированным в CLI: время, идентификаторы, случайность. Поэтому их тоже передают зависимостями, а CLI подставляет фиксированные значения. В шаблоне идентификатор новой заметки — максимальный числовой плюс один.

### Эффекты

В шаблоне все эффекты синхронные: хранилище отвечает сразу, и ответ интроспекции после `run` уже содержит результат. Первая асинхронная зависимость, например сеть, меняет три вещи:

1. Метод протокола становится `async throws`. ViewModel запускает его в `Task { @MainActor in ... }`, сохраняет задачу, а результат передаёт в `update` как `Message`. В состоянии появляется ожидание (`isLoading`), а устаревший результат отбрасывается по идентификатору запроса или отменой задачи.
2. Хосты, которые копируют состояние после каждого действия (Android, Web, SwiftCrossUI), должны узнать о позднем изменении. Добавьте в Core сигнал изменений: `AppModel` хранит список наблюдателей, ViewModel вызывает его после каждого `update` из эффекта, хост подписывается и обновляет копию. UIKit и AppKit видят изменения через Observation и сигнал не используют.
3. Ответ интроспекции должен быть детерминированным. Либо CLI и Debug-сборки получают зависимость, которая отвечает синхронно, либо сценарий опрашивает `ls`, пока не исчезнет состояние ожидания. Второй путь требует поддержки ожидания в `tests/test_behavior.py`.

### Embedded Swift

Web собирает Core в Embedded Swift для Wasm. В Core нельзя использовать:

- Foundation: строки обрабатываются через `unicodeScalars`, как `trimmingWhitespace` в шаблоне;
- `Codable`: он есть у моделей только под `#if !hasFeature(Embedded)` и нужен адаптерам хранилища;
- key paths: пишите `map { $0.json }`, а не `map(\.json)`;
- `weak`: используйте `callback`;
- Observation: только под `#if canImport(Observation)`.

`swift build --package-path web` собирает Core в Embedded и сразу показывает нарушение.

## Интроспекция

Интроспекция описывает дерево узлов: `app` → `navigator` → экран в фокусе. `IntrospectionNode` задаёт имя, проекцию состояния в JSON, свои действия, действия, которые узел передаёт потомкам (`inheritedActions`), и дочерний узел. Фокус — самый глубокий узел. Список действий в ответе: сначала действия экрана в фокусе, затем переданные действия предков от ближайшего к корню. При совпадении имён действует первое. Навигатор передаёт `goBack`, только пока стек не пуст.

Проекция состояния перечисляет поля явно. Необязательное поле без значения пропускается, а не пишется как `null`. Порядок ключей не важен: тесты сравнивают JSON-объекты.

Описания действий из `IntrospectionKit`:

| Описание | Ввод | Схема |
| --- | --- | --- |
| `IntrospectionAction("add", title:) { ... }` | без ввода | нет, любой `input` — ошибка |
| `.text("setDraft", title:, field: "text") { ... }` | одна строка | `{"text": string}` |
| `.integer("setQuantity", title:, field: "quantity") { ... }` | одно целое в диапазоне `Int32` | `{"quantity": integer}` |

Каждое описание публикует `inputSchema` с `additionalProperties: false` и само проверяет ввод по этой схеме. Действию с несколькими полями нужно новое описание в `IntrospectionKit` по тому же образцу: одна функция задаёт и схему, и разбор.

### Протокол

Одна строка запроса — одна строка ответа (NDJSON).

```json
{"command":"ls"}
{"command":"run","action":"openNote","input":{"id":"1"}}
{"command":"run","action":"add"}
```

Ответ содержит экран в фокусе после выполнения действия:

```json
{"ok":true,"screen":{"name":"note","state":{"note":{"id":"1","text":"Plan the first screen"}},"actions":[{"name":"delete","title":"Delete the note"},{"name":"goBack","title":"Go back"}]}}
```

Ошибка запроса возвращает `ok: false`, `error.code`, `error.message` и текущий экран:

| Код | Когда |
| --- | --- |
| `invalid_request` | не JSON, неизвестная команда, лишние поля запроса, пустое имя действия |
| `unknown_action` | действия нет у экрана в фокусе и его предков |
| `invalid_input` | ввод не соответствует схеме действия |

Ошибка предметной области, например неудачное сохранение, — это `ok: true` с `screen.state.error`.

Ответ строит одна функция `AppModel.introspectionReply()`. Её вызывают и CLI, и debug-сокет каждого хоста, поэтому все хосты отвечают одинаково.

### Debug-сокет

Debug-сборки слушают `127.0.0.1`. Соединение несёт один запрос и один ответ. Запрос выполняется на главном потоке с тем же `AppModel`, что показывает интерфейс, поэтому действие из `run` сразу видно на экране. В Release-сборках сокета и параметров запуска нет: `#if DEBUG` в Swift, исходники `debug` на Android, флаг `REFLEX_DEBUG` в Debug-сборке Web.

| Платформа | Порт | Как |
| --- | --- | --- |
| iOS | 7331 | симулятор использует сеть Mac |
| Android | 7332 | `adb forward tcp:7332 tcp:7332` |
| macOS | 7333 | напрямую |
| Web | 7334 | `tools/web_host.py` слушает порт и передаёт запрос странице через long poll |
| Linux | 7335 | напрямую, GTK на Mac слушает тот же порт |
| Windows | 7336 | напрямую |

Генератор сдвигает все порты параметром `--port-base`, чтобы два приложения могли работать одновременно.

Параметры запуска Debug-сборок:

| Что | iOS, macOS, Linux, Windows | Android, extras интента | Web, параметр адреса |
| --- | --- | --- | --- |
| Открыть сокет | `--reflex-debug` | `reflex_debug` | `reflex-debug` |
| Вернуть исходные данные | `--reflex-reset` | `reflex_reset` | `reflex-reset` |
| Отклонить N сохранений | `--reflex-save-failures N` | `reflex_save_failures` | `reflex-save-failures=N` |

Новой тестовой обёртке зависимости, например «сеть недоступна», нужен свой параметр на всех хостах и поле в фикстуре CLI.

## Хосты

Общие правила для всех платформ:

- Хост создаёт один `AppModel` на процесс (на страницу в Web) с настоящими зависимостями.
- Хост читает `state` и отправляет `Action` через `send`. В хосте нет проверок, правил, решений о навигации и текстов ошибок.
- Хост показывает ровно стек навигатора, а системное «назад» отправляет как `goBack`.
- В хосте живёт только состояние представления: фокус, позиция прокрутки, анимации. Поле ввода отправляет каждое изменение в Core (`setDraft`) и не перезаписывает текст, который совпадает с `state`, чтобы не сбить курсор.
- Debug-сборка открывает сокет по параметру запуска и обновляет экран после каждого запроса.
- Показанная клавиатура скрывается тапом по фону, а на экранах со списком или чатом ещё и прокруткой.
- Новый маршрут добавляется в одну функцию сопоставления маршрута и экрана. В каждом хосте она помечена комментарием «Add a case here for every new route».

### iOS (`apple/iOS`)

iOS 26 и новее, только UIKit, без SwiftUI.

- Экран обновляется в `updateProperties()`: UIKit 26 отслеживает `@Observable`, прочитанные в этом методе, и вызывает его снова при изменении.
- Списки — `UICollectionView` с compositional layout (`UICollectionLayoutListConfiguration`) и `UICollectionViewDiffableDataSource`. Таблицы `UITableView` и ручные `reloadData` не используются.
- Кнопки — `UIButton.Configuration`: `.prominentGlass()`, `.glass()` и другие системные стили. В панели навигации — `UIBarButtonItem`, iOS 26 рисует их на стекле сам.
- Liquid Glass — только там, где UIKit даёт его как системное поведение: панели навигации, кнопки со стеклом, `UIGlassEffect` для плавающих панелей. Своих имитаций стекла нет.
- `AppNavigationController` сопоставляет `navigator.stack` с контроллерами по `routeID` и вызывает `setViewControllers`, а в `didShow` отправляет `goBack`, если пользователь вернулся жестом или кнопкой.
- Клавиатура: `keyboardDismissMode = .interactive` у списков и `.onDrag` у прокручиваемых экранов, тап по фону скрывает клавиатуру (`KeyboardDismissal` в `AppDelegate.swift`), поля ввода прикреплены к `keyboardLayoutGuide`.

### macOS (`apple/macOS`)

macOS 26 и новее, только AppKit: не SwiftUI и не Catalyst.

- `NSSplitViewController`: корневой экран в боковой панели, вершина стека в основной. Боковая панель остаётся доступной, пока открыт другой экран, поэтому данные корня, которые показывает открытый экран, Core обновляет сам.
- Списки — `NSTableView` с `NSTableViewDiffableDataSource`.
- Изменения отслеживает `trackChanges` (`TrackChanges.swift`) на `withObservationTracking`.
- Стеклянные кнопки (`bezelStyle = .glass`), панель инструментов, сочетания клавиш: Esc отправляет `goBack`.
- Песочница App Sandbox с правом `network.server` для debug-сокета.

### Android (`android`)

Jetpack Compose, Core на Swift через swift-java.

- `android/bridge` — пакет Swift и Android-библиотека одновременно. Плагин jextract в режиме JNI генерирует Java-классы для `AppSession`. Класс не может называться как модуль: jextract называет так класс самого модуля.
- `AppSession` даёт по методу на действие и по снимку состояния на экран: структуры из простых типов (`String`, `Int`, `Bool`, массивы, необязательные значения). Методы вызывают Core внутри `MainActor.assumeIsolated`, поэтому Kotlin вызывает их только на главном потоке.
- `Core.kt` копирует снимки в Compose-состояние после каждого действия и каждого запроса интроспекции.
- `MainActivity.kt`: `AppNavigation` показывает экран по снимку навигации, `BackHandler` отправляет `goBack`.
- Клавиатура: `windowSoftInputMode="adjustResize"`, `imePadding` у поля ввода, тап по фону и прокрутка списка снимают фокус.
- Debug-сокет в `src/debug`, в `src/release` пустая реализация.

### Web (`web`)

ElementaryUI на Embedded Swift в Wasm. Весь интерфейс на Swift, TypeScript только запускает модуль, скрывает клавиатуру, сопоставляет Esc с кнопкой «назад» и в Debug-сборке передаёт запросы интроспекции.

- Представления ElementaryUI не изолированы, поэтому `WebHost` входит в главный актор через `onMainActor`. Это единственное небезопасное место: у `wasm32-unknown-wasip1` один поток.
- Observation нет, поэтому `CoreHost` возвращает `Frame` — копию состояния всех экранов, а `@Reactive Snapshot` перерисовывает страницу.
- Хранилище — `BrowserNoteStore` на `localStorage`.
- Клавиатура: `pointerdown` вне полей ввода и `touchmove` снимают фокус (`src/main.ts`), `interactive-widget=resizes-content` в `index.html`.
- Esc нажимает кнопку `button.back` текущего экрана (`src/main.ts`), где бы ни был фокус.

### Linux и Windows (`desktop`)

Один код интерфейса на SwiftCrossUI: GTK 4 на Linux, WinUI 3 на Windows. Это родные виджеты каждой платформы.

- SwiftCrossUI отслеживает свои `ObservableObject`, а не Observation, поэтому `DesktopHost` копирует состояние экранов в `@Published` после каждого действия и запроса.
- Бэкенд задаётся явно: `SCUI_DEFAULT_BACKEND=GtkBackend` или `WinUIBackend`. SwiftPM 6.4 собирает зависимости `DefaultBackend` для всех платформ сразу.
- Debug-сокет — `ReflexDebugServer` на POSIX-сокетах или Winsock.
- На Mac тот же код запускается с GTK из Homebrew и слушает порт Linux.

## Тесты

| Уровень | Что | Где запускается |
| --- | --- | --- |
| Модульные тесты Core | `core/Tests`, swift-testing, зависимости в памяти | `swift test --package-path core`: Mac и CI |
| Ожидаемые ответы | `ExpectedReplies` в `tests/test_behavior.py`: что должно быть верно в `tests/expected` | вместе со сценариями |
| Сценарии на CLI | `HostReplies` с `REFLEX_HOSTS=cli` | Mac и CI |
| Сценарии на приложениях | `HostReplies` с `REFLEX_HOSTS=local` на Mac, `linux` и `windows` в CI | iOS-симулятор, этот Mac, Android-эмулятор, headless Chromium, GTK на Mac; CI для Linux и Windows |
| Родное поведение | снимки экрана, клавиатура, жесты, системное «назад» | агент сам на симуляторе, эмуляторе и в браузере; CI сохраняет снимки Linux и Windows |

Сценарий (`JOURNEYS`) — это число сохранений, которые должны упасть, и список шагов: подпись и запрос. Ожидаемые ответы пишет CLI (`REFLEX_UPDATE_EXPECTED=1`), разница просматривается в `git diff`, а `ExpectedReplies` проверяет смысл: какие экраны, какие поля, какие ошибки. Каждый хост проходит те же шаги, и каждый ответ сравнивается с ожидаемым целиком. Live-хост перезапускается перед каждым сценарием с `--reflex-debug --reflex-reset --reflex-save-failures N`.

На macOS CLI работает под Seatbelt: любая сетевая операция завершает процесс, даже если приложение поймало ошибку. В CI на Linux и Windows Seatbelt нет, и тест запускается с `REFLEX_UNSANDBOXED=1`.

Агент тестирует сам: CLI всегда, iOS на симуляторе, macOS на этом Mac, Android на эмуляторе, Web в headless-браузере, Linux и Windows в CI. iPhone владельца — только для его ручных проверок.

## CI

`.github/workflows/ci.yml` приложения:

- задача `linux` на `ubuntu-latest` в контейнере `swift:6.4.2-noble`: сборка и тесты Core, сценарии на CLI, а если выбран Linux — сборка GTK-хоста, сценарии на нём под `xvfb-run` и снимки экрана;
- задача `windows` на `windows-latest`, если выбран Windows: Swift для Windows, сборка Core, тесты, сценарии на CLI, сборка WinUI-хоста, Windows App Runtime, сценарии и снимки;
- кэш `.build` по хэшу `Package.swift` и `Package.resolved`, на Windows с восстановлением символических ссылок;
- `paths-ignore` для `docs/**` и `**.md`, `concurrency` с отменой предыдущего запуска.

macOS-раннеров нет: они тратят минуты в десять раз быстрее, а у приватных репозиториев месячный лимит. Платформы Apple, Android и Web проверяются локально. CI не запускают без нужды: не пушат каждую мелкую правку отдельно и не перезапускают зелёную сборку.

## Настройки Swift

Последний Swift из установленного Xcode, языковой режим Swift 6, строгая проверка конкурентности, upcoming-фичи конкурентности, предупреждения — ошибки. На всех платформах и во всех целях:

| Где | Как |
| --- | --- |
| Пакеты SwiftPM | `let strictSwift: [SwiftSetting] = [.swiftLanguageMode(.v6), .enableUpcomingFeature("NonisolatedNonsendingByDefault"), .enableUpcomingFeature("InferIsolatedConformances"), .treatAllWarnings(as: .error)]` у каждой цели |
| Xcode (`apple/project.yml`) | `SWIFT_VERSION: 6.0`, `SWIFT_STRICT_CONCURRENCY: complete`, `SWIFT_APPROACHABLE_CONCURRENCY: YES`, `SWIFT_UPCOMING_FEATURE_NONISOLATED_NONSENDING_BY_DEFAULT: YES`, `SWIFT_UPCOMING_FEATURE_INFER_ISOLATED_CONFORMANCES: YES`, `SWIFT_TREAT_WARNINGS_AS_ERRORS: YES`, `GCC_TREAT_WARNINGS_AS_ERRORS: YES` |
| Android и Web | тулчейн с swift.org той же версии, что в Xcode, и Swift SDK для платформы: SDK работает только со своим тулчейном |

Настройки не ослабляются ни в одной цели. Ограничения библиотек решаются в коде: `onMainActor` для ElementaryUI, `MainActor.assumeIsolated` в `AppSession`, копирование состояния в `@Published` для SwiftCrossUI.

## Что обязательно, а что зависит от платформ

Обязательно в каждом приложении:

- Core без Foundation с `AppModel`, `AppNavigator`, ViewModel экранов и протоколами зависимостей;
- `IntrospectionKit`, `ReflexJSON`, `AppIntrospection` с узлом для каждого экрана;
- headless CLI (`reflex-cli`) с фикстурой и тестовыми обёртками;
- `core/Tests`, `tests/test_behavior.py`, `tests/expected`, `tests/fixtures`, `tests/hosts.py`, `tools/reflex.py`;
- строгие настройки Swift;
- задача `linux` в CI со сборкой Core, его тестами и сценариями на CLI;
- `README.md`, `AGENTS.md` и `CLAUDE.md` (`@AGENTS.md`), git-репозиторий.

Зависит от набора платформ:

| Платформа | Каталоги и файлы | CI | Порт |
| --- | --- | --- | --- |
| iOS | `apple/project.yml`, `apple/Shared`, `apple/iOS` | нет, локально на симуляторе | 7331 |
| macOS | `apple/project.yml`, `apple/Shared`, `apple/macOS` | нет, локально | 7333 |
| Android | `android` | нет, локально на эмуляторе | 7332 |
| Web | `web`, `tools/web_host.py` | нет, локально в headless Chromium | 7334 |
| Linux | `desktop`, `tools/screenshot.py` | GTK-хост в задаче `linux` | 7335 |
| Windows | `desktop`, `tools/screenshot.py` | задача `windows` | 7336 |

Код каждой платформы в общих файлах (`tests/hosts.py`, `tools/reflex.py`, `ci.yml`, `.gitignore`, `desktop/Package.swift`, `apple/project.yml`) отмечен комментариями `reflex:if <платформы>` … `reflex:end`. По ним агент находит, что убрать или добавить вместе с платформой.
