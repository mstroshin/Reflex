# Reflex

Архитектура кроссплатформенных приложений: одно ядро на Swift и родной интерфейс на каждой платформе. Ядро описывает экраны, их состояние, действия, навигацию и контракты зависимостей. Хосты на iOS (UIKit), macOS (AppKit), Android (Jetpack Compose), Web (ElementaryUI на Embedded Swift), Linux (GTK 4) и Windows (WinUI 3) только показывают его состояние и передают ему ввод. Тот же Core работает в headless CLI, а Debug-сборки приложений отвечают на те же JSON-запросы интроспекции через локальный сокет. Поэтому один сценарий проверяет поведение на всех платформах, а агент может управлять любым приложением без экрана. Основа — [архитектура Reflex от Shopify](https://shopify.engineering/reflex).

Полное описание архитектуры: [skills/reflex/references/architecture.md](skills/reflex/references/architecture.md).

## Что в репозитории

| Путь | Что это |
| --- | --- |
| `skills/reflex/SKILL.md` | Навык для Claude Code и Codex: короткие правила и таблица, какой справочник читать |
| `skills/reflex/references` | Архитектура, правила владельца, создание приложения, добавление экрана и платформы, тесты, перевод существующего проекта |
| `skills/reflex/scripts/new_app.py` | Генератор приложений |
| `skills/reflex/scripts/test_new_app.py` | Тесты генератора |
| `skills/reflex/assets/template` | Шаблон: приложение Starter со всеми платформами, из которого генератор собирает новое |
| `examples/inventory` | Эталонный пример: приложение инвентаризации на всех шести платформах |
| `scripts/install-skill.sh` | Установка навыка для Claude Code и Codex |
| `.github/workflows/template.yml` | CI шаблона: тесты генератора, затем приложение со всеми платформами на Linux и Windows |
| `.github/workflows/example.yml` | CI примера на Linux и Windows |

## Новое приложение

```sh
python3 skills/reflex/scripts/new_app.py Mira
python3 skills/reflex/scripts/new_app.py Mira --platforms ios,macos,android --bundle-id net.maxpax.mira --dest ~/Workspace/Apps/Mira
```

| Параметр | По умолчанию |
| --- | --- |
| `NAME` | обязателен: имя в PascalCase латиницей |
| `--platforms` | `all`: `ios`, `macos`, `android`, `windows`, `linux`, `web` через запятую; CLI есть всегда |
| `--bundle-id` | `net.maxpax.<name>` |
| `--dest` | `~/Workspace/Apps/<Name>` |
| `--port-base` | `7331`: первый из шести debug-портов, второе приложение рядом получает другой |
| `--team` | команда единственного сертификата Apple Development |
| `--no-git` | создать без git-репозитория |

Приложение получает Core, интроспекцию, headless CLI, модульные и сценарные тесты, хост на каждой выбранной платформе, CI только для выбранных платформ, README, `AGENTS.md` и git-репозиторий с первым коммитом. Из невыбранных платформ в приложение не попадает ничего. Стартовый сценарий — список заметок и экран заметки: на его месте строится настоящее приложение.

## Навык

```sh
scripts/install-skill.sh --dry-run   # показать, что изменится
scripts/install-skill.sh
```

Скрипт создаёт символические ссылки на `skills/reflex`, поэтому `git pull` в репозитории обновляет навык везде:

- `~/.claude/skills/reflex` — Claude Code, вызов `/reflex`;
- `~/.agents/skills/reflex` — Codex, вызов `$reflex`.

Codex читает и старый каталог `~/.codex/skills`. Старая версия навыка `reflex` оттуда переносится в `~/.codex/skills-backup`, чтобы два навыка с одним именем не загружались вместе. Чужие каталоги на месте ссылок тоже переносятся в резервную копию, а не удаляются.

Навык срабатывает на просьбы создать кроссплатформенное приложение, добавить экран или действие, добавить или убрать платформу, перевести проект на Reflex, управлять приложением через CLI и интроспекцию, а также на упоминания Reflex, Core, ViewModel и интроспекции.

## Проверка

```sh
python3 -m unittest discover -s skills/reflex/scripts -v
```

Тесты генератора проверяют маркеры платформ во всех файлах шаблона, приложения с каждой платформой отдельно и со всеми сразу, переименование, порты и отказ перезаписать каталог. CI шаблона создаёт приложение со всеми платформами и собирает и тестирует его на Linux и Windows. Платформы Apple, Android и Web проверяются локально на Mac: команды в [platforms.md](skills/reflex/references/platforms.md). macOS-раннеров нет, потому что минуты CI на приватных репозиториях ограничены. Каждый workflow запускается только при изменении своего каталога.
