# Таймер (BreakTimer)

Бесплатный **таймер перерыва, секундомер и часы** для macOS, iPhone/iPad и Android.
На macOS — компактное плавающее окно поверх всех окон (включая полноэкранный режим)
и часы с датой; на iPhone/iPad и Android — приложение с фоновыми уведомлениями.

![macOS 13+](https://img.shields.io/badge/macOS-13%2B-blue) ![iOS 17+](https://img.shields.io/badge/iOS-17%2B-lightgrey) ![Android 8+](https://img.shields.io/badge/Android-8%2B-green) ![License: MIT](https://img.shields.io/badge/License-MIT-green) [![Boosty](https://img.shields.io/badge/Boosty-поддержать-orange)](https://boosty.to/breaktimer)

**English:** A tiny floating break timer, stopwatch and clock for macOS (menu bar app,
always on top). Built with Swift/AppKit, no external dependencies. See [README.en.md](README.en.md).

**Инструкция:** [ИНСТРУКЦИЯ.md](ИНСТРУКЦИЯ.md) · [PDF-версия (3 стр.)](docs/instruction-ru.pdf)

## Возможности

- **Таймер перерыва** — плавающее окно без рамки поверх всех окон и рабочих столов.
  Пресеты: 1, 2, 5, 30, 60 минут; можно менять длительность на лету.
- **Секундомер** — запуск/пауза/сброс, автосброс после остановки.
- **Мини-режим** — только время и дата (компактное окно 184×77). Двойной клик
  разворачивает полный таймер, кнопка `⌃` или пункт меню сворачивает обратно.
- **Звук окончания** — синтезированный колокол (11 ударов, ~30 с), пока не нажмёшь
  на окно. Громкость и звук отключаются в меню.
- **Прозрачный фон** — режим «только цифры» (по умолчанию) или сплошная панель.
- **Часы и дата** — отображаются в окне и, при желании, отдельно.
- **Строка меню** — иконка ☕: продолжить/стоп, свернуть/развернуть, длительности,
  секундомер, прозрачный фон, звук, «Запускать при входе», выход.
- **Автозапуск при входе** — включается галочкой в меню (создаёт LaunchAgent
  `com.local.breaktimer`).
- **Настройки запоминаются** — позиция окна, длительность, режим, видимость и т.д.
- Окно не уезжает за границы экрана при изменении размера/подключении мониторов.

## Установка

1. Скачайте `dist/Таймер.app.zip` прямо из репозитория и распакуйте.
2. Переместите `Таймер.app` в папку «Программы» (или `~/Applications`).
3. Запустите. При первом запуске сборки без нотаризации macOS может попросить
   подтвердить запуск: **Правый клик → Открыть** (или «Системные настройки →
   Конфиденциальность и безопасность → Всё равно открыть»).

Сборка из исходников (см. ниже) ничем не отличается от релизной.

## Управление

| Действие | Что делает |
|---|---|
| Перетаскивание окна | Переместить окно (позиция запоминается) |
| Двойной клик по мини-окну | Развернуть полный таймер |
| Клик по цифрам во время сигнала | Выключить сигнал; второй клик — сброс |
| Кнопка `⌃` | Свернуть в мини-окно (часы и дата) |
| Кнопки длительности 1 / 2 / 5 / 30 / 60 | Запустить таймер на N минут (кнопки 1–5 в мини-окне, 30 и 60 — в полном) |
| Кнопка ⏱ | Режим секундомера |
| Иконка ☕ в строке меню | Все настройки и выход |

## Сборка

Нужны macOS 13+ и Xcode Command Line Tools (`xcode-select --install`).

```sh
./build.sh            # соберёт универсальный (arm64 + x86_64) Таймер.app в dist/
```

Скрипт компилирует `main.swift`, кладёт внутрь `Info.plist`, `resources/bell.wav`
и `resources/AppIcon.icns`, подписывает ad-hoc (`codesign -s -`) и пакует
`dist/Таймер.app.zip`. Для распространения в интернете сборку нужно подписать
Developer ID и нотаризовать (см. раздел ниже).

Ручная сборка:

```sh
swiftc -swift-version 5 -O -target arm64-apple-macos13.0 main.swift -o /tmp/t-arm64
swiftc -swift-version 5 -O -target x86_64-apple-macos13.0 main.swift -o /tmp/t-x86
lipo -create /tmp/t-arm64 /tmp/t-x86 -output BreakTimer
```

## Нотаризация (для продажи/распространения)

1. Нужен аккаунт **Apple Developer Program** ($99/год) и сертификат
   «Developer ID Application» в связке ключей.
2. Собрать с hardened runtime и подписать:
   `codesign --force --deep --options runtime --sign "Developer ID Application: …" Таймер.app`
3. Заархивировать (`ditto -c -k --keepParent Таймер.app Таймер.zip`) и отправить
   `xcrun notarytool submit Таймер.zip --keychain-profile <профиль> --wait`,
   затем `xcrun stapler staple Таймер.app`.

## Инструкция

Подробное руководство по всем версиям (таймер перерыва, секундомер, часы и дата,
меню macOS, звук и уведомления, решение проблем):
[**ИНСТРУКЦИЯ.md**](ИНСТРУКЦИЯ.md) и [**PDF** `docs/instruction-ru.pdf`](docs/instruction-ru.pdf).

## Версия для iPhone / iPad

В `ios/` лежит нативная SwiftUI-версия «Таймера» (iOS 17+): таймер перерыва,
секундомер, звонок, локальные уведомления, часы и дата. Сборка — через Xcode
(см. [`ios/README.md`](ios/README.md)).

Готовая сборка — [`ios/dist/Timer-iOS-1.0-unsigned.ipa`](ios/dist/Timer-iOS-1.0-unsigned.ipa)
(неподписанная: для установки на iPhone нужна подпись своим Apple ID через Xcode,
AltStore или Sideloadly; для публикации в App Store нужен Apple Developer Program).

## Версия для Android

В `android/` лежит нативная версия для Android (Java, без внешних зависимостей):
таймер перерыва с пресетами 1/2/5/30/60 минут, секундомер, колокол, уведомление
при окончании в фоне, тёмный интерфейс. Готовая сборка —
[`android/dist/Timer-android-20.0.apk`](android/dist/Timer-android-20.0.apk)
(подписана отладочным ключом). Подробности и инструкция по установке —
[`android/README.md`](android/README.md).

## Структура

```
main.swift               исходник macOS-версии (Swift/AppKit, без зависимостей)
Info.plist               метаданные бандла
resources/bell.wav       звук колокола (синтез)
resources/AppIcon.icns   иконка приложения
tools/make_bell.py       генератор bell.wav
tools/make_icon.py       генератор иконки
build.sh                 сборка + упаковка
ios/                     iPhone/iPad-версия (SwiftUI, Xcode)
android/                 Android-версия (Java, APK без Gradle)
ИНСТРУКЦИЯ.md            инструкция по всем версиям
docs/instruction-ru.pdf  инструкция в PDF (3 стр.)
CHANGELOG.md             история версий
```

## Поддержать проект

Проект бесплатный и открытый — все версии (macOS, iPhone/iPad, Android). Если хочется поддержать разработку — донат можно отправить на Boosty: **[boosty.to/BreakTimer](https://boosty.to/breaktimer)** (или нажмите кнопку «Поддержать проект» на странице Boosty). Ссылка на Boosty находится только в README и описании, внутри приложений её нет. Издатель и сборка: **Елена Ленская**.

## Лицензия

[MIT](LICENSE) © 2026 BreakTimer contributors.
