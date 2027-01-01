import Core
import Foundation
import SwiftData

/// 스키마 **15판** — 지금 쓰는 판 (이슈 182 · D-98 · 2026-12-22 사용자).
///
/// 14판에서 **소속 이력**(`CareerEntry` · 사람의 지난 소속 · 직무 · 바뀐 날 · 사유 · 메모)을 더했다 — 새 모델과 옵셔널 관계 하나라 가벼운 옮기기.
/// 기존 칸은 14판과 글자 하나 다르지 않아야 한다. 1판부터 있던 `photoReference`(글자)는 쓰지 않은 채 그대로 둔다.
/// 칸을 또 바꾸면 `SchemaV16` 을 더하고 이 판은 얼린다.
///
/// **CloudKit 제약을 지킨다** (ADR-0001): 유니크 제약 없음 · 모든 속성 기본값 또는 옵셔널 · 모든 관계 옵셔널.
enum SchemaV15: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(15, 0, 0) }
    static var models: [any PersistentModel.Type] { [Person.self, Record.self, Tie.self, RecordPhoto.self, ChoiceList.self, SpecialDay.self, TalkItem.self, RecordTemplate.self, CommunityLabel.self, CareerEntry.self] }

    /// 사람 (요구사항 6.1). 고유 식별자는 `uuid` — `PersistentModel` 이 `id` 를 이미 쓴다.
    @Model
    final class Person {
        var uuid: UUID = UUID()
        var name: String = ""
        var nickname: String?
        /// 영문 이름 (14판 · 이슈 167 · D-93) — 명함 · vCard 의 로마자 이름. 찾기 · 같은 사람 후보가 함께 본다.
        var englishName: String?
        var photoReference: String?
        var organization: String?
        var role: String?
        var relationshipType: String?
        var metThrough: String?
        /// 날짜만 뜻이 있다. 저장할 때 그날 정오로 맞춘다 (요구사항 7.3).
        var firstMetDate: Date?
        /// 처음 만난 날의 정밀도 (6판 · FR-033) — 0 날짜까지 · 1 월까지 · 2 연도만. 월이면 그달 1일, 연도면 1월 1일로 저장한다.
        var firstMetPrecision: Int = 0
        var firstNote: String?
        /// 연락 수단 **기타** (FR-032) — 네 칸에 들지 않는 번호 · 메일 · 메모를 자유 글자로.
        /// 2판까지는 전화 · 메일을 전부 이 한 칸에 담았다 — 3판으로 옮길 때 네 칸으로 나눈다 (이슈 11).
        var contactNote: String?
        /// 휴대전화 (3판 · 이슈 11).
        var mobilePhone: String?
        /// 사무실 전화 (3판).
        var officePhone: String?
        /// 팩스 (3판).
        var faxNumber: String?
        /// 이메일 (3판).
        var email: String?
        /// **나** (3판 · 이슈 12). 목록 맨 위에 따로 서고, 사람 수 · 검색 · 정렬 · 고르기에서 빠진다.
        /// 기록의 참여자가 되지 않는다 — 모든 기록에 나는 늘 있다 (2026-10-18 사용자 결정).
        var isMe: Bool = false
        var tags: [String] = []
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        /// 명함 사진 (FR-050 · 2판). JPEG, 긴 변 1,600px 이하. 저장소 밖 파일로 둔다 — 목록을 읽을 때 같이 올라오지 않게.
        @Attribute(.externalStorage)
        var businessCard: Data?
        /// 사람 사진 (7판 · FR-012). JPEG, 긴 변 1,024px 이하. 명함처럼 저장소 밖 파일로 — 목록을 읽을 때 같이 올라오지 않게.
        @Attribute(.externalStorage)
        var photo: Data?
        /// 생일 (5판 · D-40) — 월 · 일. 둘 다 있어야 뜻이 있다. 연도는 모를 때가 많아 따로 둔다.
        var birthMonth: Int?
        var birthDay: Int?
        /// 태어난 해 (선택).
        var birthYear: Int?
        /// 연락 주기 (5판 · D-40) — 고른 사람만. 이 개월 수만큼 기록이 없으면 한 번 알린다. 비우면 알리지 않는다.
        var contactCadenceMonths: Int?
        /// 이 사람의 생일 알림을 끈다 (10판 · D-77). 기본은 켬(false) — 설정 → 알림의 `생일 당일` 이 켜져 있어야 온다.
        var muteBirthdayReminder: Bool = false
        /// **기억할 것** (11판 · FR-062 · D-78) — 좋아하는 것 · 가족 이름 · 피하는 음식처럼 만나기 전에 꼭 볼 짧은 글. 500자 이하.
        var keyNote: String?
        /// **고정** (11판 · FR-066 · D-78) — 목록 위 고정 칸에 둔다. 기기끼리 맞춰진다.
        var isPinned: Bool = false

        /// 이 사람을 나에게 소개한 사람 (FR-043). 소개자를 지우면 비워진다(nullify).
        var introducedBy: Person?
        @Relationship(inverse: \Person.introducedBy)
        var introduced: [Person]? = []
        /// 참여한 기록 — `Record.participants` 의 역방향 (N:M, FR-042).
        @Relationship(inverse: \Record.participants)
        var records: [Record]? = []
        /// **아는 사이** (4판 · D-30) — 기록 없이 서로 아는 사람. 이 사람이 `first` 인 연결과 `second` 인 연결.
        /// 사람을 지우면 그 사람의 연결도 지운다(cascade) — 상대 사람은 남는다.
        @Relationship(deleteRule: .cascade, inverse: \Tie.first)
        var tiesAsFirst: [Tie]? = []
        @Relationship(deleteRule: .cascade, inverse: \Tie.second)
        var tiesAsSecond: [Tie]? = []
        /// **기념일** (10판 · D-77) — 사람을 지우면 함께 지운다.
        @Relationship(deleteRule: .cascade, inverse: \SpecialDay.person)
        var specialDays: [SpecialDay]? = []
        /// **다음에 이야기할 것** (11판 · FR-063 · D-78) — 사람을 지우면 함께 지운다.
        @Relationship(deleteRule: .cascade, inverse: \TalkItem.person)
        var talkItems: [TalkItem]? = []
        /// 소속 이력 (15판 · 이슈 182 · D-98) — 지난 소속 · 직무. 지금 소속은 `organization` · `role` 칸 그대로.
        @Relationship(deleteRule: .cascade, inverse: \CareerEntry.person)
        var careerEntries: [CareerEntry]? = []

        init(name: String) {
            self.uuid = UUID()
            self.name = name
            let now = Date()
            self.createdAt = now
            self.updatedAt = now
            self.tags = []
        }
    }

    /// 관계 기록 (요구사항 6.2). 참여자 1명 이상에 속한다. 1 ~ 3판과 같다.
    @Model
    final class Record {
        var uuid: UUID = UUID()
        var title: String?
        var recordType: String = "conversation"
        /// 날짜만 뜻이 있다. 그날 정오. 미래 허용 (D-11).
        var occurredAt: Date = Date()
        /// 기록 날짜의 정밀도 (6판 · FR-033) — `Person.firstMetPrecision` 과 같은 뜻.
        var occurredPrecision: Int = 0
        /// 그날의 **시각** (8판 · 빌드 39 · D-63) — 자정부터 센 분(0 ~ 1439). 비우면 시각 없음. 날짜까지 정한 기록에만 둔다.
        /// 날짜 칸(`occurredAt` · 그날 정오 UTC)은 그대로 둔다 — 시각을 거기 섞으면 시차 · 날짜 정리(`DateConvention`)가 흔들린다.
        /// 같은 날 안의 차례를 정한다 (`Core.TimelineSort` · `PlannedMeetings` · 시각 없는 기록은 그날의 끝).
        var occurredMinute: Int?
        /// **반복** (12판 · 이슈 94 · FR-069 · D-79) — `Core.RepeatRule` 의 수. 0 반복 안 함.
        var repeatRule: Int = 0
        /// 매달 같은 날의 처음 날(1 ~ 31) — 31일에 시작한 반복이 2월 28일 뒤 3월 31일로 돌아오게.
        var repeatAnchorDay: Int?
        /// 같은 반복의 회차끼리 같은 값 — 기기 둘이 다음 회차를 따로 만들었을 때 알아보려고.
        var repeatSeriesID: UUID?
        /// 이 회차의 다음 회차를 이미 만들었나 — 하나만 만든다.
        var repeatSpawned: Bool = false
        /// **안 만난 약속** (13판 · 이슈 117 · D-81) — 잡았다가 만나지 못한 약속을 지우지 않고 남긴다.
        /// 타임라인에 흐리게 남고, 만남을 세는 모든 곳(마지막 기록 · 연락 주기 · 돌아보기 · 관계도 · 예정된 만남 · 알림)에서 빠진다 — `countsAsMeeting`.
        var didNotMeet: Bool = false
        var location: String?
        var note: String?
        var tags: [String] = []
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        /// 함께한 사람들. 저장 규칙상 1명 이상이지만 CloudKit 제약 때문에 옵셔널이다.
        var participants: [Person]? = []
        /// 기록 사진 (9판 · FR-058) — 최대 `RecordPhotos.limit` 장. 기록을 지우면 함께 지운다.
        @Relationship(deleteRule: .cascade, inverse: \RecordPhoto.record)
        var photos: [RecordPhoto]? = []

        init(recordType: String = "conversation", occurredAt: Date = Date(), title: String? = nil, note: String? = nil) {
            self.uuid = UUID()
            self.recordType = recordType
            self.occurredAt = occurredAt
            self.title = title
            self.note = note
            let now = Date()
            self.createdAt = now
            self.updatedAt = now
            self.tags = []
        }
    }

    /// **아는 사이 한 줄** (4판 · D-30) — 두 사람이 서로 안다. 방향이 없다(`first` · `second` 는 저장 자리일 뿐).
    /// 사람 ↔ 사람을 바로 잇지 않고 이 객체를 두는 까닭: 다음 묶음(시점에 따른 변화)이 `언제부터 알았나` 를
    /// 연결마다 적는다 — 바로 이으면 그 칸을 둘 곳이 없어 저장 형식을 또 바꿔야 한다.
    @Model
    final class Tie {
        var uuid: UUID = UUID()
        /// 언제부터 알았나 (선택 · 다음 묶음에서 화면에 연다). 비우면 두 사람 중 늦게 만난 날을 쓴다.
        var since: Date?
        var createdAt: Date = Date()
        var first: Person?
        var second: Person?

        /// 관계는 저장소에 넣은 **뒤에** 잇는다 — 넣기 전에 이으면 SwiftData 가 다른 문맥의 객체로 볼 수 있다.
        init(since: Date? = nil) {
            self.uuid = UUID()
            self.createdAt = Date()
            self.since = since
        }
    }

    /// **기록 사진 한 장** (9판 · FR-058 · 2026-11-03 사용자) — 기록 하나에 최대 4장. 긴 변 1,024px JPEG.
    /// 사진을 기록의 배열 칸에 넣지 않고 따로 두는 까닭: 저장소 밖 파일(`externalStorage`)은 칸 하나에 하나라서,
    /// 장마다 객체로 두어야 목록을 읽을 때 사진이 함께 올라오지 않는다.
    @Model
    final class RecordPhoto {
        var uuid: UUID = UUID()
        @Attribute(.externalStorage)
        var data: Data?
        /// 기록 안의 차례 (0부터).
        var position: Int = 0
        var createdAt: Date = Date()
        var record: Record?

        /// 관계는 저장소에 넣은 **뒤에** 잇는다.
        init(data: Data?, position: Int) {
            self.uuid = UUID()
            self.data = data
            self.position = position
            self.createdAt = Date()
        }
    }

    /// **내 선택지** (9판 · FR-035 · 2026-11-03 사용자) — 관계 유형 · 알게 된 경로의 보이는 차례와 숨긴 것.
    /// 종류(`kind`)마다 하나다. 유니크 제약을 둘 수 없어(CloudKit) 기기 둘이 따로 만들면 둘이 될 수 있다 —
    /// 읽을 때 **늦게 고친 것 하나**를 쓴다(`ChoiceStore`).
    @Model
    final class ChoiceList {
        var uuid: UUID = UUID()
        /// `relationshipType` · `metThrough`.
        var kind: String = ""
        /// 보이는 선택지, 보이는 차례대로.
        var items: [String] = []
        /// 숨긴 선택지 — 기본값을 숨겨도 다시 꺼낼 수 있게 기억한다.
        var hidden: [String] = []
        var updatedAt: Date = Date()

        init(kind: String) {
            self.uuid = UUID()
            self.kind = kind
            self.items = []
            self.hidden = []
            self.updatedAt = Date()
        }
    }

    /// **기념일 한 줄** (10판 · 이슈 84 · D-77 · 2026-11-05 사용자) — 결혼기념일 · 입사일 · 기일 · 직접 입력 …
    /// 생일처럼 월 · 일(둘 다 있어야 뜻)과 해(선택). 줄마다 알림을 켜고 끈다 — 설정 → 알림의 `기념일 당일` 이 켜져 있어야 온다.
    @Model
    final class SpecialDay {
        var uuid: UUID = UUID()
        /// 종류 — `결혼기념일` 처럼. 비면 화면은 `기념일`.
        var label: String = ""
        var month: Int = 1
        var day: Int = 1
        /// 해 (선택) — 있으면 `n주년`.
        var year: Int?
        /// 이 줄의 알림 (기본 켬).
        var remind: Bool = true
        /// 사람 안의 차례 (0부터 · 더한 차례).
        var position: Int = 0
        var createdAt: Date = Date()
        var person: Person?

        /// 관계는 저장소에 넣은 **뒤에** 잇는다.
        init(label: String, month: Int, day: Int, year: Int?, remind: Bool, position: Int) {
            self.uuid = UUID()
            self.label = label
            self.month = month
            self.day = day
            self.year = year
            self.remind = remind
            self.position = position
            self.createdAt = Date()
        }
    }
    /// **소속 이력 한 줄** (15판 · 이슈 182 · D-98 · 2026-12-22 사용자 — 조직개편 · 인사이동 · 이직) — 그 사람의 **지난** 소속 · 직무와
    /// 그것이 바뀐 날(= 이 소속을 떠난 날 · 처음 만난 날처럼 정밀도를 고른다) · 사유 · 한 줄 메모. 지금 소속은 사람의 칸이다.
    @Model
    final class CareerEntry {
        var uuid: UUID = UUID()
        var organization: String?
        var role: String?
        /// 바뀐 날 — 날짜만 뜻이 있다(정오). 모르면 nil.
        var changedAt: Date?
        /// 0 날짜까지 · 1 월까지 · 2 연도만 (`firstMetPrecision` 과 같다).
        var changedPrecision: Int = 0
        /// 사유 열쇠 — `Core.CareerReason`(이직 · 인사이동 · 조직개편 · 승진 · 기타). 비면 고르지 않음.
        var reason: String?
        var note: String?
        var createdAt: Date = Date()
        var person: Person?

        /// 관계는 저장소에 넣은 **뒤에** 잇는다.
        init(organization: String?, role: String?, changedAt: Date?, changedPrecision: Int, reason: String?, note: String?) {
            self.uuid = UUID()
            self.organization = organization
            self.role = role
            self.changedAt = changedAt
            self.changedPrecision = changedPrecision
            self.reason = reason
            self.note = note
            self.createdAt = Date()
        }
    }
    /// **다음에 이야기할 것 한 줄** (11판 · 이슈 88 · FR-063 · D-78 · 2026-11-06 사용자) — 다음에 물어볼 것 · 전할 것.
    /// 끝내면 `isDone` (끝낸 것은 접어 둔다). 차례는 만든 때.
    @Model
    final class TalkItem {
        var uuid: UUID = UUID()
        /// 200자 이하.
        var text: String = ""
        var isDone: Bool = false
        var doneAt: Date?
        var createdAt: Date = Date()
        var person: Person?

        /// 관계는 저장소에 넣은 **뒤에** 잇는다.
        init(text: String) {
            self.uuid = UUID()
            self.text = text
            self.createdAt = Date()
        }
    }
    /// **기록 틀** (12판 · 이슈 95 · FR-070 · D-79 · 2026-11-06 사용자) — 자주 쓰는 기록 모양. 함께한 사람은 사람의 `uuid` 글자로
    /// 둔다(사람을 지워도 틀은 남고, 없는 사람은 채울 때 건너뛴다).
    @Model
    final class RecordTemplate {
        var uuid: UUID = UUID()
        var name: String = ""
        var recordType: String = "conversation"
        var title: String?
        var location: String?
        var tags: [String] = []
        var participantIDs: [String] = []
        var createdAt: Date = Date()
        var updatedAt: Date = Date()

        init(name: String) {
            self.uuid = UUID()
            self.name = name
            let now = Date()
            self.createdAt = now
            self.updatedAt = now
        }
    }

    /// **고쳐 둔 모임 이름** (12판 · 이슈 96 · FR-071 · D-79) — 그때 모임의 사람 묶음(`uuid` 글자)과 이름.
    /// 다음에 그리는 모임과 맞춰 보는 규칙은 `Core.CommunityNaming.saved`.
    @Model
    final class CommunityLabel {
        var uuid: UUID = UUID()
        var name: String = ""
        var memberIDs: [String] = []
        var updatedAt: Date = Date()

        init(name: String, memberIDs: [String]) {
            self.uuid = UUID()
            self.name = name
            self.memberIDs = memberIDs
            self.updatedAt = Date()
        }
    }
}

