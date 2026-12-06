# Экран, действие, маршрут, зависимость

Каждое изменение поведения проходит через все слои в одном порядке: Core → интроспекция → сценарий на CLI → каждый хост → сценарий на каждом хосте. Хосты приложения перечислены в `tools/reflex.py` (`LIVE_PORTS`). Образец каждого шага — экраны Starter: `notes` (список, поле ввода, действие с аргументом) и `note` (маршрут, действие с эффектом, закрытие экрана из Core).

## 1. Core

### Новое действие на существующем экране

1. Добавьте случай в `Action` ViewModel: `case rename(String)`.
2. Обработайте `.viewAction(.rename(...))` в `update`: измените `state` или верните `Effect`. Проверки и запреты — здесь.
3. Если нужен эффект, добавьте случай в `Effect`, выполните его в `send` и верните результат в `update` новым случаем `Message`.
4. Новые поля состояния добавьте в `State` с `fileprivate(set)`.

### Новый экран и маршрут

1. Создайте `core/Sources/AppCore/<Имя>ViewModel.swift` по образцу `NoteViewModel.swift`: `@MainActor`, `@Observable` под `#if canImport(Observation)`, `State: Equatable, Sendable`, `Action: Sendable`, приватные `Message`, `Effect`, `update`. Конструктор `init` внутренний: экран создаёт только навигатор.
2. Добавьте случай в `AppNavigator.Route` и в его `id`.
3. Добавьте в навигатор приватный метод, который создаёт ViewModel со всеми зависимостями и кладёт маршрут в `stack`. Экран, с которого открывается новый, получает обратный вызов в конструкторе и вызывает его из эффекта: `callback(self) { $0.open<Имя>($1) }` со значением или `callback(self) { $0.open<Имя>() }` без значения.
4. Если экран закрывается по результату действия, передайте ему обратный вызов, после которого навигатор убирает маршрут, как `deleted` у `note`.
5. Найдите все места, которые разбирают маршруты, и решите для каждого, что делать с новым: `grep -rn "stack.last\|stack.removeAll\|case .note" core apple android desktop web`. В шаблоне это `AppNavigator.open` (он заменяет стек и не открывает экран повторно), `AppNavigator.deleted` (он убирает и зависимые экраны), выделение строки в боковой панели macOS (`NotesViewController.render()`), снимки `AppSession` на Android, `refresh()` и `frame` в desktop и Web. Компилятор находит только исчерпывающие `switch`, а не `if case`.
6. Если новый экран показывает данные другого экрана, например число заметок, держите их актуальными в Core: экран-источник сообщает навигатору об изменении, навигатор обновляет зависимый экран. На macOS список в боковой панели остаётся доступным, пока открыт другой экран, поэтому копия устареет, если её не обновлять.

Ограничения Embedded Swift действуют всегда: без Foundation, key paths, `weak` и `Codable` вне `#if !hasFeature(Embedded)`.

### Новая зависимость

1. Объявите протокол в Core: `@MainActor public protocol Clock: AnyObject { func now() -> Int }`. Типы в нём — из Core или стандартной библиотеки.
2. Добавьте поле в `AppDependencies` и передайте его через навигатор в ViewModel, которой он нужен.
3. Реализуйте протокол для каждой среды:
   - хосты с Foundation — в `core/Sources/AppStorage` или новом модуле рядом;
   - Web — в `web/Sources/AppWeb`, без Foundation;
   - CLI — детерминированная реализация в `ReflexCLI.swift` с данными из фикстуры;
   - модульные тесты — в `core/Tests/AppCoreTests`.
4. Соберите `AppDependencies` с новой реализацией в каждом хосте:

   | Хост | Где |
   | --- | --- |
   | iOS, macOS | `apple/Shared/AppLaunch.swift` |
   | Android | `android/bridge/Sources/AppBridge/AppBridge.swift`, `AppSession.init` |
   | Linux, Windows | `desktop/Sources/AppDesktop/DesktopHost.swift`, `init` |
   | Web | `web/Sources/AppWeb/main.swift` |
   | CLI | `core/Sources/ReflexCLI/ReflexCLI.swift` |

