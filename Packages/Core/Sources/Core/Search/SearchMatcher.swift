import Foundation

/// 검색이 보는 **사람의 값들**. 저장 계층의 객체를 여기로 베껴 넘긴다 —
/// Core 는 SwiftData 를 모르고, 값 구조체라 어느 스레드에서든 안전하다.
public struct SearchablePerson: Sendable, Equatable {
    public var id: UUID
    public var name: String
    public var nickname: String?
    /// 영문 이름 (14판 · 이슈 167 · D-93).
    public var englishName: String?
    /// 지난 소속 · 직무 (15판 · 이슈 182) — 소속 이력을 ` · ` 로 이은 글. 옛 소속으로도 찾힌다.
    public var pastOrganizations: String?
    public var organization: String?
    public var role: String?
    public var relationshipType: String?
    public var metThrough: String?
    public var firstNote: String?
    /// 기억할 것 (11판 · FR-062).
    public var keyNote: String?
    public var tags: [String]
    public var records: [SearchableRecord]

    public init(id: UUID, name: String, nickname: String? = nil, organization: String? = nil,
                role: String? = nil, relationshipType: String? = nil, metThrough: String? = nil,
                firstNote: String? = nil, keyNote: String? = nil, tags: [String] = [], records: [SearchableRecord] = [],
                englishName: String? = nil, pastOrganizations: String? = nil) {
        self.id = id
        self.name = name
        self.nickname = nickname
        self.englishName = englishName
        self.pastOrganizations = pastOrganizations
        self.organization = organization
        self.role = role
        self.relationshipType = relationshipType
        self.metThrough = metThrough
        self.firstNote = firstNote
        self.keyNote = keyNote
        self.tags = tags
        self.records = records
    }
}

public struct SearchableRecord: Sendable, Equatable {
    public var id: UUID
    public var displayTitle: String
    public var title: String?
    public var note: String?
    public var location: String?
    public var tags: [String]

    public init(id: UUID, displayTitle: String, title: String? = nil, note: String? = nil,
                location: String? = nil, tags: [String] = []) {
        self.id = id
        self.displayTitle = displayTitle
        self.title = title
        self.note = note
        self.location = location
        self.tags = tags
    }
}

/// 어디서 일치했나. 숫자가 작을수록 결과에서 앞에 선다 (요구사항 4.2.6).
public enum MatchKind: Int, Sendable, Comparable, CaseIterable {
    case name = 0
    case tag = 1
    case personField = 2
    case recordField = 3

    public static func < (lhs: MatchKind, rhs: MatchKind) -> Bool { lhs.rawValue < rhs.rawValue }

    /// 정답표(JSON)와 맞출 때 쓰는 이름.
    public var label: String {
        switch self {
        case .name: return "name"
        case .tag: return "tag"
        case .personField: return "person"
        case .recordField: return "record"
        }
    }
}

/// 검색 결과 한 줄. 사람 하나에 하나다.
public struct SearchHit: Sendable, Equatable {
    public let personID: UUID
    public let kind: MatchKind
    /// 화면에 한 줄로 보여 줄 근거. 예: `기록 '분기 회의' 메모 일치`
    public let evidence: String
    /// 정렬용 이름 열쇠.
    public let nameKey: String
    /// 기록에서 일치했으면 그 기록 (FR-034 — 결과를 누르면 그 기록으로 바로 간다). 사람 칸에서 일치하면 `nil`.
    public let recordID: UUID?
}

/// 검색용으로 **미리 접어 둔** 사람들 (이슈 6). 검색할 때마다 칸을 NFC · 소문자로 다시 만들지 않는다 —
/// 5,000명 · 50,000건에서 검색 한 번이 1.4~2.3초 걸린 원인이었다. 자료가 바뀔 때만 다시 만든다.
/// 칸마다 초성 글도 함께 접어 둔다 — 초성 검색(`Chosung` · FR-036)은 모든 칸에서 된다.
public struct SearchIndex: Sendable {

    struct Field: Sendable {
        let text: FoldedText
        /// 칸 이름 — `기억할 것` (이슈 158 · 근거는 `칸 이름 · 글 조각`).
        let label: String
        /// 칸의 원래 글 — 글 조각을 자를 때 쓴다.
        let raw: String
    }

    struct Tag: Sendable {
        let original: String
        let text: FoldedText
    }

    struct RecordEntry: Sendable {
        let id: UUID
        let displayTitle: String
        let title: FoldedText?
        let note: FoldedText?
        let location: FoldedText?
        let tags: [Tag]
    }

    struct Entry: Sendable {
        let id: UUID
        let nameKey: String
        let name: FoldedText
        let tags: [Tag]
        let fields: [Field]
        let records: [RecordEntry]
    }

    let entries: [Entry]

    public var count: Int { entries.count }

