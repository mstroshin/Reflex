# Starter: инструкции для агентов

Приложение построено на архитектуре Reflex. Для любой работы с ним загрузите навык `reflex` (`$reflex` в Codex, `/reflex` в Claude Code): там описаны слои, контракты, порядок добавления экрана, действия, маршрута, зависимости и платформы. README описывает сборку и тесты каждой платформы.

## Карта

- `core/Sources/AppCore` — Core: `AppModel`, `AppNavigator`, ViewModel экранов, протоколы зависимостей в `AppDependencies`. Без Foundation: он собирается и для Embedded Swift.
- `core/Sources/AppIntrospection` — узлы интроспекции для каждого экрана и `SaveFailureInjector`.
- `core/Sources/ReflexCLI` — headless CLI, `tests` — сценарии и ожидаемые ответы, `tools/reflex.py` — запросы к CLI и к Debug-сборкам.
<!-- reflex:if ios macos -->
- `apple` — `project.yml` для xcodegen и `Shared` (запуск Core и debug-сокет).
<!-- reflex:end -->
<!-- reflex:if ios -->
- `apple/iOS` — UIKit.
<!-- reflex:end -->
<!-- reflex:if macos -->
- `apple/macOS` — AppKit.
<!-- reflex:end -->
<!-- reflex:if android -->
- `android` — `bridge` (Swift-обёртка `AppSession` для swift-java) и `app` (Compose).
<!-- reflex:end -->
<!-- reflex:if linux windows -->
- `desktop` — SwiftCrossUI: один код интерфейса для настольных платформ.
<!-- reflex:end -->
<!-- reflex:if linux -->
  На Linux он работает на GTK 4.
<!-- reflex:end -->
<!-- reflex:if windows -->
  На Windows он работает на WinUI 3.
<!-- reflex:end -->
<!-- reflex:if web -->
- `web` — ElementaryUI на Embedded Swift.
<!-- reflex:end -->

## Правила

- Поведение, проверки, навигация и тексты ошибок живут только в Core. Хост показывает `state`, отправляет действия через `send` и не принимает решений.
- Каждое изменение поведения проходит через все хосты, интроспекцию и сценарий в `tests/test_behavior.py`; ожидаемые ответы переписываются из CLI (`REFLEX_UPDATE_EXPECTED=1`) и просматриваются в diff.
- Swift: последний из установленного Xcode, Swift 6, `SWIFT_STRICT_CONCURRENCY = complete`, upcoming-фичи конкурентности включены, предупреждения — ошибки. Не ослабляйте настройки ни в одной цели.
<!-- reflex:if ios -->
- iOS 26+, только современный UIKit, не SwiftUI: `UICollectionView` с compositional layout и diffable data source, `UIButton.Configuration`, `updateProperties()`, Liquid Glass там, где это системное поведение UIKit.
<!-- reflex:end -->
<!-- reflex:if macos -->
- macOS 26+, только AppKit: не SwiftUI и не Catalyst.
<!-- reflex:end -->
<!-- reflex:if ios android web -->
- Показанная клавиатура всегда скрывается: тапом по фону, а на экранах со списком или чатом — прокруткой.
<!-- reflex:end -->
- Тестируйте сами, на том, что поднимается локально, и в CI:
  - headless CLI — всегда;
<!-- reflex:if ios -->
  - iOS — на симуляторе;
<!-- reflex:end -->
<!-- reflex:if macos -->
  - macOS — на этом Mac;
<!-- reflex:end -->
<!-- reflex:if android -->
  - Android — на эмуляторе;
<!-- reflex:end -->
<!-- reflex:if web -->
  - Web — в headless-браузере;
<!-- reflex:end -->
<!-- reflex:if linux -->
  - Linux — в CI, а GTK-хост ещё и локально на Mac с GTK из Homebrew;
<!-- reflex:end -->
<!-- reflex:if windows -->
  - Windows — в CI.
<!-- reflex:end -->
- Перед отчётом прогоните `REFLEX_HOSTS=local python3 -m unittest tests.test_behavior`: CLI и все хосты, которые запускаются на этом Mac.
<!-- reflex:if ios -->
- Для iOS заведите свой симулятор и передайте тестам его UDID в `REFLEX_SIMULATOR`: загруженными могут быть и чужие.
- iPhone владельца — только для его ручных проверок: тесты на нём не запускайте. После изменений iOS-приложения поставьте на него Release-сборку, если он подключён (команды в README).
<!-- reflex:end -->
- CI-минуты ограничены: не добавляйте macOS-раннеры и не запускайте CI без нужды.
