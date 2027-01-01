import Foundation
import XCTest
@testable import Core

/// 파이썬이 **독립 계산**한 기댓값과 Core 의 결과를 견준다.
///
/// 원격 세션에는 Swift 툴체인이 없다. 컴파일 못 하는 환경에서 기댓값을 손으로 적으면
/// 테스트가 버그를 승인한다. 그래서 `Tools/golden/generate.py` 가 설계서만 보고 다시
/// 구현한 값만 쓴다. 기댓값을 고치려면 그 스크립트를 돌리고 결과를 커밋한다.
final class GoldenTests: XCTestCase {

    struct Golden: Decodable {
        struct TagCase: Decodable { let name: String; let input: [String]; let expected: [String] }
        struct SplitCase: Decodable { let name: String; let input: String; let expected: [String] }
        struct TitleCase: Decodable { let name: String; let title: String?; let note: String?; let expected: String }
        struct SortPerson: Decodable { let name: String; let createdAt: Double }
        struct SortCase: Decodable { let name: String; let people: [SortPerson]; let expected: [String] }
        struct DayCase: Decodable { let from: String; let to: String; let expected: String }
        struct ContactNameCase: Decodable { let given: String; let family: String; let expected: String }
        struct ContactNoteCase: Decodable { let phones: [String]; let emails: [String]; let expected: String }
        struct FieldsExpected: Decodable {
            let mobile: String; let office: String; let fax: String; let email: String; let other: String
            var fields: ContactFields { ContactFields(mobile: mobile, office: office, fax: fax, email: email, other: other) }
        }
        struct MetricRecordRaw: Decodable { let id: UUID; let day: Int; let type: String }
        struct TypeCountRaw: Decodable { let type: String; let count: Int }
        struct DyadExpected: Decodable {
            let total: Int; let lastYear: Int; let daysSinceLast: Int?; let spanDays: Int?; let spanFromFirstMeeting: Bool
            let perMonthTenths: Int?; let frequencyText: String?; let trend: String?; let recentHalf: Int; let previousHalf: Int
            let diversityClass: String?; let typeCounts: [TypeCountRaw]; let pastIDs: [UUID]; let lastYearIDs: [UUID]
            let recentHalfIDs: [UUID]; let previousHalfIDs: [UUID]; let firstID: UUID?; let lastID: UUID?; let spanText: String?
        }
        struct DyadCase: Decodable { let name: String; let records: [MetricRecordRaw]; let firstMetDay: Int?; let today: Int; let expected: DyadExpected }
        struct SpanCase: Decodable { let days: Int; let expected: String }
        struct OverviewPersonRaw: Decodable { let id: UUID; let name: String; let firstMetDay: Int?; let lastDay: Int? }
        struct OverviewExpected: Decodable {
            let total: Int; let activeCount: Int; let newThisYearIDs: [UUID]; let quietIDs: [UUID]; let noRecordIDs: [UUID]
        }
        struct OverviewCase: Decodable {
            let name: String; let people: [OverviewPersonRaw]; let today: Int; let yearStart: Int; let yearEnd: Int
            let neglectDays: Int; let expected: OverviewExpected
        }
        struct TraitItemRaw: Decodable { let id: UUID; let values: [String] }
        struct TraitExpected: Decodable { let label: String; let count: Int; let ids: [UUID]; let isUnspecified: Bool; let isRest: Bool }
        struct TraitCase: Decodable { let name: String; let items: [TraitItemRaw]; let limit: Int; let expected: [TraitExpected] }
        struct GraphPersonRaw: Decodable { let id: UUID; let name: String; let organization: String?; let introducedBy: UUID? }
        struct GraphEdgeRaw: Decodable { let a: UUID; let b: UUID; let together: Int; let togetherWeight: Double; let introduced: Bool; let sameOrganization: Bool; let acquainted: Bool }
        struct GraphCase: Decodable {
            let name: String; let people: [GraphPersonRaw]; let records: [[UUID]]; let ties: [[UUID]]; let cliqueLimit: Int; let expected: [GraphEdgeRaw]
        }
        struct SuggestionRaw: Decodable { let a: UUID; let b: UUID; let together: Int; let introducer: UUID? }
        struct SuggestionCase: Decodable {
            let name: String; let people: [GraphPersonRaw]; let records: [[UUID]]; let ties: [[UUID]]
            let declined: [String]; let limit: Int; let expected: [SuggestionRaw]
        }
        struct CompanionRaw: Decodable { let id: UUID; let name: String }
        struct CompanionRecordRaw: Decodable { let occurredAt: Double; let createdAt: Double; let participants: [CompanionRaw] }
        struct RecentCompanionsCase: Decodable {
            let name: String; let records: [CompanionRecordRaw]; let excluding: [UUID]; let limit: Int; let expected: [UUID]
        }
        struct BirthdayCase: Decodable { let month: Int; let day: Int; let year: Int?; let valid: Bool; let text: String }
        struct ReminderPersonRaw: Decodable {
            let id: UUID; let name: String; let birthMonth: Int?; let birthDay: Int?
            let firstMet: [Int]?; let lastRecord: [Int]?; let registered: [Int]; let cadenceMonths: Int?
            let muteBirthday: Bool?; let specialDays: [ReminderSpecialRaw]?
        }
        struct ReminderSpecialRaw: Decodable { let id: UUID; let label: String; let month: Int; let day: Int; let year: Int?; let remind: Bool }
        struct ReminderOptionsRaw: Decodable { let birthdays: Bool; let anniversaries: Bool; let cadence: Bool; let specialDays: Bool? }
        struct ReminderRaw: Decodable { let id: String; let kind: String; let personID: UUID; let date: [Int]; let title: String; let body: String }
        struct ReminderCase: Decodable {
            let name: String; let people: [ReminderPersonRaw]; let today: [Int]; let options: ReminderOptionsRaw
            let limit: Int; let expected: [ReminderRaw]
        }
        struct VFieldsRaw: Decodable { let mobile: String; let office: String; let fax: String; let email: String; let other: String }
        struct VPersonRaw: Decodable {
            let name: String; let nickname: String?; let organization: String?; let role: String?; let fields: VFieldsRaw
            let birthMonth: Int?; let birthDay: Int?; let birthYear: Int?
            let anniversaries: [VDateRaw]?
        }
        struct VDateRaw: Decodable { let label: String; let month: Int; let day: Int; let year: Int? }
        struct VEncodeCase: Decodable { let name: String; let people: [VPersonRaw]; let expected: String }
        struct VParseCase: Decodable { let name: String; let text: String; let expected: [VPersonRaw] }
        struct VExistingRaw: Decodable { let id: UUID; let name: String; let fields: VFieldsRaw }
        struct VMatchRaw: Decodable { let verdict: String; let existingID: UUID? }
        struct VMatchCase: Decodable { let name: String; let incoming: [VPersonRaw]; let existing: [VExistingRaw]; let expected: [VMatchRaw] }
        struct LinkRaw: Decodable { let i: Int; let j: Int; let weight: Double }
        struct LouvainExpected: Decodable { let communities: [[Int]]; let modularity: Double }
        struct LouvainCase: Decodable { let name: String; let nodeCount: Int; let links: [LinkRaw]; let resolution: Double; let expected: LouvainExpected }
        struct ComponentSplitCase: Decodable { let name: String; let nodeCount: Int; let links: [LinkRaw]; let communities: [[Int]]; let expected: [[Int]] }
        struct NamingMemberRaw: Decodable { let organization: String?; let tags: [String]?; let metThrough: String? }
        struct NamingCase: Decodable { let name: String; let members: [NamingMemberRaw]; let expected: String? }
        struct ReadinessInputRaw: Decodable {
            let people: Int; let withFirstMet: Int; let withRelationshipType: Int; let withMetThrough: Int
            let withRecords: Int; let strongEdges: Int; let linkedPeople: Int
        }
        struct ReadinessItemRaw: Decodable { let feature: String; let level: String; let progress: Double; let current: String; let hint: String }
        struct TemporalMemberRaw: Decodable { let firstMetDay: Int?; let introducedBy: Int? }
        struct TemporalMeetingRaw: Decodable { let day: Int; let participants: [Int] }
        struct TemporalSliceRaw: Decodable {
            let day: Int; let present: [Int]; let linked: [Int]; let status: String; let edges: [[Double]]; let communities: [[Int]]
        }
        struct TemporalChangeRaw: Decodable { let slice: Int; let kind: String; let members: [Int] }
        struct TemporalThresholdRaw: Decodable { let threshold: Double; let changes: [TemporalChangeRaw] }
        struct TemporalCase: Decodable {
            let name: String; let people: [TemporalMemberRaw]; let records: [TemporalMeetingRaw]; let ties: [[Int]]
            let sliceDays: [Int]; let slices: [TemporalSliceRaw]; let changes: [TemporalChangeRaw]
            let thresholdChanges: [TemporalThresholdRaw]
        }
        struct ReadinessCase: Decodable { let name: String; let input: ReadinessInputRaw; let expected: [ReadinessItemRaw]; let summary: String }
        struct PresetChoicesCase: Decodable { let name: String; let presets: [String]; let used: [String]; let expected: [String] }
        struct YearRecordRaw: Decodable { let id: UUID; let day: Int; let year: Int; let month: Int?; let type: String; let participants: [UUID] }
        struct YearPersonRaw: Decodable { let id: UUID; let firstMetDay: Int?; let firstMetYear: Int?; let sortKey: String }
        struct YearTypeRaw: Decodable { let type: String; let count: Int }
        struct YearExpected: Decodable {
            let year: Int; let recordCount: Int; let previousRecordCount: Int; let peopleCount: Int; let newlyMet: [UUID]
            let fresh: Int; let returning: Int; let resting: Int; let monthly: [Int]; let unknownMonth: Int
            let busiestMonth: Int?; let types: [YearTypeRaw]
            let monthRecords: [[UUID]]
            let together: [YearEntryRaw]; let freshPeople: [YearEntryRaw]; let returningPeople: [YearEntryRaw]; let restingPeople: [YearEntryRaw]
        }
        struct YearEntryRaw: Decodable { let id: UUID; let record: UUID; let day: Int }
        struct YearReviewCase: Decodable {
            let name: String; let year: Int; let today: Int; let currentYear: Int
            let records: [YearRecordRaw]; let people: [YearPersonRaw]; let expected: YearExpected; let years: [Int]
        }
        struct LabelItemRaw: Decodable { let index: Int; let community: Int?; let records: Int; let nameKey: String }
        struct LabelPriorityCase: Decodable { let name: String; let items: [LabelItemRaw]; let first: Int?; let expected: [Int] }
        struct CommunityColorCase: Decodable { let name: String; let expected: Int }
        struct ColorGroupRaw: Decodable { let name: String; let size: Int; let x: Double; let y: Double }
        struct ColorAssignCase: Decodable { let name: String; let groups: [ColorGroupRaw]; let expected: [Int] }
        struct ChoiceSettingRaw: Decodable { let items: [String]; let hidden: [String] }
        struct ChoiceEditingCase: Decodable {
            let name: String; let presets: [String]; let fixed: [String]; let setting: ChoiceSettingRaw?; let used: [String]
            let hidden: [String]; let expected: [String]
        }
        struct ChoiceOpsCase: Decodable {
            let name: String; let op: String; let value: String; let items: [String]; let hidden: [String]; let fixed: [String]
            let presets: [String]?
            let expected: ChoiceSettingRaw
        }
        struct ContactSplitCase: Decodable { let text: String; let expected: FieldsExpected }
        struct LabeledRaw: Decodable { let label: String; let value: String }
        struct ContactFromContactCase: Decodable { let phones: [LabeledRaw]; let emails: [String]; let expected: FieldsExpected }
        struct CardExpected: Decodable {
            let name: String?; let organization: String?; let role: String?
            let phones: [String]; let emails: [String]; let lines: [String]
            let contact: FieldsExpected
        }
        struct CardLineRaw: Decodable {
            let text: String; let height: Double
            init(from decoder: Decoder) throws {
                var container = try decoder.unkeyedContainer()
                text = try container.decode(String.self)
                height = try container.decode(Double.self)
            }
        }
        struct CardCase: Decodable { let name: String; let lines: [CardLineRaw]; let expected: CardExpected }
        struct CardMaskCase: Decodable { let text: String; let expected: String }
        struct SnippetCase: Decodable { let text: String; let term: String; let expected: String }
        struct SnippetItem: Decodable { let location: String?; let title: String?; let note: String?; let tags: [String] }
        struct RecordSnippetCase: Decodable { let item: SnippetItem; let query: String; let expected: String? }
        struct OnThisDayItem: Decodable { let id: String; let date: String }
        struct OnThisDayPick: Decodable { let id: String; let yearsAgo: Int; let sameDay: Bool; let phrase: String }
        struct OnThisDayCase: Decodable { let name: String; let items: [OnThisDayItem]; let today: String; let expected: [OnThisDayPick] }
        struct ShortNamesCase: Decodable { let names: [String]; let expected: String? }
        struct LTNSPerson: Decodable { let id: String; let meetings: Int; let lastDay: Int }
        struct LongTimeNoSeeCase: Decodable { let name: String; let people: [LTNSPerson]; let today: Int; let expected: [String] }
        struct DupPerson: Decodable { let id: UUID; let name: String; let organization: String?; let phones: [String]; let emails: [String]; let englishName: String? }
        struct CardEnglishNameCase: Decodable { let name: String; let lines: [String]; let person: String; let expected: String? }
        struct DupGroup: Decodable { let ids: [UUID]; let reasons: [String] }
        struct DuplicateCase: Decodable { let name: String; let people: [DupPerson]; let distinct: [String]; let expected: [DupGroup] }
        struct RomanizeCase: Decodable { let hangul: String; let spelling: String; let expected: Bool }
        struct RecencyPerson: Decodable { let name: String; let createdAt: Double; let lastRecordAt: Double? }
        struct RecencyCase: Decodable { let name: String; let people: [RecencyPerson]; let expected: [String] }
        struct TimelineRecord: Decodable { let id: String; let occurredAt: Double; let createdAt: Double; let minute: Int? }
        struct TimelineCase: Decodable { let name: String; let records: [TimelineRecord]; let expected: [String] }
        struct ValidationCase: Decodable { let name: String; let expected: String? }
        struct RecordSaveCase: Decodable { let title: String?; let note: String?; let expected: Bool }
        struct NoonCase: Decodable { let iso: String; let timeZone: String; let expectedEpoch: Double }
        struct ApproxCase: Decodable {
            let iso: String; let timeZone: String; let precision: Int; let expectedEpoch: Double; let expectedLabel: String?
        }
        struct Record: Decodable {
            let id: UUID; let displayTitle: String; let title: String?; let note: String?
            let location: String?; let tags: [String]
        }
        struct Person: Decodable {
            let id: UUID; let name: String; let nickname: String?; let organization: String?
            let role: String?; let relationshipType: String?; let metThrough: String?
            let firstNote: String?; let keyNote: String?; let tags: [String]; let records: [Record]; let englishName: String?; let pastOrganizations: String?
        }
        struct Hit: Decodable { let personID: UUID; let kind: String; let evidence: String; let recordID: UUID? }
        struct Query: Decodable { let query: String; let expected: [Hit] }
        struct Search: Decodable { let people: [Person]; let queries: [Query] }
        struct JosaExpected: Decodable { let eulReul: String; let gwaWa: String; let iGa: String }
        struct JosaCase: Decodable { let text: String; let expected: JosaExpected }
        struct FoldedCase: Decodable { let input: String; let expected: String }
        struct ChosungTerm: Decodable { let term: String; let expected: Bool }
        struct ChosungCase: Decodable { let text: String; let initials: String; let terms: [ChosungTerm] }
        struct CatalogEntry: Decodable { let tag: String; let people: Int; let records: Int }
        struct SuggestCase: Decodable { let input: String; let chosen: [String]; let expected: [String] }
        struct CatalogCase: Decodable {
            let name: String; let personTags: [[String]]; let recordTags: [[String]]
            let expected: [CatalogEntry]; let suggest: [SuggestCase]
        }
        struct RenameCase: Decodable { let name: String; let tags: [String]; let from: String; let to: String; let expected: [String] }
        struct FilterItem: Decodable { let type: String?; let tags: [String] }
        struct FilterQuery: Decodable { let type: String?; let tag: String?; let expected: [Int] }
        struct FilterCase: Decodable { let name: String; let items: [FilterItem]; let filters: [FilterQuery] }
        struct TypeChoiceCase: Decodable { let input: [String?]; let expected: [String] }
        struct DetailLayoutCase: Decodable {
            let input: String?; let order: [String]; let hidden: [String]; let visible: [String]; let stored: String
        }
        struct DetailLabelCase: Decodable { let key: String; let label: String }
        struct DetailMoveCase: Decodable { let stored: String?; let source: [Int]; let destination: Int; let expected: [String] }
        struct ExportContact: Decodable { let label: String; let value: String }
        struct ExportRecord: Decodable {
            let date: String; let type: String; let title: String; let note: String?; let location: String?
            let tags: [String]?; let companions: [String]?
        }
        struct ExportPerson: Decodable {
            let name: String; let nickname: String?; let organization: String?; let role: String?
            let relationshipType: String?; let metThrough: String?; let introducer: String?; let birthday: String?
            let tags: [String]?; let contacts: [ExportContact]?; let firstMet: String?; let firstNote: String?
            let records: [ExportRecord]?; let exportedOn: String
            let specialDays: [ExportContact]?; let keyNote: String?; let talkItems: [String]?
        }
        struct PlannedRecordRaw: Decodable { let id: UUID; let day: Int; let createdDay: Int; let updatedDay: Int; let dayPrecise: Bool; let minute: Int?; let createdMinute: Int?; let updatedMinute: Int? }
        struct PlannedExpected: Decodable { let upcoming: [UUID]; let awaiting: [UUID] }
        struct PlannedPhrase: Decodable { let day: Int; let expected: String }
        struct TimeCase: Decodable { let minute: Int; let text: String; let sortKey: Int }
        struct MilestoneRecordRaw: Decodable { let id: UUID; let day: Int; let year: Int }
        struct MilestoneRaw: Decodable { let kind: String; let day: Int; let year: Int; let count: Int?; let recordID: UUID?; let title: String }
        struct MilestoneCase: Decodable {
            let name: String; let records: [MilestoneRecordRaw]; let firstMetDay: Int?; let firstMetYear: Int?; let today: Int
            let expected: [MilestoneRaw]; let summary: String?
        }
        struct PlannedCase: Decodable {
            let name: String; let records: [PlannedRecordRaw]; let today: Int; let window: Int; let nowMinute: Int?
            let expected: PlannedExpected; let followUps: [UUID]; let dayReminders: [UUID]; let phrases: [PlannedPhrase]
        }
        struct DayReminderMinuteCase: Decodable { let meeting: Int?; let preferred: Int; let expected: Int }
        struct RepeatUpcoming: Decodable { let today: String; let expected: String? }
        struct RepeatCase: Decodable { let rule: Int; let date: String; let anchorDay: Int?; let next: String?; let describe: String; let upcoming: [RepeatUpcoming] }
        struct RepeatDueCase: Decodable { let day: Int; let updatedDay: Int; let today: Int; let expected: Bool }
        struct DDayCase: Decodable { let day: Int; let today: Int; let expected: String }
        struct FootnoteExpected: Decodable { let head: String; let rest: String }
        struct FootnoteCase: Decodable { let text: String; let expected: FootnoteExpected }
        struct LinkExpected: Decodable { let kind: String; let id: String; let person: String? }
        struct LinkCase: Decodable { let url: String; let expected: LinkExpected? }
        struct FinderItem: Decodable { let id: String; let date: String; let location: String?; let title: String?; let note: String?; let tags: [String] }
        struct FinderRange: Decodable { let period: String; let from: Int; let to: Int; let today: Int }
        struct FinderQuery: Decodable { let period: String?; let place: String?; let query: String; let expected: [String] }
        struct FinderCase: Decodable { let name: String; let today: String; let items: [FinderItem]; let ranges: [FinderRange]; let queries: [FinderQuery] }
        struct PlaceCase: Decodable { let name: String; let locations: [String?]; let limit: Int; let expected: [String] }
        struct PlaceRecentCase: Decodable { let name: String; let locations: [String?]; let current: String?; let expected: [String] }
        struct SavedLabelRaw: Decodable { let name: String; let members: [String] }
        struct SavedNameCase: Decodable { let name: String; let members: [String]; let labels: [SavedLabelRaw]; let expected: String? }
        struct ExportCase: Decodable { let name: String; let person: ExportPerson; let expected: String }

