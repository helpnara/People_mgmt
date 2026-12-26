import Core
import SwiftData
import XCTest
@testable import SlowConnection

/// **이슈 183** — 위젯 요약이 30일 앞까지 보고, 빈자리에 그릴 이날의 추억 · 오랜만인 사람을 함께 쓴다. 사람은 모두 지어낸 이름이다.
@MainActor
final class Issue183Tests: XCTestCase {

    private var containers: [ModelContainer] = []

    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    func testWidgetSummaryCarriesMemoryAndLongTimeNoSee() throws {
        let container = try Persistence.makeContainer(inMemory: true)
        containers.append(container)
        let context = container.mainContext
        let people = PersonStore(context: context)
        let records = RecordStore(context: context)
        func person(_ name: String) throws -> Person {
            var draft = PersonDraft()
            draft.name = name
            return try people.create(draft)
        }
        func meet(_ who: Person, _ at: Date, _ title: String) throws {
            var draft = RecordDraft(anchor: who)
            draft.occurredAt = at
            draft.title = title
            _ = try records.create(draft)
        }
        let daon = try person("다온")
        let narae = try person("나래")
        let garam = try person("가람")
        // 다온 — 지난 2년에 세 번, 마지막이 75일 전 → 오랜만인 사람.
        try meet(daon, date(2026, 2, 1), "점심")
        try meet(daon, date(2026, 3, 1), "점심")
        try meet(daon, date(2026, 4, 1), "꽃구경")
        // 나래 — 세 번 만났지만 20일 뒤 약속이 있다 → 빼고, 그 약속은 30일 안이라 위젯에 잡힌다(전에는 14일).
        try meet(narae, date(2026, 1, 10), "차")
        try meet(narae, date(2026, 2, 10), "차")
        try meet(narae, date(2026, 3, 10), "차")
        try meet(narae, date(2026, 7, 5), "저녁 약속")
        // 새벽 — 세 번 만났지만 열흘 뒤 생일이라 뺀다(위젯에 두 번 나오지 않게).
        var birthday = PersonDraft()
        birthday.name = "새벽"
        birthday.hasBirthday = true
        birthday.birthMonth = 6
        birthday.birthDay = 25
        let saebyeok = try people.create(birthday)
        try meet(saebyeok, date(2026, 1, 11), "산책")
        try meet(saebyeok, date(2026, 2, 11), "산책")
        try meet(saebyeok, date(2026, 3, 11), "산책")
        // 가람 — 1년 전 오늘 → 이날의 추억. 한 번뿐이라 오랜만인 사람은 아니다.
        try meet(garam, date(2025, 6, 15), "작년 이맘때 소풍")

        let summary = WidgetBridge.make(container: container, mode: .names, now: date(2026, 6, 15))

        XCTAssertEqual(summary.meetings.map(\.title), ["저녁 약속"], "30일 안의 약속")
        XCTAssertEqual(summary.memories?.first?.phrase, "1년 전 오늘")
        XCTAssertEqual(summary.memories?.first?.item.title, "작년 이맘때 소풍")
        XCTAssertEqual(summary.memories?.first?.item.personID, garam.uuid)
        XCTAssertEqual(summary.longTimeNoSee?.map(\.names), ["다온"], "약속이 잡힌 나래 · 곧 생일인 새벽 · 한 번뿐인 가람은 빠진다")
        XCTAssertEqual(summary.longTimeNoSee?.first?.title, "꽃구경", "마지막 만남의 제목")
        XCTAssertEqual(summary.days.map(\.names), ["새벽"])
        XCTAssertEqual(summary.longTimeNoSee?.first?.personID, daon.uuid)

        let locked = WidgetBridge.make(container: container, mode: .countsOnly, now: date(2026, 6, 15))
        XCTAssertNil(locked.memories, "앱 잠금이면 건수만")
        XCTAssertNil(locked.longTimeNoSee)
        XCTAssertEqual(locked.meetingCount, 1)
    }

    func testOldSummaryFileStillDecodes() throws {
        // 1.1.26 까지의 파일에는 빈자리 칸이 없다 — 위젯이 읽지 못하면 빈 위젯이 된다.
        let old = #"{"mode":"names","madeAt":0,"meetings":[],"meetingCount":0,"days":[],"dayCount":0}"#
        let summary = try JSONDecoder().decode(WidgetSummary.self, from: Data(old.utf8))
        XCTAssertNil(summary.memories)
        XCTAssertNil(summary.longTimeNoSee)
    }
}
