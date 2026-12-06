# Интроспекция, CLI и сценарные тесты

## Управлять приложением без экрана

`tools/reflex.py` — единая точка входа в протокол интроспекции. Протокол описан в [architecture.md](architecture.md#протокол).

```sh
swift build --package-path core
tools/reflex.py cli <<'JSON'
{"command":"ls"}
{"command":"run","action":"setDraft","input":{"text":"Buy milk"}}
{"command":"run","action":"add"}
{"command":"run","action":"openNote","input":{"id":"3"}}
JSON
```

- `tools/reflex.py cli` — headless-сеанс: одна строка запроса, одна строка ответа, состояние живёт до конца сеанса. `--fixture PATH` задаёт начальные данные, по умолчанию `tests/fixtures/notes.json`.
- `tools/reflex.py <хост> ls` и `tools/reflex.py <хост> run ACTION '{"field":"value"}'` — запрос к запущенной Debug-сборке. Ответ печатается с отступами, код выхода 1 при `ok: false`.
- `tools/reflex.py <хост>` без команды читает NDJSON со stdin и отправляет каждую строку в сокет.

Начинайте с `ls`: ответ показывает имя экрана, состояние и действия со схемами ввода. Не угадывайте имена действий: берите их из ответа.

## Сценарии

`tests/test_behavior.py` содержит:

- `JOURNEYS` — сценарии: имя → (сколько сохранений отклонить в начале, шаги). Шаг — подпись и запрос: `run("openNote", id="1")`, `LS`, словарь или сырая строка для заведомо неверного JSON;
- `ExpectedReplies` — проверки смысла ожидаемых ответов: экраны, поля, действия, коды ошибок. Они выполняются и после перезаписи ожидаемых ответов;
- `HostReplies` — проводит каждый хост из `REFLEX_HOSTS` через все сценарии и сравнивает каждый ответ с `tests/expected/<сценарий>.json` целиком.

Хороший сценарий проходит путь пользователя целиком и проверяет то, что отличает правильное поведение: пустой ввод, недоступное действие, сбой зависимости и повтор, возврат назад, неверный ввод. Сбой зависимости задаётся первым элементом сценария и обёрткой вроде `SaveFailureInjector`.

```sh
REFLEX_UPDATE_EXPECTED=1 python3 -m unittest tests.test_behavior   # ответы пишет CLI
git diff tests/expected                                              # просмотреть
python3 -m unittest tests.test_behavior -v                           # CLI
REFLEX_HOSTS=ios,macos,android,web python3 -m unittest tests.test_behavior.HostReplies -v
```

Ожидаемые ответы всегда пишет CLI, никогда не правьте их руками. Если хост отвечает иначе, чем CLI, ошибка в хосте или в Core, а не в ожидаемом ответе.

## Переменные окружения

| Переменная | Что делает |
| --- | --- |
| `REFLEX_HOSTS` | хосты через запятую: `cli` по умолчанию и ключи `LIVE_PORTS` |
| `REFLEX_UPDATE_EXPECTED=1` | перезаписать `tests/expected` из CLI |
| `REFLEX_UNSANDBOXED=1` | запускать CLI без Seatbelt; только Linux и Windows в CI |
| `REFLEX_SIMULATOR` | UDID симулятора, если загружено несколько |
| `REFLEX_READY_TIMEOUT` | сколько секунд ждать debug-сокет после запуска, по умолчанию 60 |
| `REFLEX_CLI`, `REFLEX_DESKTOP`, `REFLEX_MACOS_APP` | путь к собранному CLI, desktop-хосту, бинарнику macOS-приложения |
| `ADB` | путь к `adb`, если его нет в `PATH` |

## Если сценарий падает

- `another app still answers on <port>` — порт занят другим приложением: старой сборкой, другим приложением на Reflex с той же базой портов, приложением на другом симуляторе. Завершите его или создайте приложение с другим `--port-base`.
- `no debug socket on <port>` — приложение не собрано в Debug, не установлено, упало при запуске или не получило `--reflex-debug`. Для Android проверьте `adb forward --list`, для Web — что собрана `web/dist-debug` и свободны порты 7334 и 8734.
- `Network guard did not kill the probe` — Seatbelt недоступен. На Mac это не должно случаться; не отключайте его через `REFLEX_UNSANDBOXED`.
- Ответ хоста отличается от ожидаемого — сравните поле за полем. Частые причины: хост принимает решение сам, хост не обновил копию состояния после запроса, проекция в интроспекции отличается от состояния.

## Родные проверки

Сценарии проверяют поведение. Отрисовку, клавиатуру, жесты и системное «назад» агент проверяет сам на симуляторе, эмуляторе и в браузере: запустить с `--reflex-debug --reflex-reset`, привести экран в нужное состояние через `tools/reflex.py`, сделать снимок (команды в [platforms.md](platforms.md)) и посмотреть его. Клавиатуру проверяют вводом событий: на Android `adb shell input tap X Y` и `adb shell input swipe`, в Web через Playwright, в iOS-симуляторе через XCUITest. Поле ввода должно быть видно над клавиатурой, а тап по фону и прокрутка списка должны её скрывать.
