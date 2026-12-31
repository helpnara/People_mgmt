import Foundation

/// **앱과 확장이 함께 보는 작은 파일** (1.1.9 · 빌드 63 · D-79) — 위젯(이슈 100 · FR-075) · 공유 시트(이슈 101 · FR-076).
///
/// 저장소(SwiftData)는 앱만 연다. 확장은 App Group 그릇의 파일만 읽고 쓴다 — 위젯은 앱이 남긴 요약을 읽고,
/// 공유 시트는 초안 파일을 남겨 앱이 다음에 열릴 때 기록으로 잇는다. 셈은 앱이 하고 확장은 그리기만 한다.
public enum SharedFiles {
    /// App Group — 앱 · 위젯 · 공유 시트의 권한 파일(entitlements)에 같은 이름이 들어 있다 (project.yml).
    public static let appGroup = "group.com.helpnara.slow.connection"
    /// 위젯 요약 파일 이름.
    public static let widgetSummary = "widget-summary.json"
    /// 공유 초안 폴더 — 초안 하나가 폴더 하나(`draft.json` + 사진 `photo-0.jpg` …).
    public static let shareDrafts = "ShareDrafts"
    public static let draftFile = "draft.json"
    /// 초안에 담는 사진 수 — 기록 사진 한도(4)와 같다.
    public static let draftPhotoLimit = 4
}

/// 위젯이 그리는 요약 (FR-075). 날은 `CivilDate.dayNumber`(1970 기준) — 위젯이 오늘과 견줘 `오늘` · `내일` · `3일 후` 로 쓴다.
public struct WidgetSummary: Codable, Sendable, Equatable {
    /// 이름을 보이나 · 건수만인가 (D-79 — 이름 보임, 앱 잠금이면 건수만). `hidden` 은 1.1.9 의 설정 `위젯에 이름 숨기기` 몫 —
    /// 1.1.10 에서 설정을 없애 앱은 더 쓰지 않지만(이슈 106), 앞 판이 남긴 파일을 위젯이 읽을 수 있게 남겨 둔다.
    public enum Mode: String, Codable, Sendable {
        case names
        case hidden
        case countsOnly
    }

    /// 함께할 사람의 얼굴 — 사람 사진을 작게 줄인 JPEG, 없으면 이름 첫 글자. 이름을 숨기면 넣지 않는다.
    public struct Avatar: Codable, Sendable, Equatable {
        public let initial: String
        public let photo: Data?

        public init(initial: String, photo: Data?) {
            self.initial = initial
            self.photo = photo
        }
    }

    public struct Item: Codable, Sendable, Equatable {
        public enum Kind: String, Codable, Sendable {
            case meeting
            case birthday
            case special
        }

        public let kind: Kind
        public let day: Int
        /// 약속 시각(자정부터 분). 생일 · 기념일은 nil.
        public let minute: Int?
        /// 약속 제목 · `생일` · `결혼기념일 8주년`. 이름을 숨기면 nil.
        public let title: String?
        /// 함께할 사람 · 그날의 사람. 이름을 숨기면 nil.
        public let names: String?
        /// 얼굴 — 셋까지. 이름을 숨기면 비어 있다.
        public var avatars: [Avatar] = []
        /// 그 밖의 사람 수(얼굴에 못 담은 수).
        public var moreCount: Int = 0
        /// 누르면 열 사람 · 기록 (위젯 → 앱 URL). 건수만이면 nil.
        public var personID: UUID?
        public var recordID: UUID?

        public init(kind: Kind, day: Int, minute: Int?, title: String?, names: String?,
                    avatars: [Avatar] = [], moreCount: Int = 0, personID: UUID? = nil, recordID: UUID? = nil) {
            self.kind = kind
            self.day = day
            self.minute = minute
            self.title = title
            self.names = names
            self.avatars = avatars
            self.moreCount = moreCount
            self.personID = personID
            self.recordID = recordID
        }
    }

    /// 이날의 추억 한 줄 (이슈 183) — `1년 전 오늘` 과 그 기록. 요약을 쓴 날(`madeAt`)에만 맞는 말이라 위젯은 그날에만 그린다.
    public struct Memory: Codable, Sendable, Equatable {
        public let phrase: String
        /// 기록 — `day` 는 그 기록의 날, `title` · `names` · 얼굴 · 누르면 열 곳.
        public let item: Item

        public init(phrase: String, item: Item) {
            self.phrase = phrase
            self.item = item
        }
    }

    public var mode: Mode
    public var madeAt: Date
    /// 오늘부터 30일 안의 약속 — 날 · 시각 차례. 건수만이면 비운다.
    public var meetings: [Item]
    public var meetingCount: Int
    /// 오늘부터 30일 안의 생일 · 기념일. 건수만이면 비운다.
    public var days: [Item]
    public var dayCount: Int
    /// 다음 일정이 없을 때 빈자리 (이슈 183 · 1.1.27) — 앞 판이 쓴 파일에는 없어 nil 로 읽힌다. 건수만이면 nil.
    public var memories: [Memory]?
    /// 오랜만인 사람 — `day` 는 마지막 만남의 날, `names` 는 그 사람, `title` 은 그때 기록의 제목. 차례는 `LongTimeNoSee.pick` (점수 없이 날마다 돌림).
    public var longTimeNoSee: [Item]?

