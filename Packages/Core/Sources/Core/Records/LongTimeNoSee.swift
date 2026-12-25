import Foundation

/// **오랜만인 사람** (1.1.27 · 이슈 183 · 2026-12-25 사용자) — 위젯에 다음 일정이 없을 때 빈자리에 한 명.
///
/// - 자주 만나던 사람만: 지난 2년(`maxGap`일) 안의 만남이 `minMeetings`(3)번 이상.
/// - 마지막 만남이 `minGap`(60)일 이상 · `maxGap`(730)일 이하 전.
/// - **점수로 줄 세우지 않는다** (ADR-0004) — 후보를 식별자 차례로 둔 뒤 `오늘`(날 수)만큼 돌려 날마다 다른 사람이 앞에 온다. 최대 `limit`(4)명.
/// 파이썬 정답표 `long_time_no_see` 와 같다.
public enum LongTimeNoSee {
    public static let minMeetings = 3
    public static let minGap = 60
    public static let maxGap = 730
    public static let limit = 4

    public struct Person: Sendable {
        public let id: String
        /// 지난 `maxGap`일 안의 만남 수.
        public let meetings: Int
        /// 마지막 만남의 날 수 (`CivilDate.dayNumber`).
        public let lastDay: Int
        public init(id: String, meetings: Int, lastDay: Int) {
            self.id = id
            self.meetings = meetings
            self.lastDay = lastDay
        }
    }

    public static func pick(_ people: [Person], today: Int, limit: Int = limit) -> [String] {
        let eligible = people.filter {
            let gap = today - $0.lastDay
            return $0.meetings >= minMeetings && gap >= minGap && gap <= maxGap
        }
        .map(\.id)
        .sorted()
        guard !eligible.isEmpty else { return [] }
        let start = ((today % eligible.count) + eligible.count) % eligible.count
        let rotated = Array(eligible[start...] + eligible[..<start])
        return Array(rotated.prefix(limit))
    }
}
