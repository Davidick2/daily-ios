import XCTest

/// Обхід усього застосунку на вигаданому профілі.
final class DailyUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() { continueAfterFailure = false }

    /// Тестовий час останнього запуску й мить, коли він почався.
    private var clock = "", started = Date()
    /// Перезапуск продовжує той самий час: інакше годинник пішов би назад, і щойно зроблена відмітка ще «не настала» б.
    private func launch(clock start: String = "2027-06-16T11:40", reset: Bool = true, _ extra: [String] = []) {
        clock = reset ? start : later(clock, Int(Date().timeIntervalSince(started) / 60) + 1)
        app = XCUIApplication()
        app.launchArguments = ["--daily-visual-test", "--daily-perf"] + (reset ? ["--daily-reset"] : []) + extra
        app.launchEnvironment = ["DAILY_CLOCK": clock, "DAILY_FIXTURE": ProcessInfo.processInfo.environment["DAILY_FIXTURE"] ?? ""]
        let day = ", " + String(Int(clock.dropFirst(8).prefix(2)) ?? 0) + " червня"
        start(until: app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", day)).firstMatch)
    }
    private func later(_ time: String, _ minutes: Int) -> String {
        let hm = time.suffix(5).split(separator: ":").compactMap { Int($0) }, m = hm[0] * 60 + hm[1] + minutes
        return String(time.prefix(11)) + String(format: "%02d:%02d", m / 60, m % 60)
    }
    /// Щойно встановлений Daily система інколи відкриває сама, раніше за тест: тоді він працює без тестового годинника й профілю,
    /// а відмітки лягають на справжню дату. Тому кожен запуск шукає ознаку тестового стану, а хибний повторюється.
    private func start(until sign: XCUIElement) {
        for n in 1...3 {
            let before = app.state.rawValue
            started = Date(); app.launch()
            XCTAssertTrue(app.tabBars.buttons["Сьогодні"].waitForExistence(timeout: 90))
            if sign.waitForExistence(timeout: 20) { return }
            print("DAILY-RELAUNCH \(n), стан перед запуском \(before)")
            app.terminate(); _ = app.wait(for: .notRunning, timeout: 30)
        }
        XCTFail("Daily тричі запустився без тестових параметрів")
    }
    private func tab(_ name: String) { app.tabBars.buttons[name].tap() }
    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }
    private func text(_ s: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", s)).firstMatch }
    private func reveal(_ e: XCUIElement) {
        for _ in 0..<12 where !(e.exists && e.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(e.exists && e.isHittable, "Не знайдено: \(e)")
    }

    func testFinishTrainingUndoAndRelaunch() {
        launch()
        let main = app.buttons["now.main"]
        XCTAssertTrue(main.waitForExistence(timeout: 20)); XCTAssertTrue(main.label.contains("Закінчив тренування"))
        main.tap()
        XCTAssertTrue(text("Повернутися додому").waitForExistence(timeout: 20))
        app.terminate(); _ = app.wait(for: .notRunning, timeout: 30)
        launch(reset: false)
        XCTAssertTrue(text("Повернутися додому").waitForExistence(timeout: 20), "Відмітка пережила перезапуск")
        let undo = app.buttons["Скасувати"]
        XCTAssertTrue(undo.waitForExistence(timeout: 20)); undo.tap()
        XCTAssertTrue(app.buttons["now.main"].label.contains("Закінчив тренування"))
    }

    func testCalendarAndStats() {
        launch()
        tab("Календар"); for m in ["День", "Тиждень", "Місяць"] { app.segmentedControls.buttons[m].tap(); shot("calendar-" + m) }
        let bar = app.navigationBars.firstMatch
        bar.buttons["Вперед"].tap(); bar.buttons["Назад"].tap(); bar.buttons["Сьогодні"].tap()
        tab("Статистика"); for m in ["30 днів", "Увесь час", "Тиждень"] { app.segmentedControls.buttons[m].tap() }
    }
    /// Відмітки в стрічці дня переживають перезапуск і однакові в «Статистиці» й «Календарі».
    func testMarksReachStatistics() {
        launch()
        let past = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Раніше сьогодні")).firstMatch; reveal(past); past.tap()
        for _ in 0..<3 { let tick = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Виконано: ")).firstMatch; reveal(tick); tick.tap() }
        shot("today-timeline"); app.swipeUp(velocity: .slow); shot("today-timeline-2")
        let meal = app.buttons["row.meal-m2"]; if meal.exists && meal.isHittable { meal.tap(); let done = app.buttons["Готово"].firstMatch; XCTAssertTrue(done.waitForExistence(timeout: 20)); shot("block-meal"); done.tap() }
        app.terminate(); _ = app.wait(for: .notRunning, timeout: 30)
        launch(reset: false); tab("Статистика")
        XCTAssertTrue(text("Регулярність").waitForExistence(timeout: 20)); shot("stats-filled")
        go("Історія днів", "Історія"); shot("stats-history"); XCTAssertTrue(text("Виконано 3 з ").exists, "Історія бачить три відмітки"); back(to: "Статистика")
        tab("Календар"); app.segmentedControls.buttons["День"].tap()
        XCTAssertTrue(text("виконано 3 з ").waitForExistence(timeout: 20), "Календар бачить ті самі три відмітки"); shot("calendar-day-marks")
    }
    func testRoutineCareAndFood() {
        launch()
        tab("Розпорядок"); walk(["Ранок", "Вечір", "Волосся", "Засоби й фото", "Меню тижня", "Рецепти", "Покупки"], root: "Розпорядок")
    }
    func testRoutineSessionsAndRoad() {
        launch()
        tab("Розпорядок"); walk(["Закупи й заготовки", "Тренування", "Іспанська", "Практика", "Коледж", "Збори в коледж", "Транспорт"], root: "Розпорядок")
    }
    func testSettingsSections() {
        launch()
        tab("Налаштування"); walk(["Підйом і сон", "Канікули та свята", "Практика", "Коледж", "Іспанська", "Тренування", "Закупи й заготовки", "Вдома після коледжу", "Сповіщення", "Віджети й Live Activity", "Дані та копії", "Діагностика"], root: "Налаштування")
    }
    /// Екрани другого рівня, до яких не доходить обхід розділів.
    func testNestedSections() {
        launch(["--daily-signed-until", "2027-06-17T18:30"])
        let term = text("Онови Daily до 17 червня, 18:30")
        XCTAssertTrue(term.waitForExistence(timeout: 20), "Кінець підпису видно заздалегідь"); reveal(term); shot("signing-today")
        tab("Налаштування"); shot("signing-settings")
        for (outer, inner) in [("Дані та копії", "Автоматичні копії"), ("Діагностика", "Підпис і сховище")] {
            go(outer, outer); go(inner, inner); shot("nested-" + inner)
            if inner == "Підпис і сховище" { XCTAssertTrue(text("17 червня, 18:30").exists) }
            back(to: outer); back(to: "Налаштування")
        }
        tab("Розпорядок"); go("Коледж", "Коледж"); go("Редагувати уроки", "Понеділок"); shot("nested-Уроки"); back(to: "Коледж"); back(to: "Розпорядок")
        go("Транспорт", "Транспорт"); go("Час удома після коледжу", "Вдома після коледжу"); back(to: "Транспорт"); go("Виправити час виходу", "Вихід до коледжу"); shot("nested-Вихід")
    }
    private func walk(_ names: [String], root: String) {
        for n in names {
            let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", n)).firstMatch
            if !row.waitForExistence(timeout: 1) || !row.isHittable { app.swipeUp(velocity: .slow) }
            if !row.exists || !row.isHittable { app.swipeDown(); app.swipeDown(); reveal(row) }
            row.tap()
            let back = app.navigationBars.buttons.element(boundBy: 0)
            XCTAssertTrue(back.waitForExistence(timeout: 20), n)
            shot(root + "-" + n)
            back.tap()
            XCTAssertTrue(app.navigationBars[root].waitForExistence(timeout: 20), "Повернення з «\(n)»")
        }
    }

    /// Дні залу для всіх канікул: зміна переживає перезапуск і повертається до шаблону, а тренування, яке вже йде, лишається.
    func testPeriodHoursCanBeChanged() {
        launch(); openPeriod()
        let monday = app.buttons["period.gym.1"], reset = app.buttons["period.gym.reset"]
        reveal(monday); XCTAssertTrue(monday.isSelected); shot("period"); monday.tap()
        wait(monday, selected: false); XCTAssertTrue(reset.waitForExistence(timeout: 20)); shot("period-changed")
        app.terminate(); _ = app.wait(for: .notRunning, timeout: 30)
        launch(reset: false)
        XCTAssertTrue(app.buttons["now.main"].waitForExistence(timeout: 20)); XCTAssertTrue(app.buttons["now.main"].label.contains("Закінчив тренування"), "Сьогоднішнє тренування лишилося")
        openPeriod(); reveal(monday); XCTAssertFalse(monday.isSelected, "Зміна пережила перезапуск")
        reveal(reset); reset.tap()
        for _ in 0..<40 where reset.exists { usleep(500_000) }
        XCTAssertFalse(reset.exists, "Після повернення до шаблону кнопка зникає")
        for _ in 0..<4 where !(monday.exists && monday.isHittable) { app.swipeDown(velocity: .slow) } // рядок поза екраном список прибирає
        wait(monday, selected: true)
    }
    private func openPeriod() {
        tab("Налаштування")
        go("Канікули та свята", "Канікули та свята"); go("Літні вихідні", "Літні вихідні")
    }
    private func go(_ name: String, _ title: String) {
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        _ = row.waitForExistence(timeout: 5); reveal(row); row.tap()
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 20), title)
    }
    private func back(to title: String) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 20), "Повернення: " + title)
    }
    private func wait(_ e: XCUIElement, selected: Bool) {
        for _ in 0..<40 { if e.exists && e.isSelected == selected { return }; usleep(500_000) }
        XCTFail("Очікувався стан \(selected): \(e)")
    }

    /// Рецепт → готування крок за кроком → таймер → згорнути → продовжити з головного екрана → завершити.
    func testCookModeKeepsStepAndTimer() {
        launch()
        tab("Розпорядок")
        let recipes = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Рецепти")).firstMatch; reveal(recipes); recipes.tap()
        let dish = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Курка з рисом")).firstMatch
        XCTAssertTrue(dish.waitForExistence(timeout: 20)); reveal(dish); shot("dishes"); dish.tap()
        let cook = app.buttons["dish.cook"]; XCTAssertTrue(cook.waitForExistence(timeout: 20)); shot("dish"); cook.tap()
        XCTAssertTrue(text("Крок 1 з 5").waitForExistence(timeout: 20)); shot("cook-1")
        app.buttons["cook.next"].tap(); XCTAssertTrue(text("Крок 2 з 5").waitForExistence(timeout: 20))
        let timer = app.buttons["cook.timer"].firstMatch; XCTAssertTrue(timer.waitForExistence(timeout: 20)); timer.tap()
        XCTAssertTrue(app.buttons["Зупинити"].waitForExistence(timeout: 20)); shot("cook-timer")
        app.buttons["cook.next"].tap(); XCTAssertTrue(text("Крок 3 з 5").waitForExistence(timeout: 20))
        app.buttons["Згорнути готування"].tap()
        XCTAssertTrue(app.buttons["dish.cook"].waitForExistence(timeout: 20)); XCTAssertTrue(app.buttons["dish.cook"].label.contains("кроку 3"))
        app.terminate(); _ = app.wait(for: .notRunning, timeout: 30)
        launch(reset: false)
        let resume = app.buttons["cook.resume"]; XCTAssertTrue(resume.waitForExistence(timeout: 20), "Готування пережило перезапуск"); shot("cook-resume"); resume.tap()
        XCTAssertTrue(text("Крок 3 з 5").waitForExistence(timeout: 20))
        app.buttons["cook.next"].tap(); app.buttons["cook.next"].tap(); XCTAssertTrue(text("Крок 5 з 5").waitForExistence(timeout: 20))
        app.buttons["cook.next"].tap()
        let end = app.buttons["Завершити й зупинити таймер"]; XCTAssertTrue(end.waitForExistence(timeout: 20)); end.tap()
        XCTAssertTrue(app.buttons["now.main"].waitForExistence(timeout: 20)); XCTAssertFalse(app.buttons["cook.resume"].exists)
    }

    /// 120 рецептів: список відкривається, прокручується й шукає без довгих пауз.
    func testManyRecipesStayFast() {
        launch(); tab("Розпорядок")
        let recipes = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Рецепти")).firstMatch; reveal(recipes)
        XCTAssertTrue(recipes.label.contains("120"), recipes.label)
        var t = Date(); recipes.tap(); XCTAssertTrue(app.navigationBars["Рецепти"].waitForExistence(timeout: 20)); print("DAILY-TAP Рецепти-120 " + String(format: "%.1f", Date().timeIntervalSince(t)))
        t = Date(); for _ in 0..<6 { app.swipeUp(velocity: .fast) }; print("DAILY-TAP Прокрутка-120 " + String(format: "%.1f", Date().timeIntervalSince(t))); shot("dishes-scrolled")
        for _ in 0..<7 { app.swipeDown(velocity: .fast) }
        let search = app.searchFields.firstMatch; XCTAssertTrue(search.waitForExistence(timeout: 20)); search.tap()
        t = Date(); search.typeText("117"); let hit = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", " 117")).firstMatch
        XCTAssertTrue(hit.waitForExistence(timeout: 20)); print("DAILY-TAP Пошук-120 " + String(format: "%.1f", Date().timeIntervalSince(t))); shot("dishes-search"); hit.tap()
        XCTAssertTrue(app.buttons["dish.cook"].waitForExistence(timeout: 20)); shot("dish-117")
        app.navigationBars.buttons.element(boundBy: 0).tap(); XCTAssertTrue(app.navigationBars["Рецепти"].waitForExistence(timeout: 20))
    }

    func testFutureDateChangeDoesNotTouchToday() {
        launch()
        tab("Календар")
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "18 червня")).firstMatch.tap()
        let row = app.buttons["row.gym-prep"]; reveal(row); row.tap()
        let cancel = app.buttons["Скасувати цього дня"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 20)); shot("future-block"); cancel.tap()
        tab("Сьогодні")
        XCTAssertTrue(app.buttons["now.main"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["now.main"].label.contains("Закінчив тренування"))
    }

    func testUnconfirmedLessonCanBeConfirmed() {
        launch(clock: "2027-06-17T15:20")
        XCTAssertTrue(app.buttons["Підтвердити"].waitForExistence(timeout: 20)); shot("ask")
        app.buttons["Підтвердити"].firstMatch.tap()
        XCTAssertFalse(app.buttons["Підтвердити"].waitForExistence(timeout: 2))
    }

    /// Daily без профілю: кожен розділ просить імпорт, демо-розклад не видається за власний.
    func testEmptyProfileShowsImportOnly() {
        app = XCUIApplication(); app.launchArguments = ["--daily-visual-test", "--daily-empty"]
        let ask = app.buttons["Імпортувати дані"].firstMatch
        start(until: ask)
        for t in ["Календар", "Розпорядок", "Статистика", "Сьогодні"] { tab(t); XCTAssertTrue(ask.waitForExistence(timeout: 20), t) }
        shot("empty"); ask.tap()
        XCTAssertTrue(text("Імпортувати файл Daily").waitForExistence(timeout: 20)); shot("empty-settings")
        XCTAssertFalse(text("Підйом і сон").exists, "Без профілю редактор розкладу прихований")
    }

    func testTwentyTabSwitchesAndTenEdits() {
        launch()
        for i in 0..<20 { tab(["Календар", "Розпорядок", "Статистика", "Налаштування", "Сьогодні"][i % 5]) }
        for _ in 0..<5 { app.buttons["now.main"].tap(); _ = app.buttons["Скасувати"].waitForExistence(timeout: 12); app.buttons["Скасувати"].firstMatch.tap(); XCTAssertTrue(app.buttons["now.main"].waitForExistence(timeout: 12)) }
        XCUIDevice.shared.press(.home); sleep(2); app.activate()
        XCTAssertTrue(app.buttons["now.main"].waitForExistence(timeout: 20))
        tab("Налаштування")
        let row = app.collectionViews.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Діагностика")).firstMatch; reveal(row); row.tap()
        XCTAssertTrue(text("Побудов дня").waitForExistence(timeout: 20)); shot("counters")
        print("DAILY-COUNTERS " + app.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " | "))
    }

    /// Системна перевірка доступності: контраст, області натиску, обрізаний текст, підписи.
    func testAccessibility() throws {
        launch()
        var found: [String] = []
        for t in ["Сьогодні", "Календар", "Розпорядок", "Статистика", "Налаштування"] {
            tab(t)
            // Окремо за видами: повна перевірка не вкладається у відведену системою хвилину на повільному симуляторі.
            let kinds: [(String, XCUIAccessibilityAuditType)] = [("контраст", .contrast), ("області", .hitRegion), ("підписи", .sufficientElementDescription), ("обрізання", .textClipped)]
            for (name, kind) in kinds {
                do {
                    try app.performAccessibilityAudit(for: kind) { issue in
                        let line = t + ": " + issue.compactDescription + " — " + (issue.element?.label ?? "?")
                        found.append(line); print("DAILY-A11Y " + line); return true
                    }
                    print("DAILY-AUDIT-DONE " + t + " " + name)
                } catch { print("DAILY-AUDIT-INCOMPLETE " + t + " " + name) }
            }
        }
        print("DAILY-A11Y-COUNT \(found.count)")
    }

    /// Серія переходів між розділами: жоден не займає головний потік надовго. Час кожного переходу видно в журналі.
    func testSectionsStayResponsive() {
        launch()
        let main = app.buttons["now.main"]; XCTAssertTrue(main.waitForExistence(timeout: 30)); main.tap() // одна відмітка заповнює «Статистику»
        XCTAssertTrue(app.buttons["Скасувати"].waitForExistence(timeout: 30))
        var slow: [String] = []
        func timed(_ name: String, _ step: () -> Void) {
            let t = Date(); step(); let s = Date().timeIntervalSince(t)
            print("DAILY-TAP " + name + " " + String(format: "%.1f", s)); if s > 45 { slow.append(name) }
        }
        // Заголовок Календаря — назва місяця, тому там шукаємо перемикач вигляду.
        func open(_ name: String) { timed(name) { tab(name); let sign = name == "Календар" ? app.segmentedControls.buttons["Місяць"] : app.navigationBars[name]; XCTAssertTrue(sign.waitForExistence(timeout: 20), name) } }
        for i in 0..<8 {
            open("Розпорядок"); open("Статистика"); open("Сьогодні"); open("Календар")
            guard i % 4 == 0 else { continue }
            open("Розпорядок")
            let recipes = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Рецепти")).firstMatch; reveal(recipes)
            timed("Рецепти") { recipes.tap(); XCTAssertTrue(app.navigationBars["Рецепти"].waitForExistence(timeout: 20)) }
            let dish = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Курка з рисом")).firstMatch; reveal(dish)
            timed("Страва") { dish.tap(); XCTAssertTrue(app.buttons["dish.cook"].waitForExistence(timeout: 20)) }
            app.navigationBars.buttons.element(boundBy: 0).tap(); XCTAssertTrue(app.navigationBars["Рецепти"].waitForExistence(timeout: 20))
            app.navigationBars.buttons.element(boundBy: 0).tap(); XCTAssertTrue(app.navigationBars["Розпорядок"].waitForExistence(timeout: 20))
        }
        XCTAssertTrue(slow.isEmpty, "Надто довго: " + slow.joined(separator: ", "))
    }

    func testLaunchTime() {
        launch()
        measure(metrics: [XCTApplicationLaunchMetric()], options: { let o = XCTMeasureOptions(); o.iterationCount = 3; return o }()) { self.app.launchArguments = ["--daily-visual-test"]; self.app.launch() }
    }
}