import Foundation
import Observation
import SwiftData

/// **사람마다 마지막 기록일** (이슈 173) — 홈 목록 줄이 그릴 때마다 그 사람의 기록 전체를 읽어 세던 것(`Person.lastRecordAt`)을
/// 자료가 바뀔 때 **한 번, 주 스레드 밖에서** 센다. 규칙은 `lastRecordAt` 과 같다(오늘까지 · 안 만난 약속 빼고).
///
/// 자료가 바뀌면 바로 비운다(`invalidate`) — 비어 있는 동안 줄은 예전처럼 `lastRecordAt` 을 직접 센다(틀린 날을 보이지 않게).
@MainActor
@Observable
final class LastRecordIndex {
    static let shared = LastRecordIndex()

    /// nil 이면 아직 세지 않았다. 사람 열쇠 → 마지막 기록일(없으면 열쇠가 없다).
    private(set) var dates: [UUID: Date]?
    @ObservationIgnored private var generation = 0

    func invalidate() {
        generation += 1
        dates = nil
    }

    /// 줄이 쓸 값 — 셌으면 센 값, 아니면 그 자리에서.
    func lastRecord(of person: Person) -> Date? {
        if let dates { return dates[person.uuid] }
        return person.lastRecordAt
    }

    func rebuild(container: ModelContainer) async {
        let mine = generation
        let built = await Task.detached(priority: .utility) { Self.build(container: container) }.value
        guard mine == generation, !Task.isCancelled else { return }
        dates = built
    }

    nonisolated private static func build(container: ModelContainer) -> [UUID: Date] {
        let calendar = Calendar.current
        let endOfToday = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: Date())) ?? Date()
        let context = ModelContext(container)
        let descriptor = FetchDescriptor<Record>(
            predicate: #Predicate<Record> { $0.occurredAt < endOfToday && $0.didNotMeet == false }
        )
        var result: [UUID: Date] = [:]
        for record in (try? context.fetch(descriptor)) ?? [] {
            for person in record.participants ?? [] {
                if let known = result[person.uuid], known >= record.occurredAt { continue }
                result[person.uuid] = record.occurredAt
            }
        }
        return result
    }
}