    public init(mode: Mode, madeAt: Date, meetings: [Item], meetingCount: Int, days: [Item], dayCount: Int,
                memories: [Memory]? = nil, longTimeNoSee: [Item]? = nil) {
        self.mode = mode
        self.madeAt = madeAt
        self.meetings = meetings
        self.meetingCount = meetingCount
        self.days = days
        self.dayCount = dayCount
        self.memories = memories
        self.longTimeNoSee = longTimeNoSee
    }

    /// 위젯이 보는 날 수 — 약속 · 생일과 기념일 모두 30일 (이슈 183 · 2026-12-25 사용자 — 14일 · 7일이면 하나만 잡히는 날이 잦았다).
    public static let meetingWindow = 30
    public static let dayWindow = 30
    /// 파일에 담는 줄 수 — 가장 큰 위젯이 그리는 만큼.
    public static let itemLimit = 6
    /// 얼굴 수 · 얼굴 그림의 긴 변(px).
    public static let avatarLimit = 3
    public static let avatarPixel = 96

    /// `D-DAY` · `D-1` · `D-12` — 위젯의 큰 글씨. 지난 날은 `D+n`.
    public static func dDay(day: Int, today: Int) -> String {
        let left = day - today
        if left == 0 { return "D-DAY" }
        return left > 0 ? "D-\(left)" : "D+\(-left)"
    }
}

/// 위젯 → 앱 (FR-075) — `slowconnection://person/<uuid>` · `slowconnection://record/<uuid>?person=<uuid>`.
public enum AppLink {
    public static let scheme = "slowconnection"

    public static func person(_ id: UUID) -> URL? {
        URL(string: "\(scheme)://person/\(id.uuidString)")
    }

    public static func record(_ id: UUID, person: UUID) -> URL? {
        URL(string: "\(scheme)://record/\(id.uuidString)?person=\(person.uuidString)")
    }

    /// 한 해 돌아보기 — `month` 가 있으면 그달을 고른 채로 (달마다 돌아보기 알림 · 1.1.28).
    public static func review(year: Int, month: Int?) -> URL? {
        URL(string: "\(scheme)://review/\(year)" + (month.map { "?month=\($0)" } ?? ""))
    }

    public enum Target: Equatable, Sendable {
        case person(UUID)
        case record(UUID, person: UUID)
        case review(year: Int, month: Int?)
    }

    /// 앱이 받은 URL 을 푼다. 모르는 꼴이면 nil.
    public static func parse(_ url: URL) -> Target? {
        guard url.scheme == scheme, let host = url.host else { return nil }
        let id = url.pathComponents.dropFirst().first.flatMap(UUID.init(uuidString:))
        switch host {
        case "person":
            return id.map { .person($0) }
        case "record":
            guard let id,
                  let person = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?
                      .first(where: { $0.name == "person" })?.value.flatMap(UUID.init(uuidString:)) else { return nil }
            return .record(id, person: person)
        case "review":
            guard let year = url.pathComponents.dropFirst().first.flatMap({ Int($0) }), (1900...2999).contains(year) else { return nil }
            let month = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?
                .first(where: { $0.name == "month" })?.value.flatMap { Int($0) }
            return .review(year: year, month: month.flatMap { (1...12).contains($0) ? $0 : nil })
        default:
            return nil
        }
    }
}

/// 공유 시트가 남긴 초안 (FR-076) — 다른 앱의 글 · 주소 · 사진. 앱이 열리면 누구와의 기록인지 골라 기록 추가로 잇는다.
public struct SharedDraft: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let createdAt: Date
    /// 글 · 주소를 합친 메모 — 그대로 기록 메모에 들어간다.
    public var text: String
    /// 같은 폴더의 사진 파일 이름 (`photo-0.jpg` …).
    public var photoFiles: [String]

    public init(id: UUID = UUID(), createdAt: Date = Date(), text: String, photoFiles: [String]) {
        self.id = id
        self.createdAt = createdAt
        self.text = text
        self.photoFiles = photoFiles
    }

    /// 목록 한 줄 — 메모의 첫 줄, 없으면 사진 수.
    public var headline: String {
        let first = text.split(whereSeparator: \.isNewline).first.map(String.init)?
            .trimmingCharacters(in: .whitespaces) ?? ""
        if !first.isEmpty { return first }
        return photoFiles.isEmpty ? "빈 초안" : "사진 \(photoFiles.count)장"
    }

    /// 글과 주소를 메모 하나로 — 빈 것은 빼고 줄을 바꿔 잇는다. 메모 한도로 자른다.
    public static func joinedText(_ parts: [String], limit: Int) -> String {
        let cleaned = parts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        var seen = Set<String>()
        let unique = cleaned.filter { seen.insert($0).inserted }
        return String(unique.joined(separator: "\n").prefix(limit))
    }
}
