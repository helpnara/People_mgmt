import Core
import SwiftData
import XCTest
@testable import SlowConnection

/// **이슈 162 · 164** — 여러 쌍 잇기 · 아직 아는 사이가 아닌 쌍 · 사람 합치기.
/// 합치기는 저장소가 있어야만 보이는 일(관계 옮기기 · 지우기)이라 여기서 본다. 사람은 모두 지어낸 이름이다.
@MainActor
final class Issue164Tests: XCTestCase {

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

    private func record(_ context: ModelContext, _ title: String, _ people: [Person]) throws -> Record {
        var draft = RecordDraft(anchor: people[0])
        draft.title = title
        draft.participants = people
        return try RecordStore(context: context).create(draft)
    }

    func testLinkPairsSkipsTiesThatAlreadyExist() throws {
        let (context, store) = try makeStore()
        let a = try person(store, "가람")
        let b = try person(store, "나래")
        let c = try person(store, "다온")
        try store.link(a, b)
        let made = try store.link(pairs: [(a, b), (b, a), (a, c), (b, c)])
        XCTAssertEqual(made, 2, "이미 이은 가람 · 나래는 건너뛰고 둘만")
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Tie>()), 3)
    }

    func testUnacquaintedPairsAskOnlyAboutNewcomersWhenGiven() throws {
        let (_, store) = try makeStore()
        let a = try person(store, "가람")
        let b = try person(store, "나래")
        let c = try person(store, "다온")
        try store.link(a, b)
        let all = PersonStore.unacquaintedPairs(among: [a, b, c]).map { "\($0.0.name)-\($0.1.name)" }
        XCTAssertEqual(all, ["가람-다온", "나래-다온"], "이미 아는 가람 · 나래는 묻지 않는다")
        let onlyNew = PersonStore.unacquaintedPairs(among: [a, b, c], newcomers: [c.uuid],
                                                    skip: [AcquaintanceSuggestions.pairKey(a.uuid, c.uuid)])
        XCTAssertEqual(onlyNew.map { "\($0.0.name)-\($0.1.name)" }, ["나래-다온"], "아니요 한 쌍은 빼고 새로 든 사람이 낀 쌍만")
    }

    func testMergeMovesRecordsTiesAndFillsOnlyEmptyFields() throws {
        let (context, store) = try makeStore()
        let kept = try person(store, "가람") {
            $0.organization = "느린상회"
            $0.mobilePhone = "010-5555-0101"
            $0.tags = ["동네"]
            $0.keyNote = "커피를 좋아함"
        }
        let removed = try person(store, "가람") {
            $0.organization = "빠른상회"
            $0.role = "기획"
            $0.mobilePhone = "010-5555-0202"
            $0.email = "garam@example.com"
            $0.tags = ["동네", "등산"]
            $0.keyNote = "고양이를 키움"
        }
        let friend = try person(store, "나래")
        let other = try person(store, "다온")
        try store.link(removed, friend)
        try store.link(removed, kept)
        _ = try record(context, "둘이 저녁", [removed])
        _ = try record(context, "셋이 점심", [kept, removed, other])

        let summary = store.mergeSummary(removing: removed, into: kept)
        XCTAssertEqual(summary.records, 1, "남길 사람이 이미 있는 점심은 옮길 기록이 아니다")
        XCTAssertEqual(summary.ties, 1, "나래 하나 — 서로 잇던 줄은 옮기지 않는다")
        XCTAssertTrue(summary.filled.contains("직무"))
        XCTAssertTrue(summary.filled.contains("메일"))
        XCTAssertFalse(summary.filled.contains("소속"), "남길 사람 값이 먼저")

        try store.merge(removed, into: kept)

        XCTAssertEqual(try store.allPeople().count, 3, "지울 사람 하나가 없어진다")
        XCTAssertEqual(Set((kept.records ?? []).compactMap(\.title)), ["둘이 저녁", "셋이 점심"])
        let lunch = try XCTUnwrap((kept.records ?? []).first { $0.title == "셋이 점심" })
        XCTAssertEqual((lunch.participants ?? []).count, 2, "같은 기록에 남길 사람은 한 번")
        XCTAssertEqual(kept.acquaintances.map(\.name), ["나래"], "자기 자신과의 줄은 지운다")
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Tie>()), 1)
        XCTAssertEqual(kept.organization, "느린상회")
        XCTAssertEqual(kept.role, "기획")
        XCTAssertEqual(kept.mobilePhone, "010-5555-0101")
        XCTAssertEqual(kept.email, "garam@example.com")
        XCTAssertEqual(kept.contactNote, "휴대전화 010-5555-0202", "다른 번호는 기타 연락에 남는다")
        XCTAssertEqual(Set(kept.tags), ["동네", "등산"])
        XCTAssertEqual(kept.keyNote, "커피를 좋아함\n고양이를 키움")
    }

    func testMergeRepointsIntroductionsAndNeverMergesMe() throws {
        let (_, store) = try makeStore()
        let kept = try person(store, "가람")
        let removed = try person(store, "가람 ")
        let child = try person(store, "나래") {
            $0.metThrough = RelationshipPresets.introducedLabel
            $0.introducedBy = removed
        }
        try store.merge(removed, into: kept)
        XCTAssertTrue(child.introducedBy === kept, "지울 사람이 소개한 사람은 남길 사람이 소개한 것으로")

        var meDraft = PersonDraft()
        meDraft.name = "나"
        let me = try store.create(meDraft, isMe: true)
        try store.merge(me, into: kept)
        XCTAssertFalse(me.isGone, "나는 합치지 않는다")
    }
}
