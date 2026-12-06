# Платформы: сборка, запуск, добавление и удаление

Команды запускаются из корня приложения. `<Name>` — имя приложения, `<bundle>` — его bundle ID. Порты указаны для `--port-base 7331`. Если база другая, порты сдвинуты на ту же величину: точные значения — в `tools/reflex.py`.

## Инструменты на Mac

| Что | Для чего | Проверка |
| --- | --- | --- |
| Xcode с последним Swift | Core, CLI, iOS, macOS | `swift --version` |
| `xcodegen` | проект Xcode из `apple/project.yml` | `which xcodegen` |
| Тулчейн swift.org той же версии, что в Xcode | Android и Web | `ls ~/Library/Developer/Toolchains` |
| Swift SDK для Android и для Wasm (`wasm-embedded`) | Android и Web | `swift sdk list` |
| Android SDK 36, NDK r30, JDK 17, эмулятор | Android | `~/Library/Android/sdk/emulator/emulator -list-avds` |
| Node.js и Playwright Chromium | Web | `npx playwright --version` в `web` |
| GTK 4 из Homebrew | Linux-хост на Mac | `brew list gtk4` |

Одноразовая настройка Android (NDK для SDK и SwiftKitCore в локальном Maven) описана в README приложения.

## Core и CLI

```sh
swift build --package-path core
swift test --package-path core
python3 -m unittest tests.test_behavior -v
```

## iOS

Тесты идут только на симуляторе. Возьмите отдельный симулятор, чтобы не мешать другим агентам и приложениям: симуляторы делят сеть Mac, и чужое приложение на порту 7331 ответит вместо вашего.

```sh
xcrun simctl create "<Name> iPhone 17" "iPhone 17"     # печатает UDID
xcrun simctl boot <UDID>
(cd apple && xcodegen)
xcodebuild -project apple/<Name>.xcodeproj -scheme <Name>-iOS -destination 'platform=iOS Simulator,id=<UDID>' -derivedDataPath apple/build build
xcrun simctl install <UDID> apple/build/Build/Products/Debug-iphonesimulator/<Name>.app
REFLEX_SIMULATOR=<UDID> REFLEX_HOSTS=ios python3 -m unittest tests.test_behavior
```

Ручной запуск и снимок:

```sh
xcrun simctl launch <UDID> <bundle> --reflex-debug --reflex-reset
tools/reflex.py ios run openNote '{"id":"1"}'
xcrun simctl io <UDID> screenshot /tmp/ios-note.png
```

Когда работа закончена, удалите свой симулятор: `xcrun simctl shutdown <UDID> && xcrun simctl delete <UDID>`.

### Release на iPhone владельца

Только установка, никаких тестов. Выполните после изменений iOS-приложения, если iPhone подключён:

```sh
xcrun devicectl list devices      # iPhone со статусом connected
xcodebuild -project apple/<Name>.xcodeproj -scheme <Name>-iOS -configuration Release -destination 'generic/platform=iOS' -derivedDataPath apple/build -allowProvisioningUpdates build
xcrun devicectl device install app --device <UDID> apple/build/Build/Products/Release-iphoneos/<Name>.app
```

Если iPhone не подключён или подпись не проходит, напишите об этом в отчёте.

## macOS

```sh
xcodebuild -project apple/<Name>.xcodeproj -scheme <Name>-macOS -derivedDataPath apple/build build
REFLEX_HOSTS=macos python3 -m unittest tests.test_behavior
```

Ручной запуск и снимок окна:

```sh
apple/build/Build/Products/Debug/<Name>.app/Contents/MacOS/<Name> --reflex-debug --reflex-reset &
tools/reflex.py macos run openNote '{"id":"1"}'
WINDOW=$(swift -e 'import CoreGraphics
let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
if let w = windows.first(where: { $0[kCGWindowOwnerName as String] as? String == "<Name>" }) { print(w[kCGWindowNumber as String]!) }')
screencapture -o -x -l "$WINDOW" /tmp/macos-note.png
```

## Android

```sh
~/Library/Android/sdk/emulator/emulator -list-avds
~/Library/Android/sdk/emulator/emulator -avd <AVD> -no-window -no-audio -no-boot-anim &
~/Library/Android/sdk/platform-tools/adb wait-for-device
JAVA_HOME=<JDK 17> ANDROID_HOME=~/Library/Android/sdk ./android/gradlew -p android :app:assembleDebug
~/Library/Android/sdk/platform-tools/adb install -r android/app/build/outputs/apk/debug/app-debug.apk
ADB=~/Library/Android/sdk/platform-tools/adb REFLEX_HOSTS=android python3 -m unittest tests.test_behavior
```

