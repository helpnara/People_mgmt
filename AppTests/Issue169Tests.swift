import Core
import SwiftData
import XCTest
@testable import SlowConnection

/// **이슈 169 · 171 · 174** — 합치기 저장이 실패하면 하나도 바뀌지 않는다 · 여러 명은 한 번에 · 쌍의 기억은 남긴 사람으로 ·
/// 지운 것에는 쓰지 않는다. 사람은 모두 지어낸 이름이다.
@MainActor
final class Issue169Tests: XCTestCase {

    /// 저장소 그릇을 시험 동안 붙잡아 둔다 (빌드 12 교훈).
    private var containers: [ModelContainer] = []

    private func makeStore() throws -> (ModelContext, PersonStore) {
        let container = try Persistence.makeContainer(inMemory: true)
        containers.append(container)
        return (container.mainContext, PersonStore(context: container.mainContext))
    }

    private func person(_ store: PersonStore, _ name: String, configure: (inout PersonDraft) -> Void = { _ in }) throws -> Person {
        var draft = PersonDraft()
        draft.name = name
        configure(&draft)
        return try store.create(draft)
    }

    override func tearDown() {
        SaveFailure.isOn = false
        UserDefaults.standard.removeObject(forKey: DeclinedPairs.storageKey)
        super.tearDown()
    }

    func testFailedMergeChangesNothingEvenAfterALaterSave() throws {
        let (context, store) = try makeStore()
        let kept = try person(store, "가람") { $0.organization = "느린상회" }
        let removed = try person(store, "가람 ") { $0.role = "기획" }
        let other = try person(store, "나래")
        try store.link(removed, other)
        var draft = RecordDraft(anchor: removed)
        draft.title = "둘이 저녁"
        _ = try RecordStore(context: context).create(draft)

        SaveFailure.isOn = true
        XCTAssertThrowsError(try store.merge(removed, into: kept))
        SaveFailure.isOn = false
        // 다음 저장(뒤로 갈 때 저장 등)이 반쯤 옮긴 것을 싣지 않아야 한다 — 1.1.20 까지는 아는 사이 · 기념일이 지워졌다.
        try context.save()

        XCTAssertFalse(removed.isGone, "실패했으니 지울 사람은 그대로")
        XCTAssertEqual(removed.acquaintances.map(\.name), ["나래"], "아는 사이도 그대로")
        XCTAssertTrue(kept.acquaintances.isEmpty, "남길 사람에게 옮겨 가지 않는다")
        XCTAssertEqual((removed.records ?? []).count, 1)
        XCTAssertTrue((kept.records ?? []).isEmpty)
        XCTAssertNil(kept.role, "빈 칸 채우기도 되돌린다")
        XCTAssertEqual(kept.organization, "느린상회")
        XCTAssertEqual(try store.allPeople().count, 3)
    }

    func testMergingSeveralSavesOnceAndMovesPairMemory() throws {
        let (_, store) = try makeStore()
        let kept = try person(store, "가람")
        let first = try person(store, "가람 ")
        let second = try person(store, "Garam")
        let other = try person(store, "나래")
        DeclinedPairs.add(first.uuid, other.uuid)

        try store.merge([first, second], into: kept)

        XCTAssertTrue(first.isGone)
        XCTAssertTrue(second.isGone)
        XCTAssertEqual(try store.allPeople().count, 2)
        XCTAssertEqual(DeclinedPairs.load(), [AcquaintanceSuggestions.pairKey(kept.uuid, other.uuid)],
                       "지운 사람에게 한 아니요는 남긴 사람의 쌍으로")
    }

    /// 소속 이력 (이슈 182) — 바꾸며 남기면 한 번에 저장 · 찾기 글에 지난 소속 · 합치면 옮겨 간다.
    func testCareerIsKeptWithTheEditAndMovesOnMerge() throws {
        let (_, store) = try makeStore()
        let garam = try person(store, "가람") { $0.organization = "느린상회"; $0.role = "팀장" }
        var draft = PersonDraft(person: garam)
        draft.organization = "빠른연구소"
        draft.role = "수석"
        try store.apply(draft, to: garam, career: CareerDraft(organization: "느린상회", role: "팀장", reason: "jobChange"))
        XCTAssertEqual(garam.organization, "빠른연구소")
        XCTAssertEqual(garam.sortedCareerEntries.map(\.title), ["느린상회 · 팀장"])
        XCTAssertEqual(garam.sortedCareerEntries.first?.reason, "jobChange")
        XCTAssertEqual(garam.pastOrganizationsText, "느린상회 팀장")

        let other = try person(store, "가람 ")
        try store.merge(garam, into: other)
        XCTAssertEqual(other.sortedCareerEntries.map(\.title), ["느린상회 · 팀장"], "합치면 이력도 남길 사람에게")
    }