    public init(_ people: [SearchablePerson]) {
        func fold(_ value: String?) -> FoldedText? {
            guard let value, !value.isEmpty else { return nil }
            return FoldedText(value)
        }
        func tags(_ values: [String]) -> [Tag] {
            values.map { Tag(original: $0, text: FoldedText($0)) }
        }
        entries = people.map { person in
            let candidates: [(String?, String)] = [
                (person.englishName, "영문 이름"),
                (person.nickname, "별명"),
                (person.organization, "소속"),
                (person.pastOrganizations, "지난 소속"),
                (person.role, "직무"),
                (person.relationshipType, "관계 유형"),
                (person.metThrough, "알게 된 경로"),
                (person.firstNote, "첫 인연 메모"),
                (person.keyNote, "기억할 것"),
            ]
            let fields = candidates.compactMap { value, label in
                fold(value).map { Field(text: $0, label: label, raw: value ?? "") }
            }
            let records = person.records.map { record in
                RecordEntry(id: record.id, displayTitle: record.displayTitle, title: fold(record.title),
                            note: fold(record.note), location: fold(record.location), tags: tags(record.tags))
            }
            let key = NameSort.key(person.name)
            return Entry(id: person.id, nameKey: key, name: FoldedText(folded: key), tags: tags(person.tags), fields: fields, records: records)
        }
    }
}

public enum SearchMatcher {

    private struct Match {
        let kind: MatchKind
        let evidence: String
        var recordID: UUID? = nil
    }

    /// 사람 하나가 낱말 하나에 어디서 일치하는지 — **제일 앞서는 자리** 하나.
    /// 검사 순서가 곧 순위다: 이름 → 태그 → 사람의 다른 칸 → 기록.
    private static func bestMatch(of term: SearchQuery.Term, in entry: SearchIndex.Entry) -> Match? {
        let text = term.text
        func has(_ field: FoldedText?) -> Bool { field?.contains(text) ?? false }

        if !term.tagOnly, entry.name.contains(text) {
            return Match(kind: .name, evidence: "이름 일치")
        }
        if let tag = entry.tags.first(where: { $0.text.contains(text) }) {
            return Match(kind: .tag, evidence: "태그 #\(tag.original) 일치")
        }
        if !term.tagOnly, let field = entry.fields.first(where: { $0.text.contains(text) }) {
            // 칸 이름 · 걸린 글 조각 (이슈 158) — 눌러 들어가지 않고도 무엇이 걸렸는지.
            return Match(kind: .personField, evidence: field.label + " · " + SearchSnippet.make(field.raw, term: text))
        }
        for record in entry.records {
            if !term.tagOnly {
                if has(record.title) { return Match(kind: .recordField, evidence: "기록 '\(record.displayTitle)' 제목 일치", recordID: record.id) }
                if has(record.note) { return Match(kind: .recordField, evidence: "기록 '\(record.displayTitle)' 메모 일치", recordID: record.id) }
                if has(record.location) { return Match(kind: .recordField, evidence: "기록 '\(record.displayTitle)' 장소 일치", recordID: record.id) }
            }
            if let tag = record.tags.first(where: { $0.text.contains(text) }) {
                return Match(kind: .recordField, evidence: "기록 '\(record.displayTitle)' 태그 #\(tag.original) 일치", recordID: record.id)
            }
        }
        return nil
    }

    /// 낱말이 **모두** 일치하는 사람만. 결과의 등급은 낱말들 중 **가장 뒤처진 자리**다 —
    /// 한 낱말이 기록 메모에서만 걸렸으면 그 사람은 "기록 일치" 다. 근거도 그 낱말의 것을 쓴다.
    public static func hits(_ query: SearchQuery, in index: SearchIndex) -> [SearchHit] {
        guard !query.isEmpty else { return [] }
        var hits: [SearchHit] = []
        for entry in index.entries {
            var worst: Match?
            var allMatched = true
            for term in query.terms {
                guard let match = bestMatch(of: term, in: entry) else {
                    allMatched = false
                    break
                }
                if let current = worst {
                    if match.kind > current.kind { worst = match }
                } else {
                    worst = match
                }
            }
            guard allMatched, let decisive = worst else { continue }
            hits.append(SearchHit(personID: entry.id, kind: decisive.kind,
                                  evidence: decisive.evidence, nameKey: entry.nameKey,
                                  recordID: decisive.recordID))
        }
        return hits.sorted { lhs, rhs in
            if lhs.kind != rhs.kind { return lhs.kind < rhs.kind }
            if lhs.nameKey != rhs.nameKey { return lhs.nameKey < rhs.nameKey }
            return lhs.personID.uuidString < rhs.personID.uuidString
        }
    }

    /// 한 번만 찾을 때. 색인을 만들어 그대로 쓴다 — 규칙은 위 하나다.
    public static func hits(_ query: SearchQuery, in people: [SearchablePerson]) -> [SearchHit] {
        hits(query, in: SearchIndex(people))
    }
}