typealias Person = SchemaV15.Person
typealias Record = SchemaV15.Record
typealias Tie = SchemaV15.Tie
typealias RecordPhoto = SchemaV15.RecordPhoto
typealias ChoiceList = SchemaV15.ChoiceList
typealias SpecialDay = SchemaV15.SpecialDay
typealias TalkItem = SchemaV15.TalkItem
typealias RecordTemplate = SchemaV15.RecordTemplate
typealias CommunityLabel = SchemaV15.CommunityLabel
typealias CareerEntry = SchemaV15.CareerEntry

/// 판 사이의 이사 계획.
/// - 1판 → 2판: 칸 하나를 더하는 **가벼운 옮기기**
/// - 3판 → 4판: 아는 사이 연결을 더하는 가벼운 옮기기 (D-30)
/// - 4판 → 5판: 생일 · 연락 주기 칸을 더하는 가벼운 옮기기 (D-40)
/// - 5판 → 6판: 날짜 정밀도 칸 둘을 더하는 가벼운 옮기기 (FR-033)
/// - 6판 → 7판: 사람 사진 칸을 더하는 가벼운 옮기기 (FR-012)
/// - 7판 → 8판: 기록 시각 칸을 더하는 가벼운 옮기기 (D-63)
/// - 8판 → 9판: 기록 사진 · 내 선택지 모델을 더하는 가벼운 옮기기 (FR-058 · FR-035)
/// - 9판 → 10판: 기념일 모델 · 사람의 생일 알림 끄기 칸을 더하는 가벼운 옮기기 (D-77)
/// - 10판 → 11판: 다음에 이야기할 것 모델 · 사람의 기억할 것 · 고정 칸을 더하는 가벼운 옮기기 (D-78)
/// - 11판 → 12판: 기록의 반복 칸 · 기록 틀 · 고쳐 둔 모임 이름 모델을 더하는 가벼운 옮기기 (D-79)
/// - 12판 → 13판: 기록의 안 만난 약속 칸을 더하는 가벼운 옮기기 (D-81)
/// - 13판 → 14판: 사람의 영문 이름 칸을 더하는 가벼운 옮기기 (D-93)
/// - 14판 → 15판: 소속 이력 모델을 더하는 가벼운 옮기기 (D-98)
/// - 2판 → 3판: 칸을 더하고(가벼운 옮기기와 같다), 옮긴 뒤 **한 칸에 들어 있던 연락 수단을 네 칸으로 나눈다** (이슈 11).
///   나누지 못한 글은 기타(`contactNote`)에 그대로 남는다 — 잃는 글이 없다. 이미 네 칸 중 하나라도 찬 사람은 건드리지 않는다.
///
/// 실제 옮겨지는지는 `AppTests/MigrationTests.swift` 가 1판 · 2판 저장소를 디스크에 만들어 연다.
enum SlowConnectionMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self, SchemaV3.self, SchemaV4.self, SchemaV5.self, SchemaV6.self, SchemaV7.self, SchemaV8.self, SchemaV9.self, SchemaV10.self, SchemaV11.self, SchemaV12.self, SchemaV13.self, SchemaV14.self, SchemaV15.self] }
    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self),
            .custom(fromVersion: SchemaV2.self, toVersion: SchemaV3.self, willMigrate: nil, didMigrate: { context in
                ContactMigration.splitContactNotes(in: context)
            }),
            // 3판 → 4판: 연결 객체와 관계를 더할 뿐 — 가벼운 옮기기.
            .lightweight(fromVersion: SchemaV3.self, toVersion: SchemaV4.self),
            // 4판 → 5판: 사람에 옵셔널 칸 넷(생일 · 연락 주기)을 더할 뿐 — 가벼운 옮기기 (D-40).
            .lightweight(fromVersion: SchemaV4.self, toVersion: SchemaV5.self),
            // 5판 → 6판: 기본값이 있는 정밀도 칸 둘을 더할 뿐 — 가벼운 옮기기 (FR-033).
            .lightweight(fromVersion: SchemaV5.self, toVersion: SchemaV6.self),
            // 6판 → 7판: 사람에 옵셔널 사진 칸 하나를 더할 뿐 — 가벼운 옮기기 (FR-012).
            .lightweight(fromVersion: SchemaV6.self, toVersion: SchemaV7.self),
            // 7판 → 8판: 기록에 옵셔널 시각 칸 하나를 더할 뿐 — 가벼운 옮기기 (D-63).
            .lightweight(fromVersion: SchemaV7.self, toVersion: SchemaV8.self),
            // 8판 → 9판: 기록 사진 · 내 선택지 모델을 더할 뿐 — 가벼운 옮기기 (FR-058 · FR-035).
            .lightweight(fromVersion: SchemaV8.self, toVersion: SchemaV9.self),
            // 9판 → 10판: 기념일 모델과 사람의 생일 알림 끄기 칸(기본값)을 더할 뿐 — 가벼운 옮기기 (D-77).
            .lightweight(fromVersion: SchemaV9.self, toVersion: SchemaV10.self),
            // 10판 → 11판: 다음에 이야기할 것 모델과 사람의 옵셔널 · 기본값 칸 둘을 더할 뿐 — 가벼운 옮기기 (D-78).
            .lightweight(fromVersion: SchemaV10.self, toVersion: SchemaV11.self),
            // 11판 → 12판: 기록에 기본값 · 옵셔널 칸 넷과 새 모델 둘을 더할 뿐 — 가벼운 옮기기 (D-79).
            .lightweight(fromVersion: SchemaV11.self, toVersion: SchemaV12.self),
            // 12판 → 13판: 기록에 기본값 있는 칸 하나(안 만난 약속)를 더할 뿐 — 가벼운 옮기기 (D-81).
            .lightweight(fromVersion: SchemaV12.self, toVersion: SchemaV13.self),
            // 13판 → 14판: 사람에 옵셔널 칸 하나(영문 이름)를 더할 뿐 — 가벼운 옮기기 (D-93).
            .lightweight(fromVersion: SchemaV13.self, toVersion: SchemaV14.self),
            // 14판 → 15판: 소속 이력 모델과 사람의 옵셔널 관계 하나를 더할 뿐 — 가벼운 옮기기 (D-98).
            .lightweight(fromVersion: SchemaV14.self, toVersion: SchemaV15.self),
        ]
    }
}

