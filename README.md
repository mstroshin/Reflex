# Reflex

Два нативных приложения на SwiftUI и Jetpack Compose реализуют один сценарий инвентаризации. Откройте товар, измените остаток и сохраните его. На телефоне данные хранятся в локальном JSON-файле. Headless-процессы получают данные из фикстуры и сохраняют изменения в памяти на время сеанса. [Архитектура Reflex от Shopify](https://shopify.engineering/reflex)

| Слой | iOS | Android |
| --- | --- | --- |
| Core | `ios/Sources/InventoryCore` | `android/core` |
| Интроспекция | `ios/Sources/IntrospectionKit`, `ios/Sources/InventoryIntrospection` | `android/introspection` |
| Мобильное приложение | `ios/Mobile` | `android/mobile` |
| Headless CLI | `ios/Sources/ReflexCLI` | `android/cli` |

Каждый экран читает `state` и отправляет типизированные действия через `send`. ViewModel применяет действия и результаты работы хранилища в `update`. Навигацией владеет Core. Интроспекция находит активный экран в дереве, возвращает его состояние и доступные действия. Навигатор явно передаёт экрану действие `goBack`.

## Проверка поведения без симуляторов

Нужны macOS 14+, Swift 6, JDK 17 и Python 3.10+. Gradle Wrapper скачает Gradle и зависимости при первой сборке. Флаг `-Pheadless` позволяет собрать Kotlin CLI без Android SDK.

```sh
swift build --package-path ios
./android/gradlew -p android -Pheadless :cli:installDist
python3 -m unittest discover -s tests -v
```

Каждый сценарий отправляет одинаковые команды Swift и Kotlin и сравнивает полные JSON-ответы. Во время сценария macOS Seatbelt завершает headless-процесс при запрещённой сетевой операции.

Чтобы пройти сценарий вручную, запустите `tools/reflex.py swift` или `tools/reflex.py kotlin`. Можно передать `--fixture PATH` с массивом `products` и необязательным числом `saveFailures`. Каждая строка запроса получает одну строку ответа. Состояние сохраняется до конца сеанса.

```sh
tools/reflex.py swift <<'JSON'
{"command":"ls"}
{"command":"run","action":"openProduct","input":{"id":"usb-c-cable"}}
{"command":"run","action":"setQuantity","input":{"quantity":5}}
{"command":"run","action":"save"}
{"command":"run","action":"goBack"}
JSON
```

В ответе `screen` содержит `name`, `state` и `actions` активного экрана. Сначала идут действия самого экрана, затем явно переданные действия ближайшего навигатора и его предков. При совпадении имён действует первое по порядку. После `run` протокол заново определяет активный экран.

Действия с аргументами публикуют `inputSchema`. При ошибке запроса ответ содержит `ok: false` и `error.code`. Оба хоста принимают целочисленные аргументы в диапазоне `Int32` и возвращают `invalid_input`, если аргумент не соответствует схеме. Если целый остаток вне допустимого диапазона, ViewModel сообщает об ошибке в `screen.state`, а запрос получает `ok: true`. Ошибки сохранения тоже видны в состоянии экрана. Сценарии в [`tests/test_behavior.py`](tests/test_behavior.py) проверяют поведение обоих хостов и сравнивают полные ответы, включая порядок действий.

## Нативные приложения

- **iOS.** Откройте `ios/Reflex.xcodeproj`, выберите схему `Reflex` и симулятор. Для связи с CLI запустите Debug со своим аргументом запуска `--reflex-debug`. Сокет слушает loopback-порт `7331`.
- **Android.** Откройте `android` в Android Studio с JDK 17 и Android SDK 36. Соберите и запустите модуль `mobile`. Для связи с CLI установите Debug APK и запустите приложение с флагом ниже.

```sh
adb shell am force-stop dev.reflex.inventory
adb shell am start -n dev.reflex.inventory/reflex.mobile.MainActivity --ez reflex_debug true
adb forward tcp:7332 tcp:7332

tools/reflex.py ios ls
tools/reflex.py android run openProduct '{"id":"usb-c-cable"}'
```

Debug-сокеты принимают по одному запросу на TCP-соединение. CLI использует те же ViewModel, что и интерфейс, поэтому вызов `run` сразу отражается на экране. Серверы входят только в Debug-сборки. На iOS сервер доступен только в симуляторе.

Для работы с архитектурой в Codex вызовите навык `$reflex`.