5. Если сценариям нужен сбой зависимости, добавьте обёртку по образцу `SaveFailureInjector`, параметр запуска во все хосты (таблица в [architecture.md](architecture.md#debug-сокет)) и поле в фикстуру CLI.

Асинхронная зависимость требует сигнала изменений и детерминированных ответов: см. раздел «Эффекты» в [architecture.md](architecture.md#эффекты).

## 2. Интроспекция

В `core/Sources/AppIntrospection/AppModel+Introspection.swift`:

- для нового экрана — `extension <Имя>ViewModel { fileprivate var introspectionNode: IntrospectionNode }` с именем экрана в нижнем регистре, явной проекцией `state` и действиями;
- для нового маршрута — случай в `AppNavigator.introspectionNode`, в `switch self.stack.last`;
- для нового действия — описание в `actions`: `IntrospectionAction(...)` без ввода, `.text(...)` для строки, `.integer(...)` для целого. Порядок действий в списке — порядок в ответе.

Необязательные поля состояния пропускайте, если значения нет. Имена экранов, действий и полей ввода — `camelCase` на английском, стабильные: на них опираются сценарии.

## 3. Тесты и CLI

1. Модульный тест ViewModel в `core/Tests/AppCoreTests/AppCoreTests.swift`: swift-testing, `MemoryStore` или другая зависимость в памяти.
2. Сценарий в `tests/test_behavior.py`:
   - новый элемент в `JOURNEYS`: `"rename_note": (0, [("open", run("openNote", id="1")), ("rename", run("rename", text="New")), ...])`, или новые шаги в существующем сценарии;
   - метод `test_<сценарий>` в `ExpectedReplies`, который проверяет смысл ответов: экран, поля состояния, список действий, ошибки.
3. Сборка, ожидаемые ответы, проверка:

   ```sh
   swift build --package-path core && swift test --package-path core
   REFLEX_UPDATE_EXPECTED=1 python3 -m unittest tests.test_behavior
   git status --short tests/expected && git diff tests/expected
   python3 -m unittest tests.test_behavior -v
   ```

   Новый сценарий — новый файл, его нет в `git diff`: откройте его целиком. В diff изменились только ответы, которые должны были измениться. Если поменялся список действий экрана, поменяются ответы всех сценариев, где он виден, — так и должно быть.
4. Пройдите действие вручную: `tools/reflex.py cli` с NDJSON на stdin (см. [testing.md](testing.md)).

## 4. Хосты

Каждый хост только показывает новое состояние и отправляет новое действие. Каждый хост ниже — если он есть в приложении.

### iOS — `apple/iOS`

- Новый экран: `<Имя>ViewController: UIViewController, RouteViewController` по образцу `NoteViewController.swift`, `routeID` — `ObjectIdentifier(model)`. Отрисовка в `updateProperties()`: UIKit отслеживает прочитанный там `model.state`.
- Новый маршрут: случай в `AppNavigationController.makeViewController(for:)`.
- Действие: `UIButton(configuration: .glass())` или `.prominentGlass()` с `UIAction { [weak self] _ in self?.model.send(action: ...) }`. Действие в панели навигации — `UIBarButtonItem` с `primaryAction`. Списки — compositional layout и diffable data source, как в `NotesViewController.swift`.
- Клавиатура: тап по фону уже скрывает её во всём окне, а тап по `UIControl` или `UITextView` — нет; у прокручиваемого экрана `keyboardDismissMode = .onDrag`, у списка `.interactive`. Поле внизу экрана прикрепляйте к `view.keyboardLayoutGuide`.
- Новые файлы попадают в проект только после `xcodegen` в `apple`. iOS и macOS собираются в общий `apple/build`: по очереди, не параллельно.

### macOS — `apple/macOS`

- Новый экран: `NSViewController` в `ContentPaneViewController.swift` или отдельном файле, отрисовка в `trackChanges { [weak self] in self?.render() }`.
- Новый маршрут: случай в `ContentPaneViewController.makeViewController(for:)`.
- Действие: `NSButton` с `bezelStyle = .glass`, сочетание клавиш через `keyEquivalent`.
- После добавления файлов — `xcodegen` в `apple`.

### Android — `android`

1. `bridge/Sources/AppBridge/AppBridge.swift`:
   - снимок экрана `public struct <Имя>Screen: Sendable` из простых типов (`String`, `Int`, `Bool`, массивы структур, необязательные значения);
   - метод снимка `public func <имя>() -> <Имя>Screen?`, который возвращает значение, только когда экран на вершине стека;
   - метод на каждое действие, весь код внутри `MainActor.assumeIsolated { ... }`.
2. `app/src/main/kotlin/<пакет>/Core.kt`: `data class <Имя>Ui`, свойство `var <имя> by mutableStateOf<<Имя>Ui?>(null)`, его обновление в `refresh()`, функция на каждое действие через `send { session.<метод>() }`.
   Особенности jextract: метод, который возвращает структуру, принимает `arena`; необязательное значение приходит как `Optional`; `Bool` поле `canAdd` читается как `isCanAdd`; Swift `Int` — это `Long`.
3. `app/src/main/kotlin/<пакет>/MainActivity.kt`: `@Composable` экран, ветка в `AppNavigation` (самый верхний экран проверяется первым), `BackHandler` включён, пока открыт любой экран над корнем.
4. Клавиатура: `dismissKeyboardOnTap` на фоне, снятие фокуса при прокрутке списка, `imePadding` у поля внизу.

### Linux и Windows — `desktop`

- `Sources/AppDesktop/DesktopHost.swift`: случай в `Screen` с состоянием экрана, его вычисление в `refresh()`, перегрузка `send(_ action: <Имя>ViewModel.Action)`, которая находит модель на вершине стека.
- `Sources/AppDesktop/DesktopApp.swift`: `struct <Имя>View: View` и случай в `RootView`.
- `tools/screenshot.py`: снимок нового экрана, чтобы CI сохранял его для Linux и Windows.

### Web — `web`

- `Sources/AppWeb/WebHost.swift`: случай в `Screen`, его вычисление в `CoreHost.frame`, перегрузки `send` в `CoreHost` и `WebHost` (`WebHost` вызывает `CoreHost` через `onMainActor`).
- `Sources/AppWeb/Views.swift`: `@View struct <Имя>View` и случай в `RootView`. Обработчики — `.onClick { host.send(<Имя>ViewModel.Action.<действие>) }`.
- Стили — `src/style.css`. Только `onMainActor` переходит в главный актор: не добавляйте других небезопасных мест.
- Поле ввода — `input` с `.bindValue(Binding(get:set:))`, как в `NotesView`: `set` отправляет действие, только если текст отличается от `state`. В ElementaryUI 0.9 `bindValue` есть только у `input`; для многострочного `textarea` проверьте связывание отдельно.

## 5. Сценарии на хостах

Соберите каждый хост, установите и пройдите сценарии на всех локальных хостах, затем посмотрите снимок нового экрана на каждой платформе. Команды — [platforms.md](platforms.md).

```sh
REFLEX_SIMULATOR=<UDID> REFLEX_HOSTS=local python3 -m unittest tests.test_behavior
```

`local` — это CLI и все хосты приложения, которые запускаются на Mac, включая GTK-хост для Linux. `REFLEX_SIMULATOR` нужен, если загружено несколько симуляторов. Windows проверит CI.

## Чеклист

- [ ] Core: `State`, `Action`, `update`, эффекты, навигатор, зависимости
- [ ] Интроспекция: узел экрана, случай маршрута, описание действия
- [ ] `swift test --package-path core`
- [ ] `JOURNEYS`, `ExpectedReplies`, `tests/expected`, просмотренный diff
- [ ] Каждый хост из `LIVE_PORTS`: экран, маршрут, действие, клавиатура
- [ ] `tools/screenshot.py`, если есть Linux или Windows
- [ ] `xcodegen`, если добавлены файлы в `apple`
- [ ] `REFLEX_HOSTS=local`, снимки экрана на каждой платформе
- [ ] Свои процессы, симулятор, приложение на эмуляторе и `adb forward` убраны
- [ ] README и `AGENTS.md`, если поменялись экраны или зависимости
- [ ] Release-сборка на подключённом iPhone владельца, если менялось iOS-приложение