        let dayReminderMinute: [DayReminderMinuteCase]
        let repeatRule: [RepeatCase]
        let repeatDue: [RepeatDueCase]
        let widgetDDay: [DDayCase]
        let footnoteSplit: [FootnoteCase]
        let appLink: [LinkCase]
        let recordFinder: [FinderCase]
        let placeCatalog: [PlaceCase]
        let placeRecent: [PlaceRecentCase]
        let savedCommunityName: [SavedNameCase]
        let tags: [TagCase]
        let tagSplit: [SplitCase]
        let displayTitle: [TitleCase]
        let nameSort: [SortCase]
        let recencySort: [RecencyCase]
        let relativeDay: [DayCase]
        let contactName: [ContactNameCase]
        let contactNote: [ContactNoteCase]
        let contactSplit: [ContactSplitCase]
        let contactFromContact: [ContactFromContactCase]
        let presetChoices: [PresetChoicesCase]
        let choiceEditing: [ChoiceEditingCase]
        let yearInReview: [YearReviewCase]
        let labelPriority: [LabelPriorityCase]
        let communityColor: [CommunityColorCase]
        let communityColorAssign: [ColorAssignCase]
        let choiceOps: [ChoiceOpsCase]
        let louvain: [LouvainCase]
        let splitConnected: [ComponentSplitCase]
        let communityName: [NamingCase]
        let inputReadiness: [ReadinessCase]
        let temporal: [TemporalCase]
        let dyadMetrics: [DyadCase]
        let spanText: [SpanCase]
        let networkOverview: [OverviewCase]
        let traitBuckets: [TraitCase]
        let graphEdges: [GraphCase]
        let acquaintanceSuggestions: [SuggestionCase]
        let recentCompanions: [RecentCompanionsCase]
        let plannedMeetings: [PlannedCase]
        let timeOfDay: [TimeCase]
        let milestones: [MilestoneCase]
        let birthdays: [BirthdayCase]
        let reminders: [ReminderCase]
        let vcardEncode: [VEncodeCase]
        let vcardParse: [VParseCase]
        let importMatch: [VMatchCase]
        let cardParse: [CardCase]
        let cardMask: [CardMaskCase]
        let phoneFormat: [CardMaskCase]
        let searchSnippet: [SnippetCase]
        let recordSnippet: [RecordSnippetCase]
        let onThisDay: [OnThisDayCase]
        let shortNames: [ShortNamesCase]
        let longTimeNoSee: [LongTimeNoSeeCase]
        let duplicateGroups: [DuplicateCase]
        let romanize: [RomanizeCase]
        let cardEnglishName: [CardEnglishNameCase]
        let timelineSort: [TimelineCase]
        let validation: [ValidationCase]
        let recordSave: [RecordSaveCase]
        let dayNoon: [NoonCase]
        let approxDate: [ApproxCase]
        let search: Search
        let josa: [JosaCase]
        let folded: [FoldedCase]
        let chosung: [ChosungCase]
        let tagCatalog: [CatalogCase]
        let tagRename: [RenameCase]
        let listFilter: [FilterCase]
        let typeChoices: [TypeChoiceCase]
        let personExport: [ExportCase]
        let detailLayout: [DetailLayoutCase]
        let detailLabels: [DetailLabelCase]
        let detailMove: [DetailMoveCase]
    }