/// 2판 → 3판에서 연락 수단 한 칸을 네 칸으로 (이슈 11). 규칙은 `Core.ContactSorter.split` 하나다.
enum ContactMigration {
    /// 저장에 실패해도 던지지 않는다 — 저장소가 열리지 않는 것보다 나누지 못한 채 여는 편이 낫다.
    /// 이때 글은 기타 칸에 그대로 있다.
    static func splitContactNotes(in context: ModelContext) {
        guard let people = try? context.fetch(FetchDescriptor<SchemaV3.Person>()) else { return }
        var changed = false
        for person in people {
            guard let note = person.contactNote, !note.isEmpty,
                  person.mobilePhone == nil, person.officePhone == nil, person.faxNumber == nil, person.email == nil
            else { continue }
            let fields = ContactSorter.split(note)
            person.mobilePhone = fields.mobile.isEmpty ? nil : fields.mobile
            person.officePhone = fields.office.isEmpty ? nil : fields.office
            person.faxNumber = fields.fax.isEmpty ? nil : fields.fax
            person.email = fields.email.isEmpty ? nil : fields.email
            person.contactNote = fields.other.isEmpty ? nil : fields.other
            changed = true
        }
        if changed { try? context.save() }
    }
}

extension PersistentModel {
    /// 지워졌거나 저장소에서 떨어진 객체인가. **스스로 지우는 화면은 본문 맨 위에서 이것을 본다** —
    /// 시트가 내려가는 순간 SwiftUI 가 한 번 더 그리는데, 그때 값을 읽으면 죽는다
    /// (느린 부자 189번 · CLAUDE.md).
    var isGone: Bool { isDeleted || modelContext == nil }
}

