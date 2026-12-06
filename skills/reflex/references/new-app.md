# Новое приложение

Приложение создаёт генератор `scripts/new_app.py` из шаблона `assets/template`. Пути к скрипту даны от каталога навыка (там, где лежит `SKILL.md`).

```sh
python3 <навык>/scripts/new_app.py Mira
python3 <навык>/scripts/new_app.py Mira --platforms ios,macos,android --bundle-id net.maxpax.mira --dest ~/Workspace/Apps/Mira
```

| Параметр | По умолчанию | Что делает |
| --- | --- | --- |
| `NAME` | обязателен | Имя в PascalCase латиницей: `Mira`, `NotesPro`. Это проект Xcode, заголовки окон, каталог |
| `--platforms` | `all` | Через запятую: `ios`, `macos`, `android`, `windows`, `linux`, `web`. CLI есть всегда |
| `--bundle-id` | `net.maxpax.<name>` | Bundle ID и Android application ID. Части — строчная латиница, цифры, `_`; ключевые слова Kotlin и Java нельзя |
| `--dest` | `~/Workspace/Apps/<Name>` | Каталог должен не существовать или быть пустым. Генератор ничего не перезаписывает |
| `--port-base` | `7331` | Первый debug-порт. Задайте другой, например `7431`, если приложение будет работать рядом с другим на Reflex |
| `--team` | команда единственного сертификата Apple Development | `DEVELOPMENT_TEAM` для подписи |
| `--no-git` | — | Не создавать репозиторий |

Если пользователь не назвал платформы, спросите его. Если он сказал «кроссплатформенное» без уточнений, создайте со всеми.

## Что получается

- Приложение Starter, переименованное в новое имя: список заметок с полем ввода (`notes`) и экран заметки с удалением (`note`). Это рабочий пример всех контрактов, а не заглушка: на его месте строится настоящий сценарий приложения.
- Core, интроспекция, CLI, модульные тесты, сценарные тесты с ожидаемыми ответами.
- Хост для каждой выбранной платформы и ничего от невыбранных: ни каталогов, ни строк в общих файлах, ни задач CI.
- `.github/workflows/ci.yml`: задача `linux` с Core и CLI всегда, GTK-хост при Linux, задача `windows` при Windows.
- `README.md` со сборкой и тестами каждой платформы, `AGENTS.md`, `CLAUDE.md`.
- `apple/<Name>.xcodeproj` из `xcodegen`, если выбраны iOS или macOS и установлен `xcodegen`.
- Git-репозиторий с первым коммитом на `main`. Удалённого репозитория генератор не создаёт: репозиторий на GitHub создаёт только владелец или агент по его прямой просьбе.

## После генерации

Соберите и проверьте всё, что поднимается на этом Mac. Команды каждой платформы — в README приложения и в [platforms.md](platforms.md).

```sh
cd ~/Workspace/Apps/Mira
swift build --package-path core && swift test --package-path core
python3 -m unittest tests.test_behavior -v
```

Затем по одной платформе за раз: собрать, установить, `REFLEX_HOSTS=<хост> python3 -m unittest tests.test_behavior`, снимок экрана. Перед отчётом пройдите сценарии на всех локальных хостах сразу: `REFLEX_HOSTS=ios,macos,android,web python3 -m unittest tests.test_behavior`.

## Как превратить Starter в своё приложение

1. Опишите сценарий приложения как экраны, действия и маршруты: что видит пользователь, что он может сделать, куда переходит, какие внешние зависимости нужны.
2. Переименуйте или замените `Note`, `NotesViewModel`, `NoteViewModel`, `NoteStore` по [add-feature.md](add-feature.md): сначала Core и интроспекция, потом сценарии, потом каждый хост. Удаляйте экраны Starter только вместе с их кодом во всех хостах, сценариями и ожидаемыми ответами.
3. Поменяйте фикстуру `tests/fixtures/notes.json` и `Note.samples` на данные своего приложения. Если меняется формат фикстуры, поменяйте `Fixture` в `core/Sources/ReflexCLI/ReflexCLI.swift`.
4. Перепишите README и `AGENTS.md` под приложение: что оно делает, какие экраны, какие зависимости.

## Если генератор отказался

- `already exists and is not empty` — выберите другой `--dest` или спросите пользователя. Не удаляйте чужой каталог.
- `xcodegen is not installed` — `brew install xcodegen`, затем `xcodegen` в `apple`.
- `no Apple team found` — приложение соберётся для симулятора и Mac. Для iPhone задайте `DEVELOPMENT_TEAM` в `apple/project.yml` и запустите `xcodegen`.
