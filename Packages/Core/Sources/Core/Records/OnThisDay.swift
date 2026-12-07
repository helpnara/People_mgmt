import Foundation

/// **이날의 추억** (1.1.19 · 이슈 159 · 2026-12-08 사용자) — 홈 카드. 지난해들의 오늘 함께한 기록.
///
/// - 지난해(올해보다 앞선 해)의 기록만. 그해(해가 바뀌는 앞뒤면 그 앞 · 뒤 해)의 **오늘과 같은 달 · 날**(2월 29일은 평년에 2월 28일 · `CivilDate.clamped`)과 견준다.
/// - 같은 날 기록이 하나라도 있으면 **같은 날만**, 없으면 앞뒤 `window`(3)일 안 — `같은 주`.
/// - 차례: 가까운 해(몇 년 전)부터 · 오늘과 가까운 날부터 · 늦은 날부터 · 식별자. 최대 `limit`(3)건.
/// 날짜 정밀도가 `일` 인 기록 · 안 만난 약속이 아닌 기록만 부르는 쪽이 넘긴다. 파이썬 정답표 `on_this_day` 와 같다.
public enum OnThisDay {
    public static let window = 3
    public static let limit = 3

    public struct Item: Sendable {
        public let id: String
        public let date: CivilDate
        public init(id: String, date: CivilDate) {
            self.id = id
            self.date = date
        }
    }

    public struct Pick: Sendable, Equatable {
        public let id: String
        public let yearsAgo: Int
        public let sameDay: Bool

        /// `1년 전 오늘` · `2년 전 이번 주`.
        public var phrase: String { "\(yearsAgo)년 전 " + (sameDay ? "오늘" : "이번 주") }
    }

    public static func pick(_ items: [Item], today: CivilDate, limit: Int = limit) -> [Pick] {
        struct Scored {
            let item: Item
            let gap: Int
            let yearsAgo: Int
        }
        // 해가 바뀌는 앞뒤 3일(오늘이 1월 1일이면 지난해 12월 30일)도 잡게 그 앞 · 뒤 해의 오늘과도 견준다 — 가장 가까운 것.
        let scored: [Scored] = items.compactMap { item in
            var best: Scored?
            for year in [item.date.year + 1, item.date.year, item.date.year - 1] where year < today.year {
                let anchor = CivilDate.clamped(year: year, month: today.month, day: today.day)
                let gap = item.date.dayNumber - anchor.dayNumber
                guard abs(gap) <= window else { continue }
                if best == nil || abs(gap) < abs(best!.gap) {
                    best = Scored(item: item, gap: gap, yearsAgo: today.year - year)
                }
            }
            return best
        }
        let sameDay = scored.filter { $0.gap == 0 }
        let chosen = sameDay.isEmpty ? scored : sameDay
        let sorted = chosen.sorted { l, r in
            if l.yearsAgo != r.yearsAgo { return l.yearsAgo < r.yearsAgo }
            if abs(l.gap) != abs(r.gap) { return abs(l.gap) < abs(r.gap) }
            if l.item.date != r.item.date { return r.item.date < l.item.date }
            return l.item.id < r.item.id
        }
        return sorted.prefix(limit).map { Pick(id: $0.item.id, yearsAgo: $0.yearsAgo, sameDay: $0.gap == 0) }
    }
}