    /// `Bundle.module` 대신 소스 위치에서 직접 읽는다 — 리눅스에서 더 단순하고 확실하다.
    static func loadGolden() throws -> Golden {
        let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let url = here.appendingPathComponent("Golden/expected.json")
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(Golden.self, from: data)
    }

    func testGoldenFileIsPresent() throws {
        let golden = try Self.loadGolden()
        XCTAssertGreaterThanOrEqual(golden.search.queries.count, 10,
                                    "기댓값 사례가 너무 적습니다. Tools/golden/generate.py 를 돌렸나요?")
    }

    func testTagNormalization() throws {
        for c in try Self.loadGolden().tags {
            XCTAssertEqual(TagNormalizer.normalizeList(c.input), c.expected, c.name)
        }
    }

    func testTagSplit() throws {
        for c in try Self.loadGolden().tagSplit {
            XCTAssertEqual(TagNormalizer.parse(c.input), c.expected, c.name)
        }
    }

    func testDisplayTitle() throws {
        for c in try Self.loadGolden().displayTitle {
            XCTAssertEqual(DisplayTitle.make(title: c.title, note: c.note), c.expected, c.name)
        }
    }

    func testNameSort() throws {
        for c in try Self.loadGolden().nameSort {
            let people = c.people.map { (name: $0.name, createdAt: Date(timeIntervalSince1970: $0.createdAt)) }
            let sorted = people.sorted(by: NameSort.areInIncreasingOrder).map(\.name)
            XCTAssertEqual(sorted, c.expected, c.name)
        }
    }

    func testRecencySortHelperMatchesComparator() throws {
        for c in try Self.loadGolden().recencySort {
            let sorted = RecencySort.sorted(c.people,
                                            lastRecordAt: { $0.lastRecordAt.map { Date(timeIntervalSince1970: $0) } },
                                            name: { $0.name },
                                            createdAt: { Date(timeIntervalSince1970: $0.createdAt) }).map(\.name)
            XCTAssertEqual(sorted, c.expected, c.name)
        }
    }

    func testNameSortHelperMatchesComparator() throws {
        for c in try Self.loadGolden().nameSort {
            let sorted = NameSort.sorted(c.people, name: { $0.name }, createdAt: { Date(timeIntervalSince1970: $0.createdAt) }).map(\.name)
            XCTAssertEqual(sorted, c.expected, c.name)
        }
    }

