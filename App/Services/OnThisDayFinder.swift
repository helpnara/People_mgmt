import Core
import Foundation
import SwiftData

/// **이날의 추억을 찾는 곳 하나** (이슈 159 · 183) — 홈 카드와 위젯이 같은 셈을 쓴다.
///
/// 해마다 그해 오늘의 앞뒤 3일만 읽어(기록이 있는 첫 해까지 · 길어도 60해) `Core.OnThisDay` 가 고른다.
/// 날짜 정밀도가 `일` 인 기록 · 안 만난 약속이 아닌 기록만.
enum OnThisDayFinder {
    struct Found {
        let record: Record
        /// `1년 전 오늘` · `2년 전 이번 주`.
        let phrase: String
    }

    static func find(in context: ModelContext, calendar: Calendar, now: Date = Date()) -> [Found] {
        var first = FetchDescriptor<Record>(sortBy: [SortDescriptor(\.occurredAt)])
        first.fetchLimit = 1
        guard let earliest = (try? context.fetch(first))?.first else { return [] }
        let today = UpcomingDays.today(calendar: calendar, now: now)
        let firstYear = max(calendar.component(.year, from: earliest.occurredAt), today.year - 60)
        var pool: [Record] = []
        var year = today.year - 1
        while year >= firstYear - 1 {
            let anchor = CivilDate.clamped(year: year, month: today.month, day: today.day)
            if let center = calendar.date(from: DateComponents(year: anchor.year, month: anchor.month, day: anchor.day)),
               let from = calendar.date(byAdding: .day, value: -OnThisDay.window, to: center),
               let to = calendar.date(byAdding: .day, value: OnThisDay.window + 1, to: center) {
                let descriptor = FetchDescriptor<Record>(
                    predicate: #Predicate<Record> { $0.occurredAt >= from && $0.occurredAt < to && $0.didNotMeet == false }
                )
                pool += (try? context.fetch(descriptor)) ?? []
            }
            year -= 1
        }
        var byID: [String: Record] = [:]
        var items: [OnThisDay.Item] = []
        for record in pool where !record.isGone && DatePrecision.of(record.occurredPrecision) == .day {
            let key = record.uuid.uuidString
            guard byID[key] == nil else { continue }
            byID[key] = record
            let parts = calendar.dateComponents([.year, .month, .day], from: record.occurredAt)
            items.append(OnThisDay.Item(id: key, date: CivilDate(year: parts.year ?? 2000, month: parts.month ?? 1, day: parts.day ?? 1)))
        }
        return OnThisDay.pick(items, today: today).compactMap { pick in
            byID[pick.id].map { Found(record: $0, phrase: pick.phrase) }
        }
    }
}
