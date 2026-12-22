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