    func testRelativeDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        func noon(_ iso: String) throws -> Date {
            let parts = iso.split(separator: "-").compactMap { Int($0) }
            return try XCTUnwrap(calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)), iso)
        }
        for c in try Self.loadGolden().relativeDay {
            XCTAssertEqual(RelativeDay.phrase(from: try noon(c.from), to: try noon(c.to), calendar: calendar), c.expected, "\(c.from) → \(c.to)")
        }
    }

    func testContactName() throws {
        for c in try Self.loadGolden().contactName {
            XCTAssertEqual(ContactName.compose(given: c.given, family: c.family), c.expected, "\(c.given) / \(c.family)")
        }
    }

    func testContactNote() throws {
        for c in try Self.loadGolden().contactNote {
            XCTAssertEqual(ContactNote.compose(phones: c.phones, emails: c.emails), c.expected)
        }
    }

    func testBusinessCardParser() throws {
        for c in try Self.loadGolden().cardParse {
            let got = BusinessCardParser.parse(c.lines.map { CardLine(text: $0.text, height: $0.height) })
            XCTAssertEqual(got.name, c.expected.name, "\(c.name) — 이름")
            XCTAssertEqual(got.organization, c.expected.organization, "\(c.name) — 소속")
            XCTAssertEqual(got.role, c.expected.role, "\(c.name) — 직무")
            XCTAssertEqual(got.phones, c.expected.phones, "\(c.name) — 전화")
            XCTAssertEqual(got.emails, c.expected.emails, "\(c.name) — 메일")
            XCTAssertEqual(got.lines, c.expected.lines, "\(c.name) — 줄")
            XCTAssertEqual(got.contact, c.expected.contact.fields, "\(c.name) — 연락 수단 칸")
        }
    }

    /// 명함 읽기 시험의 가린 복사 (이슈 127) — 파이썬 `card_mask` 와 글자 하나 다르지 않게.
    func testCardMask() throws {
        for c in try Self.loadGolden().cardMask {
            XCTAssertEqual(CardMasking.mask(c.text), c.expected, "가림 — \(c.text)")
        }
    }

    /// 찾기 결과의 글 조각 (이슈 158) — 파이썬 `search_snippet` 과 같게.
    func testSearchSnippet() throws {
        for c in try Self.loadGolden().searchSnippet {
            XCTAssertEqual(SearchSnippet.make(c.text, term: TextNormalization.folded(c.term)), c.expected, "조각 — \(c.term)")
        }
    }

    /// 찾은 기록의 걸린 곳 한 줄 (이슈 158) — 파이썬 `record_snippet` 과 같게.
    func testRecordSnippet() throws {
        for c in try Self.loadGolden().recordSnippet {
            let item = RecordFinder.Item(day: 0, location: c.item.location, title: c.item.title, note: c.item.note, tags: c.item.tags)
            XCTAssertEqual(RecordFinder.snippet(item, query: c.query), c.expected, "기록 조각 — \(c.query)")
        }
    }

    /// 이날의 추억 (이슈 159) — 파이썬 `on_this_day` 와 같게.
    func testOnThisDay() throws {
        func civil(_ text: String) -> CivilDate {
            let parts = text.split(separator: "-").compactMap { Int($0) }
            return CivilDate(year: parts[0], month: parts[1], day: parts[2])
        }
        for c in try Self.loadGolden().onThisDay {
            let got = OnThisDay.pick(c.items.map { OnThisDay.Item(id: $0.id, date: civil($0.date)) }, today: civil(c.today))
            XCTAssertEqual(got.map(\.id), c.expected.map(\.id), "\(c.name) — 차례")
            XCTAssertEqual(got.map(\.yearsAgo), c.expected.map(\.yearsAgo), "\(c.name) — 몇 년 전")
            XCTAssertEqual(got.map(\.sameDay), c.expected.map(\.sameDay), "\(c.name) — 같은 날")
            XCTAssertEqual(got.map(\.phrase), c.expected.map(\.phrase), "\(c.name) — 문구")
        }
    }

    /// 좁은 칸의 함께할 사람 (이슈 183) — 파이썬 `short_names` 와 같게.
    func testShortNames() throws {
        for c in try Self.loadGolden().shortNames {
            XCTAssertEqual(ShortNames.phrase(c.names), c.expected, "\(c.names)")
        }
    }

    /// 오랜만인 사람 (이슈 183) — 파이썬 `long_time_no_see` 와 같은 사람 · 차례.
    func testLongTimeNoSee() throws {
        for c in try Self.loadGolden().longTimeNoSee {
            let people = c.people.map { LongTimeNoSee.Person(id: $0.id, meetings: $0.meetings, lastDay: $0.lastDay) }
            XCTAssertEqual(LongTimeNoSee.pick(people, today: c.today), c.expected, c.name)
        }
        XCTAssertEqual(LongTimeNoSee.minMeetings, 3)
        XCTAssertEqual(LongTimeNoSee.minGap, 60)
        XCTAssertEqual(LongTimeNoSee.maxGap, 730)
        XCTAssertEqual(LongTimeNoSee.limit, 4)
    }

    /// 같은 사람 후보 (이슈 166 · D-92) — 파이썬 `duplicate_groups` 와 같은 묶음 · 근거.
    func testDuplicateGroups() throws {
        for c in try Self.loadGolden().duplicateGroups {
            let people = c.people.map {
                DuplicateFinder.Person(id: $0.id, name: $0.name, organization: $0.organization, phones: $0.phones, emails: $0.emails, englishName: $0.englishName)
            }
            let got = DuplicateFinder.groups(people, distinct: Set(c.distinct))
            XCTAssertEqual(got.map(\.ids), c.expected.map(\.ids), "\(c.name) — 묶음")
            XCTAssertEqual(got.map { $0.reasons.map(\.label) }, c.expected.map(\.reasons), "\(c.name) — 근거")
        }
    }

    /// 명함의 영문 이름 (이슈 167 · D-93) — 파이썬 `card_english_name` 과 같게.
    func testCardEnglishName() throws {
        for c in try Self.loadGolden().cardEnglishName {
            XCTAssertEqual(DuplicateFinder.englishName(in: c.lines, for: c.person), c.expected, c.name)
        }
    }

    func testRomanize() throws {
        for c in try Self.loadGolden().romanize {
            XCTAssertEqual(DuplicateFinder.romanizations(of: c.hangul).contains(c.spelling), c.expected, "\(c.hangul) — \(c.spelling)")
        }
    }

    /// 전화번호 한 모양 (이슈 139) — 파이썬 `phone_format` 과 같게.
    func testPhoneFormat() throws {
        for c in try Self.loadGolden().phoneFormat {
            XCTAssertEqual(PhoneFormat.normalized(c.text), c.expected, "번호 — \(c.text)")
        }
    }

    func testDyadMetrics() throws {
        for c in try Self.loadGolden().dyadMetrics {
            let records = c.records.map { MetricRecord(id: $0.id, day: $0.day, type: $0.type) }
            let got = DyadMetricsCalculator.compute(records: records, firstMetDay: c.firstMetDay, today: c.today)
            let e = c.expected
            XCTAssertEqual(got.total, e.total, "\(c.name) — 건수")
            XCTAssertEqual(got.lastYear, e.lastYear, "\(c.name) — 12개월")
            XCTAssertEqual(got.daysSinceLast, e.daysSinceLast, "\(c.name) — 마지막 기록")
            XCTAssertEqual(got.spanDays, e.spanDays, "\(c.name) — 인연 기간")
            XCTAssertEqual(got.spanDays.map(MetricText.span(days:)), e.spanText, "\(c.name) — 인연 기간 글")
            XCTAssertEqual(got.spanFromFirstMeeting, e.spanFromFirstMeeting, c.name)
            XCTAssertEqual(got.perMonth.map { Int(($0 * 10).rounded(.toNearestOrAwayFromZero)) }, e.perMonthTenths, "\(c.name) — 빈도")
            XCTAssertEqual(got.perMonth.map(MetricText.frequency(perMonth:)), e.frequencyText, "\(c.name) — 빈도 글")
            XCTAssertEqual(got.trend?.rawValue, e.trend, "\(c.name) — 추세")
            XCTAssertEqual(got.recentHalf, e.recentHalf, c.name)
            XCTAssertEqual(got.previousHalf, e.previousHalf, c.name)
            XCTAssertEqual(got.diversityClass?.rawValue, e.diversityClass, "\(c.name) — 다양성")
            XCTAssertEqual(got.typeCounts.map(\.type), e.typeCounts.map(\.type), "\(c.name) — 유형")
            XCTAssertEqual(got.typeCounts.map(\.count), e.typeCounts.map(\.count), "\(c.name) — 유형 건수")
            XCTAssertEqual(got.pastIDs, e.pastIDs, "\(c.name) — 근거")
            XCTAssertEqual(got.lastYearIDs, e.lastYearIDs, c.name)
            XCTAssertEqual(got.recentHalfIDs, e.recentHalfIDs, c.name)
            XCTAssertEqual(got.previousHalfIDs, e.previousHalfIDs, c.name)
            XCTAssertEqual(got.firstID, e.firstID, c.name)
            XCTAssertEqual(got.lastID, e.lastID, c.name)
        }
    }

    func testSpanText() throws {
        for c in try Self.loadGolden().spanText {
            XCTAssertEqual(MetricText.span(days: c.days), c.expected, "\(c.days)일")
        }
    }

    func testNetworkOverview() throws {
        for c in try Self.loadGolden().networkOverview {
            let people = c.people.map { OverviewPerson(id: $0.id, name: $0.name, firstMetDay: $0.firstMetDay, lastDay: $0.lastDay) }
            let got = NetworkOverview.compute(people: people, today: c.today, yearStart: c.yearStart, yearEnd: c.yearEnd, neglectDays: c.neglectDays)
            XCTAssertEqual(got.total, c.expected.total, c.name)
            XCTAssertEqual(got.activeCount, c.expected.activeCount, c.name)
            XCTAssertEqual(got.newThisYearIDs, c.expected.newThisYearIDs, "\(c.name) — 올해")
            XCTAssertEqual(got.quietIDs, c.expected.quietIDs, "\(c.name) — 최근 기록 없음")
            XCTAssertEqual(got.noRecordIDs, c.expected.noRecordIDs, "\(c.name) — 기록 없음")
        }
    }

    func testTraitBuckets() throws {
        for c in try Self.loadGolden().traitBuckets {
            let got = TraitDistribution.buckets(c.items.map { (id: $0.id, values: $0.values) }, limit: c.limit)
            XCTAssertEqual(got.map(\.label), c.expected.map(\.label), c.name)
            XCTAssertEqual(got.map(\.count), c.expected.map(\.count), c.name)
            XCTAssertEqual(got.map(\.ids), c.expected.map(\.ids), c.name)
            XCTAssertEqual(got.map(\.isUnspecified), c.expected.map(\.isUnspecified), c.name)
            XCTAssertEqual(got.map(\.isRest), c.expected.map(\.isRest), c.name)
        }
    }

    func testGraphEdges() throws {
        for c in try Self.loadGolden().graphEdges {
            let people = c.people.map { GraphPerson(id: $0.id, name: $0.name, organization: $0.organization, introducedBy: $0.introducedBy) }
            let ties = c.ties.compactMap { pair in pair.count == 2 ? (pair[0], pair[1]) : nil }
            let got = RelationGraph.edges(people: people, records: c.records, ties: ties, organizationCliqueLimit: c.cliqueLimit)
            XCTAssertEqual(got.map(\.a), c.expected.map(\.a), c.name)
            XCTAssertEqual(got.map(\.b), c.expected.map(\.b), c.name)
            XCTAssertEqual(got.map(\.together), c.expected.map(\.together), c.name)
            XCTAssertEqual(got.map(\.introduced), c.expected.map(\.introduced), c.name)
            XCTAssertEqual(got.map(\.sameOrganization), c.expected.map(\.sameOrganization), c.name)
            XCTAssertEqual(got.map(\.acquainted), c.expected.map(\.acquainted), "\(c.name) — 아는 사이")
            for (g, e) in zip(got, c.expected) {
                XCTAssertEqual(g.togetherWeight, e.togetherWeight, accuracy: 1e-9, "\(c.name) — 기록 무게 \(e.a)-\(e.b)")
            }
        }
    }

    func testAcquaintanceSuggestions() throws {
        for c in try Self.loadGolden().acquaintanceSuggestions {
            let people = c.people.map { GraphPerson(id: $0.id, name: $0.name, organization: $0.organization, introducedBy: $0.introducedBy) }
            let ties = c.ties.compactMap { pair in pair.count == 2 ? (pair[0], pair[1]) : nil }
            let edges = RelationGraph.edges(people: people, records: c.records, ties: ties)
            let got = AcquaintanceSuggestions.suggest(people: people, edges: edges, declined: c.declined, limit: c.limit)
            XCTAssertEqual(got.map(\.a), c.expected.map(\.a), c.name)
            XCTAssertEqual(got.map(\.b), c.expected.map(\.b), c.name)
            XCTAssertEqual(got.map(\.together), c.expected.map(\.together), "\(c.name) — 함께한 기록")
            XCTAssertEqual(got.map(\.introducer), c.expected.map(\.introducer), "\(c.name) — 소개한 사람")
        }
    }

    func testRecentCompanions() throws {
        for c in try Self.loadGolden().recentCompanions {
            let entries = c.records.map { record in
                RecentCompanions.Entry(occurredAt: Date(timeIntervalSince1970: record.occurredAt),
                                       createdAt: Date(timeIntervalSince1970: record.createdAt),
                                       participants: record.participants.map { RecentCompanions.Participant(id: $0.id, name: $0.name) })
            }
            XCTAssertEqual(RecentCompanions.pick(entries, excluding: Set(c.excluding), limit: c.limit), c.expected, c.name)
        }
    }

    func testPlannedMeetings() throws {
        for c in try Self.loadGolden().plannedMeetings {
            let entries = c.records.map {
                PlannedMeetings.Entry(id: $0.id, day: $0.day, createdDay: $0.createdDay, updatedDay: $0.updatedDay,
                                      isDayPrecise: $0.dayPrecise, minute: $0.minute,
                                      createdMinute: $0.createdMinute, updatedMinute: $0.updatedMinute)
            }
            let got = PlannedMeetings.plan(entries, today: c.today, nowMinute: c.nowMinute, window: c.window)
            XCTAssertEqual(got.upcoming, c.expected.upcoming, "\(c.name) — 다가오는 만남")
            XCTAssertEqual(got.awaiting, c.expected.awaiting, "\(c.name) — 결과를 적을 만남")
            XCTAssertEqual(PlannedMeetings.followUps(entries, today: c.today), c.followUps, "\(c.name) — 결과 적기 알림")
            XCTAssertEqual(PlannedMeetings.dayReminders(entries, today: c.today), c.dayReminders, "\(c.name) — 약속 당일 알림")
            for p in c.phrases {
                XCTAssertEqual(PlannedMeetings.upcomingPhrase(day: p.day, today: c.today), p.expected, c.name)
            }
        }
        XCTAssertEqual(PlannedMeetings.window, 60, "정답표의 PLANNED_WINDOW 와 같다")
        XCTAssertEqual(PlannedMeetings.followUpLimit, 4, "정답표의 FOLLOW_UP_LIMIT 와 같다")
        XCTAssertEqual(PlannedMeetings.dayReminderLimit, 4, "정답표의 DAY_REMINDER_LIMIT 와 같다")
        XCTAssertEqual(PlannedMeetings.dayReminderLead, 60, "정답표의 DAY_REMINDER_LEAD 와 같다")
        for c in try Self.loadGolden().dayReminderMinute {
            XCTAssertEqual(PlannedMeetings.dayReminderMinute(meeting: c.meeting, preferred: c.preferred), c.expected,
                           "약속 당일 알림 시각 — 약속 \(String(describing: c.meeting)) · 알림 \(c.preferred)")
        }
    }

    private static func civil(_ text: String) -> CivilDate {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        return CivilDate(year: parts[0], month: parts[1], day: parts[2])
    }

    private static func iso(_ date: CivilDate) -> String {
        String(format: "%04d-%02d-%02d", date.year, date.month, date.day)
    }

    /// 반복 약속 (1.1.9 · FR-069).
    func testRepeatRule() throws {
        for c in try Self.loadGolden().repeatRule {
            let rule = RepeatRule.of(c.rule)
            let date = Self.civil(c.date)
            XCTAssertEqual(rule.next(after: date, anchorDay: c.anchorDay).map(Self.iso), c.next, "\(c.rule) \(c.date) — 다음 회차")
            XCTAssertEqual(RepeatRule.describe(rule, on: date, anchorDay: c.anchorDay), c.describe, "\(c.rule) \(c.date) — 이름")
            XCTAssertEqual(CivilDate(dayNumber: date.dayNumber), date, "날 번호를 오가도 같은 날")
            for u in c.upcoming {
                XCTAssertEqual(rule.nextUpcoming(after: date, anchorDay: c.anchorDay, today: Self.civil(u.today)).map(Self.iso), u.expected,
                               "\(c.rule) \(c.date) — 오늘 \(u.today) 뒤의 첫 회차")
            }
        }
        for c in try Self.loadGolden().repeatDue {
            XCTAssertEqual(RepeatRule.isDue(day: c.day, updatedDay: c.updatedDay, today: c.today), c.expected,
                           "다음 회차 만들 때 — 날 \(c.day) · 고친 날 \(c.updatedDay) · 오늘 \(c.today)")
        }
    }

    /// 위젯의 D-day 글씨 · 위젯 → 앱 URL (1.1.9 · FR-075).
    func testFootnoteSplit() throws {
        for c in try Self.loadGolden().footnoteSplit {
            let got = Footnote.split(c.text)
            XCTAssertEqual(got.head, c.expected.head, "첫 문장 — \(c.text)")
            XCTAssertEqual(got.rest, c.expected.rest, "나머지 — \(c.text)")
        }
    }

    func testWidgetDDayAndAppLink() throws {
        let golden = try Self.loadGolden()
        for c in golden.widgetDDay {
            XCTAssertEqual(WidgetSummary.dDay(day: c.day, today: c.today), c.expected, "D-day — 날 \(c.day) · 오늘 \(c.today)")
        }
        for c in golden.appLink {
            let url = try XCTUnwrap(URL(string: c.url))
            let parsed = AppLink.parse(url)
            switch (parsed, c.expected) {
            case (nil, nil):
                break
            case (.person(let id)?, let e?):
                XCTAssertEqual(e.kind, "person", c.url)
                XCTAssertEqual(id.uuidString, e.id, c.url)
            case (.record(let id, let person)?, let e?):
                XCTAssertEqual(e.kind, "record", c.url)
                XCTAssertEqual(id.uuidString, e.id, c.url)
                XCTAssertEqual(person.uuidString, e.person, c.url)
            default:
                XCTFail("URL 풀기가 정답표와 다르다 — \(c.url): \(String(describing: parsed)) vs \(String(describing: c.expected))")
            }
        }
        // 만든 URL 이 다시 풀린다.
        let person = UUID(), record = UUID()
        XCTAssertEqual(AppLink.parse(try XCTUnwrap(AppLink.person(person))), .person(person))
        XCTAssertEqual(AppLink.parse(try XCTUnwrap(AppLink.record(record, person: person))), .record(record, person: person))
        XCTAssertEqual(AppLink.parse(try XCTUnwrap(AppLink.review(year: 2026, month: 12))), .review(year: 2026, month: 12))
        XCTAssertEqual(AppLink.parse(try XCTUnwrap(AppLink.review(year: 2026, month: nil))), .review(year: 2026, month: nil))
    }

    /// 기간 · 장소로 찾기 (1.1.9 · FR-072).
    func testRecordFinder() throws {
        for c in try Self.loadGolden().recordFinder {
            let today = Self.civil(c.today)
            for r in c.ranges {
                let period = try XCTUnwrap(RecordPeriod(rawValue: r.period))
                XCTAssertEqual(today.dayNumber, r.today, "\(c.name) — 오늘의 날 번호")
                XCTAssertEqual(RecordFinder.range(period, today: today), r.from...r.to, "\(c.name) — \(r.period)")
            }
            let items = c.items.map {
                (id: $0.id, item: RecordFinder.Item(day: Self.civil($0.date).dayNumber, location: $0.location, title: $0.title,
                                                    note: $0.note, tags: $0.tags))
            }
            for q in c.queries {
                let range = try q.period.map { RecordFinder.range(try XCTUnwrap(RecordPeriod(rawValue: $0)), today: today) }
                let got = items.filter { RecordFinder.matches($0.item, range: range, place: q.place, query: q.query) }.map(\.id)
                XCTAssertEqual(got, q.expected, "\(c.name) — \(q.period ?? "-") · \(q.place ?? "-") · \(q.query)")
            }
        }
    }

    /// 자주 쓴 장소 (1.1.9 · FR-072).
    func testPlaceCatalog() throws {
        for c in try Self.loadGolden().placeCatalog {
            XCTAssertEqual(PlaceCatalog.top(c.locations, limit: c.limit), c.expected, c.name)
        }
        XCTAssertEqual(PlaceCatalog.limit, 6, "정답표의 기본 한도와 같다")
    }

    /// 함께 갔던 장소 (이슈 177 · FR-083) — 파이썬 `place_recent` 와 같게.
    func testPlaceRecent() throws {
        for c in try Self.loadGolden().placeRecent {
            XCTAssertEqual(PlaceCatalog.recent(c.locations, excluding: c.current), c.expected, c.name)
        }
        XCTAssertEqual(PlaceCatalog.recentLimit, 5)
    }

    /// 고쳐 둔 모임 이름 (1.1.9 · FR-071).
    func testSavedCommunityName() throws {
        for c in try Self.loadGolden().savedCommunityName {
            let labels = c.labels.map { CommunityNaming.SavedLabel(name: $0.name, members: $0.members) }
            XCTAssertEqual(CommunityNaming.saved(members: c.members, labels: labels), c.expected, c.name)
        }
    }

    func testRelationshipMilestones() throws {
        for c in try Self.loadGolden().milestones {
            let records = c.records.map { RelationshipMilestones.Record(id: $0.id, day: $0.day, year: $0.year) }
            let got = RelationshipMilestones.make(records: records, firstMetDay: c.firstMetDay, firstMetYear: c.firstMetYear, today: c.today)
            XCTAssertEqual(got.map(\.kind.rawValue), c.expected.map(\.kind), "\(c.name) — 종류")
            XCTAssertEqual(got.map(\.day), c.expected.map(\.day), "\(c.name) — 날")
            XCTAssertEqual(got.map(\.year), c.expected.map(\.year), "\(c.name) — 해")
            XCTAssertEqual(got.map(\.count), c.expected.map(\.count), "\(c.name) — 수")
            XCTAssertEqual(got.map(\.recordID), c.expected.map(\.recordID), "\(c.name) — 기록")
            XCTAssertEqual(got.map(\.title), c.expected.map(\.title), "\(c.name) — 이름")
            XCTAssertEqual(RelationshipMilestones.summary(records: records, firstMetDay: c.firstMetDay, firstMetYear: c.firstMetYear,
                                                          today: c.today), c.summary, "\(c.name) — 한 줄")
        }
        XCTAssertEqual(RelationshipMilestones.countThresholds, [10, 50, 100, 200, 500, 1000], "정답표의 MILESTONE_THRESHOLDS 와 같다")
    }

    func testTimeOfDay() throws {
        for c in try Self.loadGolden().timeOfDay {
            XCTAssertEqual(TimeOfDay.text(c.minute), c.text, "\(c.minute)분")
            XCTAssertEqual(TimeOfDay.sortKey(c.minute), c.sortKey, "\(c.minute)분 차례")
        }
        XCTAssertEqual(TimeOfDay.sortKey(nil), TimeOfDay.noTime, "시각 없음은 그날의 끝")
        XCTAssertEqual(TimeOfDay.noTime, 1440)
    }

    func testBirthdayRule() throws {
        for c in try Self.loadGolden().birthdays {
            XCTAssertEqual(BirthdayRule.isValid(month: c.month, day: c.day, year: c.year), c.valid, "\(c.text) 맞는 날인가")
            XCTAssertEqual(BirthdayRule.text(month: c.month, day: c.day, year: c.year), c.text)
        }
    }

    func testReminderPlanner() throws {
        func civil(_ parts: [Int]?) -> CivilDate? {
            guard let parts, parts.count == 3 else { return nil }
            return CivilDate(year: parts[0], month: parts[1], day: parts[2])
        }
        for c in try Self.loadGolden().reminders {
            let people = c.people.map { p in
                ReminderPlanner.Person(id: p.id, name: p.name, birthMonth: p.birthMonth, birthDay: p.birthDay,
                                       firstMet: civil(p.firstMet), lastRecord: civil(p.lastRecord),
                                       registered: civil(p.registered) ?? CivilDate(year: 2000, month: 1, day: 1),
                                       cadenceMonths: p.cadenceMonths, muteBirthday: p.muteBirthday ?? false,
                                       specialDays: (p.specialDays ?? []).map {
                                           ReminderPlanner.SpecialDay(id: $0.id, label: $0.label, month: $0.month, day: $0.day,
                                                                      year: $0.year, remind: $0.remind)
                                       })
            }
            let options = ReminderPlanner.Options(birthdays: c.options.birthdays, anniversaries: c.options.anniversaries,
                                                  cadence: c.options.cadence, specialDays: c.options.specialDays ?? false)
            let got = ReminderPlanner.plan(people, today: civil(c.today)!, options: options, limit: c.limit)
            XCTAssertEqual(got.map(\.id), c.expected.map(\.id), c.name)
            XCTAssertEqual(got.map(\.kind.rawValue), c.expected.map(\.kind), "\(c.name) — 종류")
            XCTAssertEqual(got.map { [$0.date.year, $0.date.month, $0.date.day] }, c.expected.map(\.date), "\(c.name) — 날짜")
            XCTAssertEqual(got.map(\.title), c.expected.map(\.title), "\(c.name) — 제목")
            XCTAssertEqual(got.map(\.body), c.expected.map(\.body), "\(c.name) — 본문")
        }
    }

    private static func fields(_ f: Golden.VFieldsRaw) -> ContactFields {
        ContactFields(mobile: f.mobile, office: f.office, fax: f.fax, email: f.email, other: f.other)
    }

    private static func person(_ p: Golden.VPersonRaw) -> VCardPerson {
        VCardPerson(name: p.name, nickname: p.nickname ?? "", organization: p.organization ?? "", role: p.role ?? "",
                    fields: fields(p.fields), birthMonth: p.birthMonth, birthDay: p.birthDay, birthYear: p.birthYear,
                    anniversaries: (p.anniversaries ?? []).map { VCardDate(label: $0.label, month: $0.month, day: $0.day, year: $0.year) })
    }

    func testVCardEncode() throws {
        for c in try Self.loadGolden().vcardEncode {
            XCTAssertEqual(VCard.encode(c.people.map(Self.person)), c.expected, c.name)
        }
    }

    func testVCardParse() throws {
        for c in try Self.loadGolden().vcardParse {
            XCTAssertEqual(VCard.parse(c.text), c.expected.map(Self.person), c.name)
        }
    }

    func testImportMatch() throws {
        for c in try Self.loadGolden().importMatch {
            let existing = c.existing.map { ImportMatcher.Existing(id: $0.id, name: $0.name, fields: Self.fields($0.fields)) }
            let got = ImportMatcher.classify(c.incoming.map(Self.person), existing: existing)
            XCTAssertEqual(got.map(\.verdict.rawValue), c.expected.map(\.verdict), c.name)
            XCTAssertEqual(got.map(\.existingID), c.expected.map(\.existingID), "\(c.name) — 누구와")
        }
    }

    func testLouvain() throws {
        for c in try Self.loadGolden().louvain {
            let links = c.links.map { CommunityDetection.Link(i: $0.i, j: $0.j, weight: $0.weight) }
            let got = CommunityDetection.louvain(nodeCount: c.nodeCount, links: links, resolution: c.resolution)
            XCTAssertEqual(got.communities, c.expected.communities, "\(c.name) — 그룹")
            XCTAssertEqual(got.modularity, c.expected.modularity, accuracy: 1e-9, "\(c.name) — 모듈성")
        }
    }

    func testSplitConnected() throws {
        for c in try Self.loadGolden().splitConnected {
            let links = c.links.map { CommunityDetection.Link(i: $0.i, j: $0.j, weight: $0.weight) }
            XCTAssertEqual(CommunityDetection.splitConnected(c.communities, nodeCount: c.nodeCount, links: links), c.expected, c.name)
        }
    }

    func testCommunityName() throws {
        for c in try Self.loadGolden().communityName {
            let members = c.members.map { CommunityNaming.Member(organization: $0.organization, tags: $0.tags ?? [], metThrough: $0.metThrough) }
            XCTAssertEqual(CommunityNaming.suggest(members), c.expected, c.name)
        }
    }

    func testInputReadiness() throws {
        for c in try Self.loadGolden().inputReadiness {
            let i = c.input
            let got = InputReadiness.evaluate(ReadinessInput(
                people: i.people, withFirstMet: i.withFirstMet, withRelationshipType: i.withRelationshipType,
                withMetThrough: i.withMetThrough, withRecords: i.withRecords, strongEdges: i.strongEdges, linkedPeople: i.linkedPeople))
            XCTAssertEqual(got.map(\.feature.rawValue), c.expected.map(\.feature), c.name)
            XCTAssertEqual(got.map(\.level.rawValue), c.expected.map(\.level), "\(c.name) — 단계")
            XCTAssertEqual(got.map(\.current), c.expected.map(\.current), "\(c.name) — 지금")
            XCTAssertEqual(got.map(\.hint), c.expected.map(\.hint), "\(c.name) — 할 일")
            for (g, e) in zip(got, c.expected) {
                XCTAssertEqual(g.progress, e.progress, accuracy: 1e-9, "\(c.name) — \(e.feature) 막대")
            }
            XCTAssertEqual(InputReadiness.summary(got), c.summary, "\(c.name) — 한 줄")
        }
    }

    func testTemporalNetwork() throws {
        for c in try Self.loadGolden().temporal {
            let slices = TemporalNetwork.slices(
                members: c.people.map { TemporalNetwork.Member(firstMetDay: $0.firstMetDay, introducedBy: $0.introducedBy) },
                meetings: c.records.map { TemporalNetwork.Meeting(day: $0.day, participants: $0.participants) },
                ties: c.ties.map { ($0[0], $0[1]) },
                sliceDays: c.sliceDays)
            XCTAssertEqual(slices.count, c.slices.count, c.name)
            for (got, want) in zip(slices, c.slices) {
                let at = "\(c.name) — 시점 \(want.day)"
                XCTAssertEqual(got.day, want.day, at)
                XCTAssertEqual(got.present, want.present, "\(at) 있던 사람")
                XCTAssertEqual(got.linked, want.linked, "\(at) 이어진 사람")
                XCTAssertEqual(got.status.rawValue, want.status, "\(at) 상태")
                XCTAssertEqual(got.communities, want.communities, "\(at) 모임")
                XCTAssertEqual(got.edges.map { [$0.a, $0.b] }, want.edges.map { [Int($0[0]), Int($0[1])] }, "\(at) 선")
                for (g, w) in zip(got.edges, want.edges) {
                    XCTAssertEqual(g.weight, w[2], accuracy: 1e-9, "\(at) 무게 \(g.a)-\(g.b)")
                }
            }
            let changes = TemporalNetwork.changes(slices)
            XCTAssertEqual(changes.map(\.slice), c.changes.map(\.slice), "\(c.name) — 변화 시점")
            XCTAssertEqual(changes.map(\.kind.rawValue), c.changes.map(\.kind), "\(c.name) — 변화 종류")
            XCTAssertEqual(changes.map(\.members), c.changes.map(\.members), "\(c.name) — 변화 구성원")
            for t in c.thresholdChanges {
                let other = TemporalNetwork.changes(slices, threshold: t.threshold)
                let at = "\(c.name) — 문턱 \(t.threshold)"
                XCTAssertEqual(other.map(\.slice), t.changes.map(\.slice), at)
                XCTAssertEqual(other.map(\.kind.rawValue), t.changes.map(\.kind), at)
                XCTAssertEqual(other.map(\.members), t.changes.map(\.members), at)
            }
        }
    }

    func testPresetChoices() throws {
        for c in try Self.loadGolden().presetChoices {
            XCTAssertEqual(RelationshipPresets.choices(presets: c.presets, used: c.used), c.expected, c.name)
        }
    }

    func testChoiceEditing() throws {
        for c in try Self.loadGolden().choiceEditing {
            let setting = c.setting.map { ChoiceSetting(items: $0.items, hidden: $0.hidden) }
            XCTAssertEqual(ChoiceEditing.choices(presets: c.presets, fixed: c.fixed, setting: setting, used: c.used), c.expected, c.name)
            XCTAssertEqual(ChoiceEditing.hidden(fixed: c.fixed, setting: setting), c.hidden, "\(c.name) — 숨긴 것")
        }
        XCTAssertEqual(ChoiceKind.metThrough.fixed, [RelationshipPresets.introducedLabel])
        XCTAssertEqual(ChoiceKind.relationshipType.presets, RelationshipPresets.relationshipTypes)
    }

    func testYearInReview() throws {
        for c in try Self.loadGolden().yearInReview {
            let records = c.records.map {
                YearInReview.Record(id: $0.id, day: $0.day, year: $0.year, month: $0.month, type: $0.type, participants: $0.participants)
            }
            let people = c.people.map {
                YearInReview.Person(id: $0.id, firstMetDay: $0.firstMetDay, firstMetYear: $0.firstMetYear, sortKey: $0.sortKey)
            }
            XCTAssertEqual(YearInReview.years(records: records, people: people, today: c.today, currentYear: c.currentYear), c.years,
                           "\(c.name) — 고를 수 있는 해")
            let got = YearInReview.make(year: c.year, records: records, people: people, today: c.today)
            let e = c.expected
            XCTAssertEqual(got.year, e.year, c.name)
            XCTAssertEqual(got.recordCount, e.recordCount, "\(c.name) — 기록")
            XCTAssertEqual(got.previousRecordCount, e.previousRecordCount, "\(c.name) — 작년 기록")
            XCTAssertEqual(got.peopleCount, e.peopleCount, "\(c.name) — 함께한 사람")
            XCTAssertEqual(got.newlyMet, e.newlyMet, "\(c.name) — 처음 만난 사람")
            XCTAssertEqual(got.fresh, e.fresh, "\(c.name) — 새로")
            XCTAssertEqual(got.returning, e.returning, "\(c.name) — 다시")
            XCTAssertEqual(got.resting, e.resting, "\(c.name) — 쉬어 간")
            XCTAssertEqual(got.monthly, e.monthly, "\(c.name) — 달마다")
            XCTAssertEqual(got.unknownMonth, e.unknownMonth, "\(c.name) — 달 모름")
            XCTAssertEqual(got.busiestMonth, e.busiestMonth, "\(c.name) — 가장 많은 달")
            XCTAssertEqual(got.types.map(\.type), e.types.map(\.type), "\(c.name) — 유형")
            XCTAssertEqual(got.types.map(\.count), e.types.map(\.count), "\(c.name) — 유형 수")
            XCTAssertEqual(got.monthRecords, e.monthRecords, "\(c.name) — 달마다 기록")
            func entries(_ raw: [Golden.YearEntryRaw]) -> [YearInReview.Entry] {
                raw.map { YearInReview.Entry(id: $0.id, record: $0.record, day: $0.day) }
            }
            XCTAssertEqual(got.together, entries(e.together), "\(c.name) — 함께한 사람 명단")
            XCTAssertEqual(got.freshPeople, entries(e.freshPeople), "\(c.name) — 새로 명단")
            XCTAssertEqual(got.returningPeople, entries(e.returningPeople), "\(c.name) — 다시 명단")
            XCTAssertEqual(got.restingPeople, entries(e.restingPeople), "\(c.name) — 쉬어 간 명단")
        }
    }

    func testLabelPriority() throws {
        for c in try Self.loadGolden().labelPriority {
            let items = c.items.map { LabelPriority.Item(index: $0.index, community: $0.community, records: $0.records, nameKey: $0.nameKey) }
            XCTAssertEqual(LabelPriority.order(items, first: c.first), c.expected, c.name)
        }
    }

    func testCommunityColor() throws {
        for c in try Self.loadGolden().communityColor {
            XCTAssertEqual(CommunityColor.index(for: c.name), c.expected, c.name)
        }
        XCTAssertEqual(CommunityColor.count, 8, "Palette 의 모임 색 여덟과 같다")
        for c in try Self.loadGolden().communityColorAssign {
            let groups = c.groups.map { CommunityColor.Group(name: $0.name, size: $0.size, x: $0.x, y: $0.y) }
            XCTAssertEqual(CommunityColor.assign(groups), c.expected, c.name)
        }
    }

    func testChoiceOps() throws {
        for c in try Self.loadGolden().choiceOps {
            let got: (items: [String], hidden: [String])
            switch c.op {
            case "add": got = ChoiceEditing.adding(c.value, to: c.items, hidden: c.hidden)
            case "hide": got = ChoiceEditing.hiding(c.value, in: c.items, hidden: c.hidden, fixed: c.fixed)
            case "remove": got = ChoiceEditing.removing(c.value, in: c.items, hidden: c.hidden, presets: c.presets ?? [])
            default: got = ChoiceEditing.showing(c.value, in: c.items, hidden: c.hidden)
            }
            XCTAssertEqual(got.items, c.expected.items, "\(c.name) — 보이는 것")
            XCTAssertEqual(got.hidden, c.expected.hidden, "\(c.name) — 숨긴 것")
        }
    }

    /// 지우기 단추를 보일 말 (이슈 121) — 숨긴 것 · 기본이 아님 · 적힌 사람 없음, 셋 다일 때만.
    func testChoiceRemovable() {
        XCTAssertTrue(ChoiceEditing.removable("단골·생활", hidden: ["단골·생활"], presets: ["생활"], usedCount: 0))
        XCTAssertFalse(ChoiceEditing.removable("단골·생활", hidden: ["단골·생활"], presets: ["생활"], usedCount: 2), "적힌 사람이 있으면 막는다")
        XCTAssertFalse(ChoiceEditing.removable("생활", hidden: ["생활"], presets: ["생활"], usedCount: 0), "기본 선택지는 숨기기만")
        XCTAssertFalse(ChoiceEditing.removable("단골·생활", hidden: [], presets: ["생활"], usedCount: 0), "숨긴 것만")
    }

    func testContactSplit() throws {
        for c in try Self.loadGolden().contactSplit {
            XCTAssertEqual(ContactSorter.split(c.text), c.expected.fields, "\(c.text.debugDescription)")
        }
    }

    func testContactFromContact() throws {
        for c in try Self.loadGolden().contactFromContact {
            let phones = c.phones.map { ContactSorter.LabeledValue(label: $0.label, value: $0.value) }
            XCTAssertEqual(ContactSorter.fromContact(phones: phones, emails: c.emails), c.expected.fields,
                           "\(c.phones.map(\.label))")
        }
    }

    func testRecencySort() throws {
        for c in try Self.loadGolden().recencySort {
            let sorted = c.people.sorted {
                RecencySort.areInIncreasingOrder(
                    (lastRecordAt: $0.lastRecordAt.map { Date(timeIntervalSince1970: $0) }, name: $0.name, createdAt: Date(timeIntervalSince1970: $0.createdAt)),
                    (lastRecordAt: $1.lastRecordAt.map { Date(timeIntervalSince1970: $0) }, name: $1.name, createdAt: Date(timeIntervalSince1970: $1.createdAt)))
            }.map(\.name)
            XCTAssertEqual(sorted, c.expected, c.name)
        }
    }

    func testTimelineSort() throws {
        for c in try Self.loadGolden().timelineSort {
            let sorted = c.records.sorted {
                TimelineSort.areInIncreasingOrder(
                    (occurredAt: Date(timeIntervalSince1970: $0.occurredAt), minute: $0.minute, createdAt: Date(timeIntervalSince1970: $0.createdAt)),
                    (occurredAt: Date(timeIntervalSince1970: $1.occurredAt), minute: $1.minute, createdAt: Date(timeIntervalSince1970: $1.createdAt)))
            }.map(\.id)
            XCTAssertEqual(sorted, c.expected, c.name)
        }
    }

    func testNameValidation() throws {
        for c in try Self.loadGolden().validation {
            XCTAssertEqual(PersonValidation.nameProblem(c.name), c.expected, "이름 \(c.name.prefix(12))…")
        }
    }

    func testRecordSaveRule() throws {
        for c in try Self.loadGolden().recordSave {
            XCTAssertEqual(RecordValidation.canSave(title: c.title, note: c.note), c.expected,
                           "title=\(c.title ?? "nil") note=\(c.note ?? "nil")")
        }
    }

    func testDayNoon() throws {
        let parser = ISO8601DateFormatter()
        for c in try Self.loadGolden().dayNoon {
            let date = try XCTUnwrap(parser.date(from: c.iso), c.iso)
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = try XCTUnwrap(TimeZone(identifier: c.timeZone), c.timeZone)
            let noon = DayNormalizer.noon(of: date, calendar: calendar)
            XCTAssertEqual(noon.timeIntervalSince1970, c.expectedEpoch, accuracy: 0.5, "\(c.iso) in \(c.timeZone)")
        }
    }

    /// 대략 날짜 (FR-033) — 정밀도에 맞춰 접은 정오(UTC)와 보이는 글.
    func testApproximateDate() throws {
        let parser = ISO8601DateFormatter()
        for c in try Self.loadGolden().approxDate {
            let date = try XCTUnwrap(parser.date(from: c.iso), c.iso)
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = try XCTUnwrap(TimeZone(identifier: c.timeZone), c.timeZone)
            let precision = DatePrecision.of(c.precision)
            let stored = ApproximateDate.noon(of: date, precision: precision, calendar: calendar)
            let name = "\(c.iso) in \(c.timeZone) · \(c.precision)"
            XCTAssertEqual(stored.timeIntervalSince1970, c.expectedEpoch, accuracy: 0.5, name)
            XCTAssertEqual(ApproximateDate.label(of: stored, precision: precision), c.expectedLabel, name)
        }
    }

    /// 비교 · 검색 열쇠 — 발음 구별 기호를 빼고(이슈 22), 한글은 그대로.
    func testFolded() throws {
        for c in try Self.loadGolden().folded {
            XCTAssertEqual(TextNormalization.folded(c.input), c.expected, c.input.debugDescription)
        }
    }

    /// 태그 모음 (FR-026) — 쓰인 수 · 표기 · 차례 · 자동완성.
    func testTagCatalog() throws {
        for c in try Self.loadGolden().tagCatalog {
            let catalog = TagCatalog(personTags: c.personTags, recordTags: c.recordTags)
            XCTAssertEqual(catalog.entries.map { "\($0.tag)|\($0.people)|\($0.records)" },
                           c.expected.map { "\($0.tag)|\($0.people)|\($0.records)" }, c.name)
            for s in c.suggest {
                XCTAssertEqual(catalog.suggestions(for: s.input, excluding: s.chosen), s.expected, "\(c.name) '\(s.input)'")
            }
        }
    }

    /// 한 사람 내보내기 (FR-014) — Markdown 글 전체.
    func testPersonExport() throws {
        for c in try Self.loadGolden().personExport {
            let p = c.person
            let person = PersonExport.Person(
                name: p.name, nickname: p.nickname, organization: p.organization, role: p.role,
                relationshipType: p.relationshipType, metThrough: p.metThrough, introducer: p.introducer,
                birthday: p.birthday, tags: p.tags ?? [],
                contacts: (p.contacts ?? []).map { PersonExport.Contact(label: $0.label, value: $0.value) },
                firstMet: p.firstMet, firstNote: p.firstNote,
                records: (p.records ?? []).map {
                    PersonExport.Record(date: $0.date, type: $0.type, title: $0.title, note: $0.note,
                                        location: $0.location, tags: $0.tags ?? [], companions: $0.companions ?? [])
                },
                exportedOn: p.exportedOn,
                specialDays: (p.specialDays ?? []).map { PersonExport.Contact(label: $0.label, value: $0.value) },
                keyNote: p.keyNote, talkItems: p.talkItems ?? [])
            XCTAssertEqual(PersonExport.markdown(person), c.expected, c.name)
        }
    }

    /// 태그 이름 바꾸기 · 합치기 (FR-026).
    func testTagRename() throws {
        for c in try Self.loadGolden().tagRename {
            XCTAssertEqual(TagCatalog.renamed(c.tags, from: c.from, to: c.to), c.expected, c.name)
        }
    }

    /// 목록 거르기 (FR-013).
    func testListFilter() throws {
        let golden = try Self.loadGolden()
        for c in golden.listFilter {
            for f in c.filters {
                let got = c.items.indices.filter {
                    ListFilter.matches(type: c.items[$0].type, tags: c.items[$0].tags, wantedType: f.type, wantedTag: f.tag)
                }
                XCTAssertEqual(got, f.expected, "\(c.name) \(f.type ?? "-") \(f.tag ?? "-")")
            }
        }
        for c in golden.typeChoices {
            XCTAssertEqual(ListFilter.typeChoices(c.input), c.expected, "\(c.input)")
        }
    }

    /// 사람 상세의 칸 차례 (D-56) — 읽기 · 저장 글 · 보이는 칸 · 끌어 옮기기 · 이름.
    func testDetailLayout() throws {
        let golden = try Self.loadGolden()
        for c in golden.detailLayout {
            let layout = DetailLayout(stored: c.input)
            XCTAssertEqual(layout.order.map(\.rawValue), c.order, "\(c.input ?? "nil") 차례")
            XCTAssertEqual(layout.order.filter(layout.isHidden).map(\.rawValue), c.hidden, "\(c.input ?? "nil") 숨김")
            XCTAssertEqual(layout.visible.map(\.rawValue), c.visible, "\(c.input ?? "nil") 보이는 칸")
            XCTAssertEqual(layout.stored, c.stored, "\(c.input ?? "nil") 저장 글")
            XCTAssertEqual(DetailLayout(stored: layout.stored), layout, "\(c.input ?? "nil") 저장 글을 다시 읽어도 같다")
        }
        XCTAssertEqual(DetailSection.allCases.map(\.rawValue), golden.detailLabels.map(\.key))
        XCTAssertEqual(DetailSection.allCases.map(\.label), golden.detailLabels.map(\.label))
        for c in golden.detailMove {
            var layout = DetailLayout(stored: c.stored)
            layout.move(fromOffsets: IndexSet(c.source), toOffset: c.destination)
            XCTAssertEqual(layout.order.map(\.rawValue), c.expected, "\(c.source) → \(c.destination)")
        }
    }

    /// 초성 검색 (FR-036) — 초성 글과, 검색어마다 찾는지.
    func testChosung() throws {
        for c in try Self.loadGolden().chosung {
            let text = FoldedText(c.text)
            XCTAssertEqual(Chosung.initials(text.folded), c.initials, c.text)
            for term in c.terms {
                XCTAssertEqual(text.contains(TextNormalization.folded(term.term)), term.expected, "'\(c.text)' 에서 '\(term.term)'")
            }
        }
    }

    func testSearch() throws {
        let golden = try Self.loadGolden()
        let people = golden.search.people.map { p in
            SearchablePerson(
                id: p.id, name: p.name, nickname: p.nickname, organization: p.organization,
                role: p.role, relationshipType: p.relationshipType, metThrough: p.metThrough,
                firstNote: p.firstNote, keyNote: p.keyNote, tags: p.tags,
                records: p.records.map {
                    SearchableRecord(id: $0.id, displayTitle: $0.displayTitle, title: $0.title,
                                     note: $0.note, location: $0.location, tags: $0.tags)
                },
                englishName: p.englishName, pastOrganizations: p.pastOrganizations)
        }
        for q in golden.search.queries {
            let hits = SearchMatcher.hits(SearchQuery(parsing: q.query), in: people)
            let got = hits.map { "\($0.personID.uuidString.lowercased())|\($0.kind.label)|\($0.evidence)|\($0.recordID?.uuidString.lowercased() ?? "-")" }
            let want = q.expected.map { "\($0.personID.uuidString.lowercased())|\($0.kind)|\($0.evidence)|\($0.recordID?.uuidString.lowercased() ?? "-")" }
            XCTAssertEqual(got, want, "검색어 '\(q.query)'")
        }
    }

    func testJosa() throws {
        for c in try Self.loadGolden().josa {
            XCTAssertEqual(Josa.eulReul(c.text), c.expected.eulReul, "'\(c.text)' 을/를")
            XCTAssertEqual(Josa.gwaWa(c.text), c.expected.gwaWa, "'\(c.text)' 과/와")
            XCTAssertEqual(Josa.iGa(c.text), c.expected.iGa, "'\(c.text)' 이/가")
        }
    }

    // MARK: - 정답표 밖의 성질

    func testQueryParsing() {
        let query = SearchQuery(parsing: "  #멘토 김 # ")
        XCTAssertEqual(query.terms, [
            SearchQuery.Term(text: "멘토", tagOnly: true),
            SearchQuery.Term(text: "김", tagOnly: false),
        ])
        XCTAssertTrue(SearchQuery(parsing: "   ").isEmpty)
    }

    func testRecordTypeFallsBackToOther() {
        XCTAssertEqual(RecordType.named("nope").key, "other")
        XCTAssertEqual(RecordType.named("meal").label, "식사")
        XCTAssertEqual(RecordType.all.count, 10)
        XCTAssertEqual(RecordType.named("social").label, "친목")
    }
}
