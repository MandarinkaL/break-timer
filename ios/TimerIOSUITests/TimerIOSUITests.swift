import XCTest

final class TimerIOSUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launchApp(minutes: Int = 5) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-timerMinutes", "\(minutes)"]
        app.launch()
        return app
    }

    /// Проверяет основной сценарий: старт/пауза/сброс таймера перерыва и секундомер.
    func testTimerAndStopwatch() throws {
        let app = launchApp(minutes: 5)

        // Стартовый экран: 5 минут и кнопка «Старт».
        let start = app.buttons["Старт"]
        XCTAssertTrue(start.waitForExistence(timeout: 10), "Кнопка «Старт» не найдена")
        XCTAssertTrue(app.staticTexts["05:00"].exists, "Начальное время 05:00 не показано")

        // Старт таймера — кнопка меняется на «Пауза», время уменьшается.
        start.tap()
        let pause = app.buttons["Пауза"]
        XCTAssertTrue(pause.waitForExistence(timeout: 5), "Таймер не запустился")
        sleep(3)
        let countdown = app.staticTexts.matching(
            NSPredicate(format: "label MATCHES '04:5[0-9]'")
        ).firstMatch
        XCTAssertTrue(countdown.waitForExistence(timeout: 4), "Отсчёт таймера не идёт")

        // Пауза — кнопка «Продолжить».
        pause.tap()
        XCTAssertTrue(app.buttons["Продолжить"].waitForExistence(timeout: 4), "Пауза не сработала")

        // Сброс — снова 05:00 и «Старт».
        app.buttons["Сброс"].tap()
        XCTAssertTrue(app.staticTexts["05:00"].waitForExistence(timeout: 4), "Сброс не вернул 05:00")
        XCTAssertTrue(app.buttons["Старт"].waitForExistence(timeout: 4), "После сброса нет кнопки «Старт»")

        // Переключение на секундомер и запуск.
        app.buttons["Секундомер"].tap()
        let swStart = app.buttons["Старт"]
        XCTAssertTrue(swStart.waitForExistence(timeout: 4), "Секундомер не открылся")
        swStart.tap()
        XCTAssertTrue(app.buttons["Пауза"].waitForExistence(timeout: 4), "Секундомер не запустился")
        sleep(3)
        let swTime = app.staticTexts.matching(
            NSPredicate(format: "label MATCHES '00:0[1-9]'")
        ).firstMatch
        XCTAssertTrue(swTime.waitForExistence(timeout: 4), "Секундомер не отсчитывает время")
    }

    /// Проверяет полный цикл: пресет 1 минута, окончание, окно «Пора сделать перерыв», «Готово».
    func testOneMinuteBreakFinishes() throws {
        let app = launchApp(minutes: 5)

        // Разрешение на уведомления (если системный запрос появится).
        addUIInterruptionMonitor(withDescription: "Уведомления") { alert in
            for title in ["Разрешить", "Allow", "OK"] {
                if alert.buttons[title].exists {
                    alert.buttons[title].tap()
                    return true
                }
            }
            return false
        }

        let preset = app.buttons["preset-1"]
        XCTAssertTrue(preset.waitForExistence(timeout: 10), "Пресет 1 мин не найден")
        preset.tap()
        app.tap() // показать/закрыть возможный системный запрос
        XCTAssertTrue(app.buttons["Пауза"].waitForExistence(timeout: 5), "Таймер на 1 мин не запустился")
        XCTAssertTrue(app.staticTexts["01:00"].exists || app.staticTexts["00:59"].exists,
                      "Не показано время 01:00 пресета 1 мин")

        // Ждём окончания минуты и появления окна окончания.
        let done = app.buttons["Готово"]
        XCTAssertTrue(done.waitForExistence(timeout: 80), "Таймер не завершился / нет окна «Пора сделать перерыв»")
        XCTAssertTrue(app.staticTexts["Пора сделать перерыв"].exists, "Нет заголовка окна окончания")
        XCTAssertTrue(app.buttons["Ещё раз"].exists, "Нет кнопки «Ещё раз»")

        done.tap()
        XCTAssertTrue(app.buttons["Старт"].waitForExistence(timeout: 5), "После «Готово» нет кнопки «Старт»")
        XCTAssertTrue(app.staticTexts["01:00"].waitForExistence(timeout: 5), "После «Готово» таймер не сброшен в 01:00")
    }
}
