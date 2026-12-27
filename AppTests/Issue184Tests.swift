import Core
import SwiftData
import XCTest
@testable import SlowConnection

/// **이슈 184** — 사진으로 보기: 사진이 있는 기록만 · 타임라인 차례 · 기록마다 첫 사진 한 장과 장수 · 크게 보기는 누른 기록부터.
/// 사람은 모두 지어낸 이름이다.
@MainActor
final class Issue184Tests: XCTestCase {

    private var containers: [ModelContainer] = []

    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    private func photo(_ byte: UInt8) -> DraftPhoto { DraftPhoto(data: Data([0xFF, 0xD8, byte])) }

    func testPhotoEntriesFollowTheTimelineAndOpenAtTheTappedRecord() throws {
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
        let daon = try person("다온")
        let narae = try person("나래")
        @discardableResult
        func meet(_ at: Date, _ title: String, photos: [DraftPhoto], with others: [Person] = []) throws -> Record {
            var draft = RecordDraft(anchor: daon)
            draft.occurredAt = at
            draft.title = title
            draft.photos = photos
            draft.participants += others
            return try records.create(draft)
        }
        try meet(date(2024, 5, 1), "꽃구경", photos: [photo(1), photo(2), photo(3)], with: [narae])
        try meet(date(2025, 3, 1), "점심", photos: [])
        let walk = try meet(date(2025, 9, 1), "산책", photos: [photo(4)])
        try meet(date(2026, 1, 5), "새해 모임", photos: [photo(5), photo(6)])

        let entries = PersonPhotos.entries(of: daon)

        XCTAssertEqual(entries.map(\.record.title), ["새해 모임", "산책", "꽃구경"], "사진이 있는 기록만 · 늦은 날 먼저")
        XCTAssertEqual(entries.map(\.count), [2, 1, 3], "기록마다 장수")
        XCTAssertEqual(entries.map(\.year), [2026, 2025, 2024])
        XCTAssertEqual(PersonPhotoGrid.years(of: entries), [2026, 2025, 2024], "사진이 있는 해 — 늦은 해부터")
        XCTAssertEqual(entries.map(\.firstPhotoID), entries.map { $0.record.sortedPhotos[0].uuid }, "격자에는 첫 사진")

        // 크게 보기 — 모든 사진을 차례대로, 누른 기록의 첫 사진부터.
        let start = try XCTUnwrap(PersonPhotos.start(entries, at: entries[1]))
        XCTAssertEqual(start.pages.count, 6)
        XCTAssertEqual(start.first, walk.sortedPhotos[0].uuid)
        XCTAssertEqual(start.pages.map(\.record.title), ["새해 모임", "새해 모임", "산책", "꽃구경", "꽃구경", "꽃구경"])

        // 아래 띠 — 이 화면의 사람을 맨 앞에.
        XCTAssertEqual(PersonPhotoViewer.people(of: entries[2].record, anchor: daon), ShortNames.phrase(["다온", "나래"]))
        XCTAssertEqual(PersonPhotoViewer.people(of: entries[1].record, anchor: daon), "다온")

        // 함께한 사람 쪽에서는 함께한 기록의 사진만.
        XCTAssertEqual(PersonPhotos.entries(of: narae).map(\.record.title), ["꽃구경"])

        // 기록을 지우면 다시 읽을 때 빠지고, 바뀐 것을 알아챈다.
        let before = PersonPhotos.signature(of: daon)
        try records.delete(walk)
        XCTAssertNotEqual(PersonPhotos.signature(of: daon), before)
        XCTAssertEqual(PersonPhotos.entries(of: daon).map(\.record.title), ["새해 모임", "꽃구경"])
        // 먼저 읽어 둔 목록으로 열어도 지운 기록은 넘기지 않는다.
        let stale = try XCTUnwrap(PersonPhotos.start(entries, at: entries[0]))
        XCTAssertEqual(stale.pages.count, 5)
    }
}