extension SchemaV15.Person {
    /// 다음에 이야기할 것 가운데 끝내지 않은 것 — 더한 차례대로 (11판 · FR-063).
    var openTalkItems: [TalkItem] {
        (talkItems ?? []).filter { !$0.isGone && !$0.isDone }
            .sorted { $0.createdAt != $1.createdAt ? $0.createdAt < $1.createdAt : $0.uuid.uuidString < $1.uuid.uuidString }
    }

    /// 끝낸 것 — 늦게 끝낸 것부터.
    var doneTalkItems: [TalkItem] {
        (talkItems ?? []).filter { !$0.isGone && $0.isDone }
            .sorted { ($0.doneAt ?? $0.createdAt) > ($1.doneAt ?? $1.createdAt) }
    }

    /// 기억할 것이 있는가 (FR-062).
    var hasKeyNote: Bool { !(keyNote ?? "").isEmpty }

    /// 기념일 (10판) — 더한 차례대로. 지운 줄은 뺀다.
    var sortedSpecialDays: [SpecialDay] {
        (specialDays ?? []).filter { !$0.isGone }
            .sorted { $0.position != $1.position ? $0.position < $1.position : $0.createdAt < $1.createdAt }
    }

    /// 목록 보조 정보 (요구사항 6.1 `subtitle`): 소속 · 직무, 둘 다 없으면 관계 유형.
    var subtitle: String? { subtitle(now: Date()) }

