---
name: reflex
description: "Архитектура Reflex для кроссплатформенных приложений: одно ядро на Swift (Core: ViewModel, типизированные действия, навигация), интроспекция, headless CLI и родные хосты на iOS (UIKit), macOS (AppKit), Android (Compose), Web, Linux и Windows. Use when the user asks to create a new cross-platform app («новое кроссплатформенное приложение», «сделай приложение под iOS и Android»); to add or change a screen, action, route or dependency in a Reflex app («добавь экран», «добавь кнопку/действие»); to add or remove a platform; to bring Reflex into an existing project; to drive an app through the headless CLI or debug introspection, or write scenario tests; and whenever Reflex, Core/ViewModel/интроспекция, tools/reflex.py or core/Sources/AppCore come up. Not for projects without a Reflex Core or general Swift questions unrelated to such an app."
---

# Reflex

Одно ядро на Swift описывает поведение приложения: экраны, состояние, действия, навигацию, контракты зависимостей. Хосты на каждой платформе только показывают его состояние и передают ему ввод. Тот же Core работает в headless CLI, а Debug-сборки отвечают на те же JSON-запросы интроспекции через локальный сокет. Поэтому один сценарий проверяет поведение на всех платформах.

Пути ниже — от каталога этого файла.

## Что прочитать

| Задача | Файл |
| --- | --- |
| Создать новое приложение | [references/new-app.md](references/new-app.md) |
| Добавить или изменить экран, действие, маршрут, зависимость | [references/add-feature.md](references/add-feature.md) |
| Собрать, запустить, проверить платформу; добавить или убрать платформу | [references/platforms.md](references/platforms.md) |
| Управлять приложением через CLI и интроспекцию, писать сценарии | [references/testing.md](references/testing.md) |
| Перевести существующий проект на Reflex | [references/existing-project.md](references/existing-project.md) |
| Слои, контракты, протокол, правила хостов, CI, настройки Swift | [references/architecture.md](references/architecture.md) |
| Правила владельца | [references/owner-rules.md](references/owner-rules.md) — прочитайте перед любой работой |

Новое приложение создаёт генератор, а не копирование примера:

```sh
python3 scripts/new_app.py <Name> --platforms ios,macos,android,windows,linux,web
```

По умолчанию bundle ID `net.maxpax.<name>`, каталог `~/Workspace/Apps/<Name>`, платформы — все. Эталон всех контрактов — шаблон `assets/template` (приложение Starter).

## Всегда

- Поведение, проверки, навигация и тексты ошибок живут только в Core. Хост читает `state`, отправляет `Action` через `send`, показывает стек навигатора и сообщает о системном «назад» действием `goBack`.
- Core без Foundation: он собирается и в Embedded Swift для Web.
- Изменение поведения проходит через Core → интроспекцию → сценарий в `tests/test_behavior.py` → каждый хост из `tools/reflex.py`. Ожидаемые ответы пишет только CLI (`REFLEX_UPDATE_EXPECTED=1`), а агент просматривает diff.
- Swift 6, `SWIFT_STRICT_CONCURRENCY = complete`, upcoming-фичи конкурентности, предупреждения — ошибки. Ни одна цель не ослабляет настройки.
- iOS 26+ только на UIKit, macOS 26+ только на AppKit, без SwiftUI и Catalyst. Показанная клавиатура скрывается тапом по фону и прокруткой списка.
- Агент тестирует сам: CLI, iOS-симулятор, этот Mac, Android-эмулятор, headless-браузер; Linux и Windows — CI. На iPhone владельца тесты не запускаются: туда ставится только Release-сборка после изменений iOS-приложения, если он подключён.
- CI без macOS-раннеров и без лишних запусков.

## Готово, когда

- `swift test --package-path core` проходит;
- `REFLEX_SIMULATOR=<UDID> REFLEX_HOSTS=local python3 -m unittest tests.test_behavior` проходит: CLI и все хосты приложения, которые запускаются на этом Mac;
- изменённые экраны проверены снимками на каждой платформе;
- README и `AGENTS.md` приложения описывают новое поведение;
- в отчёте сказано, что проверено, что оставлено CI и что не проверено.
