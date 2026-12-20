# Таймер для iPhone / iPad (iOS)

Нативная SwiftUI-версия «Таймера»: таймер перерыва с пресетами 1 / 2 / 5 / 30 / 60 минут,
секундомер, звонок колокола, локальные уведомления и оформление в стиле macOS-версии.

## Что умеет

- **Таймер перерыва** — выбор длительности (1, 2, 5, 30, 60 минут), старт / пауза /
  продолжить / сброс, круговой прогресс.
- **Секундомер** — старт / пауза / продолжить / сброс.
- **Уведомления** — при уходе в фон таймер продолжает считать по времени окончания,
  на окончание ставится локальное уведомление. При возврате в приложение состояние
  пересчитывается.
- **Звук** — синтезированный колокол (`bell.wav`, как в macOS-версии), включается /
  выключается кнопкой динамика.
- **Оформление** — тёмный фон, оранжевый прогресс, бирюзовые акценты, часы и дата.
- **Память настроек** — выбранная длительность и звук сохраняются.

Особенность iOS: плавающее окно поверх других приложений здесь недоступно,
поэтому в этой версии таймер живёт внутри приложения + уведомления.
В будущем можно добавить **Live Activity** (экран блокировки / Dynamic Island) и виджет.

## Сборка и запуск

Нужен **Xcode 16+** (бесплатно из Mac App Store). На Mac должны быть Xcode и iOS Simulator.

```sh
open ios/TimerIOS.xcodeproj
```

1. В Xcode выбери схему **TimerIOS** и симулятор iPhone (или подключённый iPhone).
2. Для запуска на своём iPhone в настройках таргета **Signing & Capabilities**:
   - **Team** — свой Apple ID (Personal Team);
   - **Bundle Identifier** — при конфликте поменяй `com.mandarinkal.timer` на свой.
3. Нажми **Run (⌘R)**.

Сборка из командной строки (после установки Xcode):

```sh
xcodebuild -project ios/TimerIOS.xcodeproj -scheme TimerIOS \
  -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO build
```

Для установки на iPhone нужна подпись Apple ID (Personal Team — 7 дней, потом переподписать)
или **Apple Developer Program ($99/год)** — тогда доступны TestFlight и App Store,
а также нотаризация macOS-версии.

## Установка готовой сборки (IPA)

В репозитории лежит неподписанная сборка `dist/Timer-iOS-1.0-unsigned.ipa`
(iOS 17+, arm64, версия 1.0). Она не устанавливается «как есть»: iPhone принимает
только подписанные приложения. Варианты:

- **Xcode** (как выше) — открыть `ios/TimerIOS.xcodeproj`, выбрать свой Apple ID
  в Signing & Capabilities и нажать Run (Personal Team, подпись действует 7 дней).
- **AltStore / Sideloadly** — установить IPA на Mac/ПК и подписать его своим
  Apple ID (тоже 7 дней, потом переподписать).
- **Apple Developer Program ($99/год)** — TestFlight и App Store.

Пересобрать IPA: `xcodebuild ... -sdk iphoneos -configuration Release CODE_SIGNING_ALLOWED=NO build`,
затем упаковать `TimerIOS.app` в `Payload/` → `Timer-iOS-1.0-unsigned.ipa`.

## Поддержать проект

Приложение бесплатное и открытое. Поддержать разработку можно донатом на Boosty:
**[boosty.to/BreakTimer](https://boosty.to/breaktimer)**. Ссылка на Boosty — только
в README и описании, внутри приложения её нет.

## Проверено на симуляторе (19.12.2026)

Xcode 27.3, iOS Simulator 27.3 (iPhone 17):

- `xcodebuild -project ios/TimerIOS.xcodeproj -scheme TimerIOS -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build` — **BUILD SUCCEEDED**;
- `-sdk iphoneos -configuration Release` (arm64, без подписи) — **BUILD SUCCEEDED**;
- UI-тесты `TimerIOSUITests` (запуск: `xcodebuild test -project ios/TimerIOS.xcodeproj -scheme TimerIOS -destination 'platform=iOS Simulator,name=iPhone 17'`) — **2 теста прошли**: старт/пауза/сброс таймера и секундомер; полный цикл 1 мин → окно «Пора сделать перерыв» → «Готово».

## Структура

```
ios/
  TimerIOS.xcodeproj/        проект Xcode (iOS 17+, iPhone + iPad)
  TimerIOS/
    TimerIOSApp.swift        точка входа SwiftUI
    TimerModel.swift         логика таймера, секундомера, звука, уведомлений
    ContentView.swift        интерфейс
    Assets.xcassets/         иконка и акцентный цвет
    bell.wav                 звук колокола (из macOS-версии)
  TimerIOSUITests/           UI-тесты (XCUITest)
  dist/Timer-iOS-1.0-unsigned.ipa  неподписанная сборка (iOS 17+, arm64)
```

Инструкция: [`../ИНСТРУКЦИЯ.md`](../ИНСТРУКЦИЯ.md) · [`../docs/instruction-ru.pdf`](../docs/instruction-ru.pdf)

## Что следующим шагом

- Подписать сборку своим Apple ID (Xcode → Signing & Capabilities → Team) и установить на iPhone.
- Live Activity / Dynamic Island для таймера на экране блокировки.
- Виджет на домашний экран.