    /// 이름 아래 한 줄 — 소속 · 직무, 없으면 관계 유형.
    /// **바뀌는 날이 아직 오지 않은 소속 이력이 있으면 그날까지는 예전 소속**을 보인다(이슈 185 · 2026-12-27 사용자 —
    /// *앞으로 바뀔 소속은 그 시점에 바뀌게*). 소속 칸에는 새 소속이 들어 있고, 그날이 지나면 저절로 그것이 보인다.
    func subtitle(now: Date) -> String? {
        if let held = heldCareer(now: now) {
            let parts = [held.organization, held.role].compactMap { $0 }.filter { !$0.isEmpty }
            if !parts.isEmpty { return parts.joined(separator: " · ") }
        } else if let field = fieldSubtitle {
            return field
        }
        if let relationshipType, !relationshipType.isEmpty { return relationshipType }
        return nil
    }

    /// 소속 칸 그대로 — `느린상회 · 팀장`. 사람 전원을 훑는 곳(관계도)은 이력을 읽지 않게 이것을 쓴다.
    var fieldSubtitle: String? {
        let parts = [organization, role].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// 지금 몸담은 예전 소속 — 바뀌는 날이 아직 오지 않은 이력 가운데 **가장 이른 것**. 없으면 nil(소속 칸이 지금이다).
    func heldCareer(now: Date) -> CareerEntry? {
        var held: CareerEntry?
        for entry in careerEntries ?? [] where !entry.isGone {
            guard let at = entry.changedAt, at > now else { continue }
            if let best = held?.changedAt, best <= at { continue }
            held = entry
        }
        return held
    }

    var hasFirstEncounter: Bool {
        firstMetDate != nil || !(firstNote ?? "").isEmpty
    }

    /// 아는 사이 (D-30) — 두 방향의 연결을 합친 사람들. 지운 사람 · 겹침은 뺀다.
    var acquaintances: [Person] {
        var seen = Set<PersistentIdentifier>()
        let others = (tiesAsFirst ?? []).compactMap(\.second) + (tiesAsSecond ?? []).compactMap(\.first)
        return others.filter { !$0.isGone && $0 !== self && seen.insert($0.persistentModelID).inserted }
    }

    /// 마지막 기록일 (FR-040). 저장하지 않고 기록에서 센다.
    ///
    /// **오늘까지의 기록만** 본다 (전수조사 이슈 20). 예정된 만남(앞날짜 기록, D-11)을 넣으면 목록은
    /// `마지막 기록 5일 후` 라고 쓰면서 돌아보기 · 관계 돌아보기(오늘까지만 셈)는 `6개월 넘게 기록 없음` 이라 해
    /// 같은 사람을 두고 말이 달랐다. 앞날짜 기록만 있는 사람은 아직 기록이 없는 사람으로 본다.
    var lastRecordAt: Date? {
        let calendar = Calendar.current
        let endOfToday = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: Date())) ?? Date()
        // 안 만난 약속은 만남이 아니다 (이슈 117).
        return (records ?? []).filter { !$0.didNotMeet }.map(\.occurredAt).filter { $0 < endOfToday }.max()
    }
}