На Mac с Apple silicon эмулятор `arm64-v8a`, и это ABI по умолчанию. Для эмулятора x86_64 добавьте `-Preflex.abis=x86_64`. JDK 17 из Homebrew: `/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home`. Снимок: `adb exec-out screencap -p > /tmp/android.png`. Если эмулятор уже запущен другим агентом, используйте его и не останавливайте.

## Web

```sh
cd web && npm install && npx playwright install chromium
PATH=~/Library/Developer/Toolchains/swift-6.4.2-RELEASE.xctoolchain/usr/bin:$PATH npm run build:debug
cd .. && REFLEX_HOSTS=web python3 -m unittest tests.test_behavior
```

Версия тулчейна в `PATH` совпадает с версией Swift SDK для Wasm. Ручной запуск: `tools/web_host.py` и `node web/scripts/browser.mjs "http://127.0.0.1:8734/?reflex-debug&reflex-reset"`. Скрипт читает со stdin команды `screenshot PATH`. Снимок после действий удобнее сделать из Python через `tests.hosts.make_host("web")`: запустить страницу, отправить запросы через `request_live`, затем записать `screenshot PATH` в `host.page.stdin`.

## Linux и Windows

В CI. Локально на Mac GTK-хост собирается и проходит те же сценарии, что на Linux:

```sh
brew install gtk4
SCUI_DEFAULT_BACKEND=GtkBackend swift build --package-path desktop
REFLEX_HOSTS=linux python3 -m unittest tests.test_behavior
```

Windows собирается только на Windows: `$env:SCUI_DEFAULT_BACKEND = "WinUIBackend"; swift build --package-path desktop`. Результат смотрите в CI: задача `windows` и артефакт `windows-screenshots`.

## Добавить платформу

Код платформы берётся из эталонного приложения, созданного генератором с тем же именем, bundle ID и базой портов.

1. Создайте эталон во временном каталоге с прежними платформами и новой:

   ```sh
   python3 <навык>/scripts/new_app.py <Name> --bundle-id <bundle> --port-base <база> --platforms <все платформы приложения>,<новая> --dest "$TMPDIR/<Name>-reference" --no-git
   ```

2. Скопируйте каталоги платформы:

   | Платформа | Каталоги |
   | --- | --- |
   | iOS | `apple/iOS`, а если `apple` ещё нет — `apple` целиком |
   | macOS | `apple/macOS`, а если `apple` ещё нет — `apple` целиком |
   | Android | `android` |
   | Web | `web`, `tools/web_host.py` |
   | Linux, Windows | `desktop`, `tools/screenshot.py` (если `desktop` уже есть, он общий) |

3. Перенесите блоки новой платформы в общие файлы. Сравните каждый файл приложения с эталоном и возьмите только блоки `reflex:if` с новой платформой. Не затирайте изменения приложения:

   ```sh
   for f in tests/hosts.py tools/reflex.py tools/screenshot.py .github/workflows/ci.yml .gitignore apple/project.yml desktop/Package.swift README.md AGENTS.md; do
     diff -u "$f" "$TMPDIR/<Name>-reference/$f"
   done
   ```

4. Эталон показывает экраны Starter. Сохраните каркас хоста: запуск, зависимости, debug-сокет, сопоставление маршрутов и экранов. Экраны перепишите под текущий Core приложения по [add-feature.md](add-feature.md). Соберите `AppDependencies` так же, как в других хостах.
5. Соберите новый хост, пройдите сценарии на нём и на CLI, сделайте снимки экранов. Для iOS и macOS сначала выполните `xcodegen`.
6. Удалите эталон.

## Убрать платформу

1. Удалите каталоги платформы из таблицы выше. `apple` и `desktop` общие: удаляйте их целиком, только если уходят обе платформы.
2. Найдите блоки платформы:

   ```sh
   grep -rn "reflex:if" --include='*' . | grep -w <платформа>
   ```

   Блок только этой платформы удалите вместе с маркерами. В блоке нескольких платформ уберите имя платформы из маркера.
3. Проверьте места без маркеров: таблицы и разделы README, строки `AGENTS.md`, задачу CI. Сравнение с эталоном без этой платформы показывает, что ещё поменять. Например, без Linux задача `linux` в CI называется `Linux · Core and CLI` и сама ставит Python.
4. `grep -rni <платформа> .` больше ничего не находит, кроме условной компиляции вроде `#if os(Windows)`. Соберите Core и пройдите сценарии на CLI и оставшихся хостах.
