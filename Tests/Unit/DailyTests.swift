import UIKit
import XCTest
@testable import Daily

/// Перевірки Swift-частини на вигаданому профілі. Час задає DAILY_CLOCK=2027-06-16T11:40 (середа, вигадані канікули).
final class DailyTests: XCTestCase {
    private var e: Engine { Engine.shared }
    private let today = "2027-06-16"

    private func fixture() throws -> [String: Any] {
        let path = try XCTUnwrap(ProcessInfo.processInfo.environment["DAILY_FIXTURE"], "Потрібен вигаданий профіль")
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as? [String: Any])
    }
    private func package(_ cfg: [String: Any]) -> String { Engine.json(["type": "daily.defaults", "version": "3.0", "cfg": cfg, "photos": [String: String](), "replacePaths": [String]()] as [String: Any]) }

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCTAssertEqual(DailyFormat.key(DailyClock.now), today, "Тести розраховані на вигадану дату")
        let r = e.importText(package(try fixture()))
        XCTAssertEqual(r?.ok, true, r?.err ?? "")
        e.resetAll(); XCTAssertTrue(e.save())
    }

    func testVacationIsAppliedAutomatically() {
        XCTAssertTrue(e.hasPersonalData)
        XCTAssertEqual(e.mode()?.kind, "vacation")
        XCTAssertEqual(e.sleep(today)?.wake, "09:20")
        XCTAssertEqual(e.now()?.id, "gym")
        XCTAssertEqual(e.now()?.mainAction?.id, "finish")
        XCTAssertEqual(e.sleep("2027-06-28").map { $0.wake != "09:20" }, true, "Після канікул діє інший режим")
    }

    func testOverduePlanShowsNoStaleTime() throws {
        let gym = try XCTUnwrap(e.day(today)?.blocks.first { $0.id == "gym" })
        let running = try XCTUnwrap(e.view(DailyFormat.date(today, minute: Int(gym.planEnd) - 5)))
        XCTAssertFalse(running.overdue); XCTAssertEqual(WidgetFocus(running).caption, "до кінця"); XCTAssertEqual(running.next?.at.isEmpty, false)
        let late = try XCTUnwrap(e.view(DailyFormat.date(today, minute: Int(gym.planEnd) + 5)))
        XCTAssertEqual(late.id, "gym"); XCTAssertTrue(late.overdue)
        XCTAssertEqual(WidgetFocus(late).caption, "план минув"); XCTAssertNil(WidgetFocus(late).end); XCTAssertEqual(late.next?.at, "")
    }

    func testShortTexts() {
        XCTAssertEqual(DailyFormat.fullDate("2026-12-18"), "18 грудня 2026"); XCTAssertEqual(DailyFormat.fullDate("вчора"), "вчора")
        XCTAssertTrue(DailyFormat.span(DailyFormat.date("2026-12-21"), DailyFormat.date("2026-12-27")).hasPrefix("21–27 "))
        XCTAssertTrue(DailyFormat.span(DailyFormat.date("2026-12-28"), DailyFormat.date("2027-01-03")).contains(" – 3 "))
        XCTAssertEqual(DailyFormat.glue("Смаж 5–6 хв, додай 180 г рису"), "Смаж 5\u{2060}–\u{2060}6\u{00A0}хв, додай 180\u{00A0}г рису")
        XCTAssertEqual(DailyFormat.glue("2 хвилини"), "2 хвилини")
    }

    func testForecastEqualsTheActualNextDay() throws {
        for i in 0..<45 {
            let k = shiftKey(today, i), s = try XCTUnwrap(e.sleep(k)), next = try XCTUnwrap(e.day(shiftKey(k, 1)))
            XCTAssertEqual(s.nextWake, DailyFormat.hm(next.wakeMs), k)
            XCTAssertEqual(s.nextWake, e.sleep(shiftKey(k, 1))?.wake, k)
        }
    }

    func testCacheNeverShowsTheOldPlan() throws {
        let before = try XCTUnwrap(e.now())
        XCTAssertEqual(before, e.now())
        let calls = DailyPerf.shared.calls
        for _ in 0..<50 { _ = e.now(); _ = e.day(today); _ = e.asks(); _ = e.mode() }
        XCTAssertLessThanOrEqual(DailyPerf.shared.calls - calls, 3, "Повторні перемальовування не викликають рушій")
        e.applyAction(ActionSpec(id: "finish", arg: "gym"), at: DailyClock.now)
        XCTAssertNotEqual(e.now()?.id, "gym")
        XCTAssertEqual(e.day(today)?.blocks.first { $0.id == "gym" }?.isDone, true)
        XCTAssertEqual(e.day(today)?.blocks.first { $0.id == "gym-home" }?.s, 700)
    }

    func testWritesAndWidgetReloadsOnlyWhenNeeded() {
        XCTAssertTrue(e.save())
        let w = DailyPerf.shared.writes, r = DailyPerf.shared.widgetReloads
        for _ in 0..<5 { XCTAssertTrue(e.save()) }
        XCTAssertEqual(DailyPerf.shared.writes, w)
        e.shopMark("demo", "bought"); XCTAssertTrue(e.save())
        XCTAssertEqual(DailyPerf.shared.writes, w + 1)
        XCTAssertEqual(DailyPerf.shared.widgetReloads, r, "Покупки не видно у віджеті")
        e.applyAction(ActionSpec(id: "finish", arg: "gym"), at: DailyClock.now)
        XCTAssertEqual(DailyPerf.shared.widgetReloads, r + 1)
    }

    func testImportTwiceKeepsMarksAndLaterFixes() throws {
        e.applyAction(ActionSpec(id: "finish", arg: "gym"), at: DailyClock.now)
        XCTAssertEqual(e.set("app.theme", "dark")?.ok, true)
        XCTAssertEqual(e.setDay("2027-06-18", "wake", "10:10")?.ok, true)
        XCTAssertTrue(e.save())
        let text = package(try fixture())
        for _ in 0..<2 {
            let r = e.importText(text)
            XCTAssertEqual(r?.ok, true, r?.err ?? ""); XCTAssertEqual(r?.conflicts ?? [], [])
            XCTAssertEqual(e.string("app.theme"), "dark")
            XCTAssertEqual(e.sleep("2027-06-18")?.wake, "10:10")
            XCTAssertEqual(e.day(today)?.blocks.first { $0.id == "gym" }?.isDone, true)
            XCTAssertEqual(e.ranges().filter { $0.kind == "vacation" }.count, 2)
        }
    }

    func testImportReportsAConflictAndKeepsMine() throws {
        XCTAssertEqual(e.set("week.wake.1", "07:45")?.ok, true); XCTAssertTrue(e.save())
        var cfg = try fixture(); var week = cfg["week"] as! [String: Any], wake = week["wake"] as! [String: Any]
        wake["1"] = "07:05"; week["wake"] = wake; cfg["week"] = week
        let r = e.importText(package(cfg))
        XCTAssertEqual(r?.conflicts?.contains { $0.path == "week.wake.1" && $0.mine == "07:45" && $0.plan == "07:05" }, true)
        XCTAssertEqual(e.string("week.wake.1"), "07:45")
        XCTAssertEqual(e.resetPath("week.wake.1")?.ok, true)
        XCTAssertEqual(e.string("week.wake.1"), "07:05")
    }

    /// Години всього періоду: зал, який уже йде, і минулі дні лишаються, решта змінюється, повернення до шаблону не лишає сліду.
    func testPeriodHoursChangeFromToday() throws {
        let from = "2027-06-14", start = e.exportText(), plan = try XCTUnwrap(e.rangePlan(from))
        XCTAssertEqual(plan.gym.filter(\.on).map(\.dow), [1, 3, 5]); XCTAssertEqual(plan.wake, "09:20"); XCTAssertFalse(plan.past); XCTAssertEqual(plan.chores.map(\.id), ["shopping", "mealprep"])
        let calls = DailyPerf.shared.calls
        for _ in 0..<20 { _ = e.rangePlan(from); _ = e.resetSleep(today, "range", "wake", apply: false) }
        XCTAssertLessThanOrEqual(DailyPerf.shared.calls - calls, 2, "Повторне перемальовування екрана не викликає рушій")
        let gym = { (k: String) in self.e.day(k)?.edit.gym ?? [] }
        let r = e.setRange(from, "gym", ["1": ["15:00", "16:30", "Нове"], "3": ["15:00", "16:30", "Нове"]])
        XCTAssertEqual(r?.ok, true, r?.err ?? ""); XCTAssertEqual(r?.msg?.hasPrefix("Діє з 17 червня"), true, r?.msg ?? "")
        for (k, v) in [(from, "11:00"), (today, "11:00"), ("2027-06-21", "15:00"), ("2027-06-23", "15:00"), ("2027-06-18", "11:00")] { XCTAssertEqual(gym(k).first, v, k) }
        XCTAssertTrue(e.save()); e.load(); XCTAssertEqual(gym("2027-06-21"), ["15:00", "16:30"], "Зміна пережила перезапуск"); XCTAssertEqual(gym(from), ["11:00", "12:30"])
        XCTAssertEqual(e.setRange(from, "gym", ["2": ["11:00", "12:30", "Нове"], "5": NSNull()])?.ok, true)
        XCTAssertEqual(e.rangePlan(from)?.gym.filter(\.on).map(\.dow).sorted(), [1, 2, 3]); XCTAssertEqual(gym("2027-06-18"), []); XCTAssertEqual(gym("2027-06-22"), ["11:00", "12:30"])
        XCTAssertEqual(e.setRange(from, "shopping", ["day": -1])?.ok, true); XCTAssertEqual(e.day("2027-06-19")?.blocks.contains { $0.id == "shopping" }, false)
        XCTAssertEqual(e.setSleep(today, "range", "wake", "08:50")?.ok, true); XCTAssertEqual(e.sleep(today)?.wake, "09:20"); XCTAssertEqual(e.sleep(today)?.rangeWake, "08:50"); XCTAssertEqual(e.sleep("2027-06-24")?.wake, "08:50")
        let bad = e.setRange(from, "gym", ["1": ["12:00", "11:00"]]); XCTAssertEqual(bad?.ok, false); XCTAssertEqual(bad?.err?.isEmpty, false)
        for what in ["gym", "shopping"] { XCTAssertEqual(e.resetRange(from, what)?.ok, true, what) }
        XCTAssertEqual(e.resetSleep(today, "range", "wake", apply: true)?.ok, true)
        let a = try JSONSerialization.jsonObject(with: Data(start.utf8)) as? NSDictionary, b = try JSONSerialization.jsonObject(with: Data(e.exportText().utf8)) as? NSDictionary
        let changes = { (x: NSDictionary?) in try XCTUnwrap((x?["backup"] as? NSDictionary)?["cfg"] as? NSDictionary) }
        XCTAssertEqual(try changes(a), try changes(b), "Після повернення не лишається власних змін"); XCTAssertEqual(gym("2027-06-21"), ["11:00", "12:30"])
        XCTAssertNil(e.rangePlan("2027-08-02"), "Період без шаблону власних годин не має")
    }

    /// Фактичний підйом — окремий факт дня: плановий час і нагадування від нього не змінюються.
    func testActualWakeIsSeparateFromThePlan() throws {
        XCTAssertEqual(e.sleep(today)?.woke, "")
        XCTAssertEqual(e.setDay(today, "woke", "10:05")?.ok, true)
        XCTAssertEqual(e.sleep(today)?.woke, "10:05"); XCTAssertEqual(e.sleep(today)?.wake, "09:20"); XCTAssertEqual(e.day(today)?.edit.wake, "09:20")
        XCTAssertEqual(e.day(today)?.blocks.first { $0.id == "wake" }?.s, 605)
        XCTAssertNotEqual(e.setDay(today, "woke", "18:00")?.ok, true)
        XCTAssertEqual(e.setDay(today, "woke", NSNull())?.ok, true); XCTAssertEqual(e.sleep(today)?.woke, "")
    }

    func testBrokenFilesChangeNothing() throws {
        let before = e.exportText()
        for bad in ["", "{", "[]", "{\"type\":\"daily.defaults\"}", "{\"type\":\"daily.defaults\",\"cfg\":{}}", "{\"type\":\"daily.fullbackup\",\"cfg\":{}}"] {
            XCTAssertNotEqual(e.importText(bad)?.ok, true, bad)
        }
        var demo = try fixture(); demo["_fixture"] = true
        XCTAssertNotEqual(e.importText(package(demo))?.ok, true, "Демо не стає особистим профілем")
        let a = try JSONSerialization.jsonObject(with: Data(before.utf8)) as? NSDictionary, b = try JSONSerialization.jsonObject(with: Data(e.exportText().utf8)) as? NSDictionary
        XCTAssertEqual(a, b)
    }

    func testBackupRestoresEverything() throws {
        e.applyAction(ActionSpec(id: "finish", arg: "gym"), at: DailyClock.now)
        let copy = e.exportText()
        e.resetAll(); XCTAssertTrue(e.save())
        XCTAssertEqual(e.day(today)?.blocks.first { $0.id == "gym" }?.isDone, false)
        XCTAssertEqual(e.restore(copy)?.ok, true)
        XCTAssertEqual(e.day(today)?.blocks.first { $0.id == "gym" }?.isDone, true)
        XCTAssertTrue(DataStore.shared.snapshotList().contains { $0.lastPathComponent.hasPrefix("before-import-") })
    }

    func testDamagedMainFileFallsBackToTheCopy() throws {
        e.applyAction(ActionSpec(id: "finish", arg: "gym"), at: DailyClock.now)
        e.shopMark("demo2", "have"); XCTAssertTrue(e.save())
        try Data("{пошкоджено".utf8).write(to: DataStore.shared.file)
        e.load()
        XCTAssertFalse(e.loadNote.isEmpty)
        XCTAssertEqual(e.day(today)?.blocks.first { $0.id == "gym" }?.isDone, true)
        XCTAssertTrue(e.save())
    }

    func testWidgetDoubleTapAndYesterdayTap() async throws {
        try XCTSkipUnless(DailyShared.isShared, "Немає спільного сховища в цій збірці")
        let shift = { () -> Double? in self.e.day(self.today)?.blocks.first { $0.id == "meal-m3" }?.s }
        let before = try XCTUnwrap(shift())
        _ = try await BlockActionIntent(action: "snooze", arg: "meal-m3", minutes: 10, expectedDay: today).perform()
        _ = try await BlockActionIntent(action: "snooze", arg: "meal-m3", minutes: 10, expectedDay: today).perform()
        XCTAssertEqual(shift(), before + 10, "Подвійний дотик — одна дія")
        _ = try await BlockActionIntent(action: "finish", arg: "gym", minutes: 0, expectedDay: "2027-06-15").perform()
        XCTAssertEqual(e.day(today)?.blocks.first { $0.id == "gym" }?.isDone, false, "Кнопка вчорашнього віджета не діє сьогодні")
    }

    func testWidgetTimelineCrossesMidnight() {
        let t = e.timeline(from: DailyClock.now, count: 48)
        XCTAssertGreaterThan(t.count, 10)
        XCTAssertTrue(t.contains { $0.key == "2027-06-17" })
        for (a, b) in zip(t, t.dropFirst()) { XCTAssertGreaterThan(b.at, a.at); XCTAssertNotEqual(a, b) }
        for v in t { if let end = v.target { XCTAssertGreaterThan(end, v.date0) } }
    }

    func testNotificationsFitTheSystemLimit() {
        let n = e.notifications(from: DailyClock.now, days: NotificationScheduler.days, max: NotificationScheduler.limit)
        XCTAssertLessThanOrEqual(n.count, 60)
        XCTAssertEqual(Set(n.map(\.id)).count, n.count)
        XCTAssertTrue(n.allSatisfy { DailyFormat.fromMs($0.at) > DailyClock.now })
    }

    func testEveryMenuDishHasARecipe() throws {
        let all = e.dishes()
        XCTAssertFalse(all.isEmpty)
        for w in 0...6 { for m in try XCTUnwrap(e.meals(dow: w)).menu { for id in m.dishes { XCTAssertGreaterThan(all.first { $0.id == id }?.steps.count ?? 0, 1, id) } } }
        XCTAssertEqual(all.first { $0.id == "demo-chicken" }?.timer(1), 900)
        let meals = try XCTUnwrap(e.day(today)).blocks.filter { $0.cat == "meal" }
        XCTAssertTrue(meals.contains { !($0.dishes ?? []).isEmpty })
        XCTAssertEqual(e.week(of: today).map(\.key).first, "2027-06-14"); XCTAssertEqual(e.week(of: today).count, 7)
        XCTAssertEqual(e.week(of: "2027-07-01").map(\.key), ["2027-06-28", "2027-06-29", "2027-06-30", "2027-07-01", "2027-07-02", "2027-07-03", "2027-07-04"])
        XCTAssertEqual(DishGroup.build(all + all).count, all.count, "Однакові страви не дублюються")
    }

    @MainActor func testCookSessionKeepsStepAndTimers() throws {
        let store = CookStore.shared, d = try XCTUnwrap(e.dishes().first { $0.id == "demo-chicken" })
        store.finish(); store.begin(d)
        XCTAssertEqual(store.session?.step, 0)
        store.go(1); store.start(1, seconds: 900, text: "рис"); store.go(2); store.start(2, seconds: 480, text: "курка")
        XCTAssertEqual(store.session?.timers.count, 2)
        let end = try XCTUnwrap(store.running(1)?.end); store.addMinute(1, text: "рис")
        XCTAssertEqual(try XCTUnwrap(store.running(1)?.end).timeIntervalSince(end), 60, accuracy: 0.01)
        store.go(99); XCTAssertEqual(store.session?.step, 2, "Неіснуючий крок не відкривається")
        store.begin(d); XCTAssertEqual(store.session?.step, 2, "Той самий рецепт продовжується")
        store.stop(1); XCTAssertNil(store.running(1)); XCTAssertNotNil(store.running(2))
        store.finish(); XCTAssertNil(store.session)
    }

    // Підпис: дата читається з профілю, нагадування приходять удень і лише поки вони корисні.
    func testSigningTermIsReadFromTheProfile() throws {
        let end = DailyFormat.date("2027-06-20", minute: 1110)
        let plist = try PropertyListSerialization.data(fromPropertyList: ["ExpirationDate": end, "Entitlements": ["application-identifier": "TEST.example"]], format: .xml, options: 0)
        let file = SigningInfo.profile(in: Data([0x30, 0x82, 0x0B]) + plist + Data([0, 1, 2]))
        XCTAssertEqual((file?["ExpirationDate"] as? Date)?.timeIntervalSince1970 ?? 0, end.timeIntervalSince1970, accuracy: 1)
        XCTAssertNotNil(file?["Entitlements"] as? [String: Any])
        XCTAssertNil(SigningInfo.profile(in: Data("не профіль".utf8)))
        let next = end.addingTimeInterval(86_400), before = end.addingTimeInterval(-86_400)
        XCTAssertEqual(SigningTerm.known([next, nil, end], launch: before), end, "Діє раніша з двох дат")
        XCTAssertNil(SigningTerm.known([end], launch: next), "Daily відкрився пізніше, отже дата застаріла")
        XCTAssertNil(SigningTerm.known([nil, nil], launch: before))
    }
    func testSigningRemindersComeInDaytime() {
        func at(_ key: String, _ hm: String) -> Date { DailyFormat.date(key, minute: DailyFormat.minutes(hm)) }
        func times(_ end: Date, _ now: Date) -> [String] { SigningTerm.reminders(end: end, now: now).map { DailyFormat.key(DailyFormat.fromMs($0.at)) + " " + DailyFormat.hm($0.at) } }
        let start = at("2027-06-14", "09:00"), end = at("2027-06-20", "18:30")
        XCTAssertEqual(times(end, start), ["2027-06-18 18:30", "2027-06-19 18:30"])
        XCTAssertEqual(times(at("2027-06-20", "03:10"), start), ["2027-06-18 10:00", "2027-06-19 10:00"], "Не вночі")
        XCTAssertEqual(times(at("2027-06-20", "23:40"), start), ["2027-06-18 21:00", "2027-06-19 21:00"])
        XCTAssertEqual(times(end, at("2027-06-19", "12:00")), ["2027-06-19 18:30"], "Минуле не планується")
        XCTAssertEqual(times(end, at("2027-06-20", "08:00")), [])
        XCTAssertEqual(times(at("2027-03-29", "18:30"), at("2027-03-24", "09:00")), ["2027-03-27 18:30", "2027-03-28 18:30"], "Перехід на літній час")
        let list = SigningTerm.reminders(end: end, now: start)
        XCTAssertEqual(Set(list.map(\.id)).count, 2); XCTAssertTrue(list.allSatisfy { $0.id.hasPrefix("daily.") && $0.title.contains("20 червня, 18:30") })
        XCTAssertLessThanOrEqual(NotificationScheduler.limit + list.count, 64)
    }
    /// Кольори категорій на картці: від 4,5:1, а з «Підвищеним контрастом» — від 7:1.
    func testCategoryColoursAreReadable() {
        func light(_ c: UIColor) -> Double {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            c.getRed(&r, green: &g, blue: &b, alpha: &a)
            let p = [r, g, b].map { (x: CGFloat) -> Double in x <= 0.03928 ? Double(x) / 12.92 : pow((Double(x) + 0.055) / 1.055, 2.4) }
            return 0.2126 * p[0] + 0.7152 * p[1] + 0.0722 * p[2]
        }
        for dark in [false, true] {
            for strong in [false, true] {
                let t = UITraitCollection { m in m.userInterfaceStyle = dark ? .dark : .light; m.accessibilityContrast = strong ? .high : .normal }
                let card = light(UIColor.secondarySystemGroupedBackground.resolvedColor(with: t))
                for tone in DailyTone.allCases {
                    let c = light(tone.ui.resolvedColor(with: t)), ratio = (max(c, card) + 0.05) / (min(c, card) + 0.05)
                    XCTAssertGreaterThanOrEqual(ratio, strong ? 7 : 4.5, "\(tone.rawValue), темна: \(dark), підвищений: \(strong)")
                }
            }
        }
    }

    func testSpeed() {
        measure(metrics: [XCTClockMetric(), XCTCPUMetric()]) {
            let e = Engine.shared
            e.clockChanged()
            _ = e.now(); _ = e.day("2027-06-16"); _ = e.asks(); _ = e.work(); _ = e.mode()
            _ = e.timeline(from: DailyClock.now, count: 48)
        }
    }
}