    /// 소속 이력 칸의 줄 (이슈 185) — 바뀐 날 · 사유는 **새 소속** 줄에 `…부터`, 예전 소속 줄에는 그 앞 때를 `…까지`.
    /// 바뀐 날이 아직 오지 않았으면 새 소속이 `예정`, 예전 소속이 `지금`.
    func testCareerRowsPutTheChangeOnTheNewAffiliation() throws {
        let (_, store) = try makeStore()
        let garam = try person(store, "가람") { $0.organization = "느린상회 기획팀"; $0.role = "팀장" }
        func month(_ y: Int, _ m: Int) -> Date {
            ApproximateDate.noon(of: Calendar.current.date(from: DateComponents(year: y, month: m, day: 15, hour: 12))!,
                                 precision: .month, calendar: .current)
        }
        func label(_ y: Int, _ m: Int) -> String { month(y, m).shown(precision: DatePrecision.month.rawValue, style: .long) }
        var draft = PersonDraft(person: garam)
        draft.organization = "느린상회 연구팀"
        draft.role = "책임"
        try store.apply(draft, to: garam, career: CareerDraft(organization: "느린상회 기획팀", role: "팀장",
                                                              changedAt: month(2027, 1), precision: .month,
                                                              reason: "reorg", note: "새 팀으로"))
        let reason = try XCTUnwrap(CareerReason.label(for: "reorg"))

        // 바뀌기 전(2026-12) — 새 소속은 예정, 예전 소속이 지금이고 12월까지.
        let before = CareerRow.rows(of: garam, now: month(2026, 12))
        XCTAssertEqual(before.map(\.title), ["느린상회 연구팀 · 책임", "느린상회 기획팀 · 팀장"])
        XCTAssertEqual(before.map(\.badge), ["예정", "지금"])
        XCTAssertEqual(before.map(\.detail), [label(2027, 1) + "부터 · " + reason, label(2026, 12) + "까지"])
        XCTAssertEqual(before.map(\.note), ["새 팀으로", nil], "메모도 새 소속 줄에")
        XCTAssertNil(before[0].entry, "맨 위 줄은 사람의 소속 칸 — 지울 이력이 없다")
        XCTAssertNotNil(before[1].entry)
        XCTAssertEqual(garam.subtitle(now: month(2026, 12)), "느린상회 기획팀 · 팀장", "그날까지 이름 아래에는 예전 소속")
        XCTAssertEqual(garam.subtitle(now: month(2027, 2)), "느린상회 연구팀 · 책임", "그날이 지나면 새 소속")
        XCTAssertEqual(garam.organization, "느린상회 연구팀", "소속 칸에는 새 소속이 들어 있다")

        // 바뀐 뒤(2027-02) — 새 소속이 지금.
        let after = CareerRow.rows(of: garam, now: month(2027, 2))
        XCTAssertEqual(after.map(\.badge), ["지금", nil])
        XCTAssertEqual(after.map(\.detail), [label(2027, 1) + "부터 · " + reason, label(2026, 12) + "까지"])

        // 한 번 더 옮기면 가운데 줄은 `부터 ~ 까지`.
        var next = PersonDraft(person: garam)
        next.organization = "빠른연구소"
        next.role = "수석"
        try store.apply(next, to: garam, career: CareerDraft(organization: "느린상회 연구팀", role: "책임",
                                                             changedAt: month(2028, 3), precision: .month))
        let three = CareerRow.rows(of: garam, now: month(2028, 6))
        XCTAssertEqual(three.map(\.title), ["빠른연구소 · 수석", "느린상회 연구팀 · 책임", "느린상회 기획팀 · 팀장"])
        XCTAssertEqual(CareerRow.rows(of: garam, now: month(2026, 12)).map(\.badge), ["예정", "예정", "지금"], "예정이 둘이면 가장 이른 것의 예전 소속이 지금")
        XCTAssertEqual(garam.subtitle(now: month(2026, 12)), "느린상회 기획팀 · 팀장")
        XCTAssertEqual(garam.subtitle(now: month(2027, 6)), "느린상회 연구팀 · 책임")
        XCTAssertEqual(three.map(\.detail), [label(2028, 3) + "부터",
                                             label(2027, 1) + " ~ " + label(2028, 2) + " · " + reason,
                                             label(2026, 12) + "까지"])

        // 날을 모르는 이력 — 기간 없이 사유만, 예전 줄에는 아무것도 붙지 않는다.
        let narae = try person(store, "나래") { $0.organization = "느린상회" }
        var moved = PersonDraft(person: narae)
        moved.organization = "빠른연구소"
        try store.apply(moved, to: narae, career: CareerDraft(organization: "느린상회", role: "", hasDate: false, reason: "reorg"))
        let undated = CareerRow.rows(of: narae)
        XCTAssertEqual(undated.map(\.badge), ["지금", nil])
        XCTAssertEqual(undated.map(\.detail), [reason, nil])
    }

    func testCareerIsNotSavedWhenTheEditFails() throws {
        let (_, store) = try makeStore()
        let narae = try person(store, "나래") { $0.organization = "느린상회" }
        var draft = PersonDraft(person: narae)
        draft.organization = "빠른연구소"
        SaveFailure.isOn = true
        XCTAssertThrowsError(try store.apply(draft, to: narae, career: CareerDraft(organization: "느린상회", role: "")))
        SaveFailure.isOn = false
        XCTAssertTrue(narae.sortedCareerEntries.isEmpty, "저장이 실패하면 이력도 남지 않는다")
    }

    func testRecordNeedsALiveParticipant() throws {
        let (context, store) = try makeStore()
        let a = try person(store, "다온")
        var draft = RecordDraft(anchor: a)
        draft.title = "산책"
        try store.delete(a)
        XCTAssertFalse(draft.canSave, "함께한 사람이 모두 지워지면 저장할 수 없다")
        XCTAssertThrowsError(try RecordStore(context: context).create(draft))
    }
}
