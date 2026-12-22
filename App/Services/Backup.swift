import Core
import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// **백업 · 복원** (FR-018 · D-34) — 사람 · 기록 · 아는 사이 · 명함 · 사람 사진 · 기록 사진(9판) · 내 선택지(9판) · 기념일(10판)을 **파일 하나(.json)** 로.
///
/// - 고유 식별자(`uuid`)와 만든 날을 그대로 담아, 복원하면 소개 관계 · 함께한 사람 · 아는 사이가 그대로 이어진다.
/// - 명함 · 사람 사진은 JSON 안에 base64 로 들어간다 — 사람이 많으면 파일이 커진다(명함 1장에 수백 KB).
/// - **복원은 앱이 비어 있을 때만** (D-34) — 지금 자료와 섞이지 않게. 새 기기 · 다시 설치한 뒤에 쓴다.
/// - 만들기 · 복원 모두 **따로 연 문맥**에서 한다 — 사람 5,000명 · 기록 50,000건이어도 주 스레드를 막지 않는다 (이슈 8 · 10).
/// - 사람을 고치는 문은 `PersonStore` 하나지만(CLAUDE.md), 복원은 식별자와 만든 날을 그대로 살려야 해서
///   스키마 이사 · 견본 채우기처럼 모델에 직접 쓴다 — 예외는 이 파일 하나.
struct BackupFile: Codable, Sendable {
    static let format = "slow-connection-backup"
    static let currentVersion = 1

    struct PersonItem: Codable, Sendable {
        var uuid: UUID
        var name: String
        var nickname: String?
        var organization: String?
        var role: String?
        var relationshipType: String?
        var metThrough: String?
        var introducedBy: UUID?
        var firstMetDate: Date?
        var firstNote: String?
        var contactNote: String?
        var mobilePhone: String?
        var officePhone: String?
        var faxNumber: String?
        var email: String?
        var isMe: Bool
        var tags: [String]
        var createdAt: Date
        var updatedAt: Date
        var businessCard: Data?
        /// 5판(빌드 18)부터 — 옛 백업에는 없으니 옵셔널.
        var birthMonth: Int?
        var birthDay: Int?
        var birthYear: Int?
        var contactCadenceMonths: Int?
        /// 6판(빌드 28)부터 — 처음 만난 날의 정밀도(FR-033). 옛 백업에는 없으니 옵셔널(없으면 날짜까지).
        var firstMetPrecision: Int?
        /// 7판(빌드 29)부터 — 사람 사진(FR-012). 옛 백업에는 없으니 옵셔널.
        var photo: Data?
        /// 10판(빌드 59)부터 — 이 사람의 생일 알림 끄기(D-77). 옛 백업에는 없으니 옵셔널(없으면 켬).
        var muteBirthdayReminder: Bool?
        /// 10판(빌드 59)부터 — 기념일(D-77). 옛 백업에는 없으니 옵셔널.
        var specialDays: [SpecialDayItem]?
        /// 11판(빌드 61)부터 — 기억할 것(FR-062) · 고정(FR-066) · 다음에 이야기할 것(FR-063). 옛 백업에는 없으니 옵셔널.
        var keyNote: String?
        var isPinned: Bool?
        var talkItems: [TalkItemItem]?
        /// 14판(빌드 101)부터 — 영문 이름(D-93). 옛 백업에는 없으니 옵셔널.
        var englishName: String? = nil
        /// 15판(빌드 112)부터 — 소속 이력(D-98). 옛 백업에는 없으니 옵셔널.
        var careers: [CareerItem]? = nil
    }

    /// 15판부터 — 소속 이력 한 줄(D-98).
    struct CareerItem: Codable, Sendable {
        var uuid: UUID
        var organization: String?
        var role: String?
        var changedAt: Date?
        var changedPrecision: Int
        var reason: String?
        var note: String?
        var createdAt: Date
    }

    /// 11판(빌드 61)부터 — 다음에 이야기할 것 한 줄(FR-063).
    struct TalkItemItem: Codable, Sendable {
        var uuid: UUID
        var text: String
        var isDone: Bool
        var doneAt: Date?
        var createdAt: Date
    }

    /// 10판(빌드 59)부터 — 기념일 한 줄(D-77).
    struct SpecialDayItem: Codable, Sendable {
        var uuid: UUID
        var label: String
        var month: Int
        var day: Int
        var year: Int?
        var remind: Bool
        var position: Int
        var createdAt: Date
    }

    struct RecordItem: Codable, Sendable {
        var uuid: UUID
        var title: String?
        var recordType: String
        var occurredAt: Date
        var location: String?
        var note: String?
        var tags: [String]
        var participants: [UUID]
        var createdAt: Date
        var updatedAt: Date
        /// 6판(빌드 28)부터 — 기록 날짜의 정밀도(FR-033). 옛 백업에는 없으니 옵셔널.
        var occurredPrecision: Int?
        /// 8판(빌드 39)부터 — 그날의 시각(자정부터 센 분 · D-63). 옛 백업에는 없으니 옵셔널(없으면 시각 없음).
        var occurredMinute: Int?
        /// 9판(빌드 45)부터 — 기록 사진(FR-058 · 차례대로 · 최대 4장). 옛 백업에는 없으니 옵셔널.
        var photos: [Data]?
        /// 12판(빌드 62)부터 — 반복(FR-069). 옛 백업에는 없으니 옵셔널(없으면 반복 안 함).
        var repeatRule: Int?
        var repeatAnchorDay: Int?
        var repeatSeriesID: UUID?
        var repeatSpawned: Bool?
        /// 13판부터 — 안 만난 약속(이슈 117 · D-81). 옛 백업에는 없으니 옵셔널(없으면 만난 기록).
        var didNotMeet: Bool?
    }

    /// 12판(빌드 62)부터 — 기록 틀(FR-070).
    struct TemplateItem: Codable, Sendable {
        var uuid: UUID
        var name: String
        var recordType: String
        var title: String?
        var location: String?
        var tags: [String]
        var participantIDs: [String]
        var createdAt: Date
        var updatedAt: Date
    }

    /// 12판(빌드 62)부터 — 고쳐 둔 모임 이름(FR-071).
    struct CommunityLabelItem: Codable, Sendable {
        var uuid: UUID
        var name: String
        var memberIDs: [String]
        var updatedAt: Date
    }

    /// 9판(빌드 45)부터 — 내 선택지(FR-035). 종류마다 보이는 차례 · 숨긴 것.
    struct ChoiceItem: Codable, Sendable {
        var kind: String
        var items: [String]
        var hidden: [String]
        var updatedAt: Date
    }

    struct TieItem: Codable, Sendable {
        var uuid: UUID
        var first: UUID
        var second: UUID
        var since: Date?
        var createdAt: Date
    }

    var format: String
    var version: Int
    var exportedAt: Date
    var people: [PersonItem]
    var records: [RecordItem]
    var ties: [TieItem]
    /// 9판(빌드 45)부터 — 옛 백업에는 없으니 옵셔널.
    var choices: [ChoiceItem]?
    /// 12판(빌드 62)부터 — 옛 백업에는 없으니 옵셔널.
    var templates: [TemplateItem]?
    var communityLabels: [CommunityLabelItem]?
}

enum Backup {
    enum Failure: LocalizedError, Equatable {
        case notBackup
        case newerVersion(Int)
        case notEmpty

        var errorDescription: String? {
            switch self {
            case .notBackup:
                return "느린 인연의 백업 파일이 아닙니다. 설정의 백업 파일 만들기로 만든 .json 파일을 골라 주세요."
            case .newerVersion(let version):
                return "더 새로운 앱에서 만든 백업입니다 (형식 \(version)). 앱을 최신으로 올린 뒤 다시 시도해 주세요."
            case .notEmpty:
                return "앱에 사람이나 기록이 있으면 복원할 수 없습니다 — 지금 자료와 섞이지 않게 하려는 것입니다. 새 기기나 다시 설치한 뒤에 복원해 주세요."
            }
        }
    }

    struct Summary: Sendable, Equatable {
        let people: Int
        let records: Int
        let ties: Int
        let cards: Int
        /// 사람 사진 (7판 · 빌드 29) — 이슈 45.
        let photos: Int
        /// 기록 사진 (9판 · 빌드 45 · FR-058).
        var recordPhotos: Int = 0
    }

    /// 파일 이름 — `느린인연-백업-2026-10-18.json`.
    static func fileName(now: Date = Date()) -> String {
        let day = now.formatted(.iso8601.year().month().day())
        return "느린인연-백업-\(day)"
    }

    // MARK: - 만들기

    /// 저장소 전체를 백업 파일 내용으로 — 주 스레드 밖에서.
    static func export(container: ModelContainer, now: Date = Date()) async throws -> (data: Data, summary: Summary) {
        try await Task.detached(priority: .userInitiated) {
            let file = makeFile(context: ModelContext(container), now: now)
            let data = try encode(file)
            return (data, summary(of: file))
        }.value
    }

    static func makeFile(context: ModelContext, now: Date = Date()) -> BackupFile {
        var peopleDescriptor = FetchDescriptor<Person>()
        peopleDescriptor.relationshipKeyPathsForPrefetching = [\.introducedBy]
        let people = (try? context.fetch(peopleDescriptor)) ?? []
        var recordDescriptor = FetchDescriptor<Record>()
        recordDescriptor.relationshipKeyPathsForPrefetching = [\.participants]
        let records = (try? context.fetch(recordDescriptor)) ?? []
        var tieDescriptor = FetchDescriptor<Tie>()
        tieDescriptor.relationshipKeyPathsForPrefetching = [\.first, \.second]
        let ties = (try? context.fetch(tieDescriptor)) ?? []
        let choices = ChoiceStore.current(in: context).map {
            BackupFile.ChoiceItem(kind: $0.kind, items: $0.items, hidden: $0.hidden, updatedAt: $0.updatedAt)
        }

        return BackupFile(
            format: BackupFile.format,
            version: BackupFile.currentVersion,
            exportedAt: now,
            people: people.map { item(of: $0) },
            records: records.map { item(of: $0) },
            ties: ties.compactMap { item(of: $0) },
            choices: choices.isEmpty ? nil : choices,
            templates: {
                let items = ((try? context.fetch(FetchDescriptor<RecordTemplate>())) ?? []).filter { !$0.isGone }.map {
                    BackupFile.TemplateItem(uuid: $0.uuid, name: $0.name, recordType: $0.recordType, title: $0.title,
                                            location: $0.location, tags: $0.tags, participantIDs: $0.participantIDs,
                                            createdAt: $0.createdAt, updatedAt: $0.updatedAt)
                }
                return items.isEmpty ? nil : items
            }(),
            communityLabels: {
                let items = ((try? context.fetch(FetchDescriptor<CommunityLabel>())) ?? []).filter { !$0.isGone }.map {
                    BackupFile.CommunityLabelItem(uuid: $0.uuid, name: $0.name, memberIDs: $0.memberIDs, updatedAt: $0.updatedAt)
                }
                return items.isEmpty ? nil : items
            }())
    }

    // MARK: - 값으로 옮기기 — 백업 · 삭제 실행취소(`DeletionUndo`)가 같은 길을 쓴다

    static func item(of p: Person) -> BackupFile.PersonItem {
        BackupFile.PersonItem(
            uuid: p.uuid, name: p.name, nickname: p.nickname, organization: p.organization, role: p.role,
            relationshipType: p.relationshipType, metThrough: p.metThrough, introducedBy: p.introducedBy?.uuid,
            firstMetDate: p.firstMetDate, firstNote: p.firstNote, contactNote: p.contactNote,
            mobilePhone: p.mobilePhone, officePhone: p.officePhone, faxNumber: p.faxNumber, email: p.email,
            isMe: p.isMe, tags: p.tags, createdAt: p.createdAt, updatedAt: p.updatedAt, businessCard: p.businessCard,
            birthMonth: p.birthMonth, birthDay: p.birthDay, birthYear: p.birthYear,
            contactCadenceMonths: p.contactCadenceMonths, firstMetPrecision: p.firstMetPrecision,
            photo: p.photo, muteBirthdayReminder: p.muteBirthdayReminder ? true : nil,
            specialDays: {
                let days = p.sortedSpecialDays.map {
                    BackupFile.SpecialDayItem(uuid: $0.uuid, label: $0.label, month: $0.month, day: $0.day, year: $0.year,
                                              remind: $0.remind, position: $0.position, createdAt: $0.createdAt)
                }
                return days.isEmpty ? nil : days
            }(),
            keyNote: p.keyNote, isPinned: p.isPinned ? true : nil,
            talkItems: {
                let items = (p.openTalkItems + p.doneTalkItems).map {
                    BackupFile.TalkItemItem(uuid: $0.uuid, text: $0.text, isDone: $0.isDone, doneAt: $0.doneAt, createdAt: $0.createdAt)
                }
                return items.isEmpty ? nil : items
            }(),
            englishName: p.englishName,
            careers: {
                let items = (p.careerEntries ?? []).filter { !$0.isGone }.map {
                    BackupFile.CareerItem(uuid: $0.uuid, organization: $0.organization, role: $0.role, changedAt: $0.changedAt,
                                          changedPrecision: $0.changedPrecision, reason: $0.reason, note: $0.note, createdAt: $0.createdAt)
                }
                return items.isEmpty ? nil : items
            }())
    }

    /// 다음에 이야기할 것 · 소속 이력을 값에서 다시 붙인다 (11판 · 15판) — 사람을 저장소에 넣은 **뒤에**.
    static func attachTalkItems(to person: Person, from item: BackupFile.PersonItem, in context: ModelContext) {
        for career in item.careers ?? [] {
            let entry = CareerEntry(organization: career.organization, role: career.role, changedAt: career.changedAt,
                                    changedPrecision: career.changedPrecision, reason: career.reason, note: career.note)
            context.insert(entry)
            entry.uuid = career.uuid
            entry.createdAt = career.createdAt
            entry.person = person
        }
        for talk in item.talkItems ?? [] where !talk.text.isEmpty {
            let entry = TalkItem(text: String(talk.text.prefix(Limits.talkItem)))
            context.insert(entry)
            entry.uuid = talk.uuid
            entry.isDone = talk.isDone
            entry.doneAt = talk.doneAt
            entry.createdAt = talk.createdAt
            entry.person = person
        }
    }

    /// 기념일을 값에서 다시 붙인다 (10판) — 사람을 저장소에 넣은 **뒤에**. 맞지 않는 날(2월 30일)은 넣지 않는다.
    static func attachSpecialDays(to person: Person, from item: BackupFile.PersonItem, in context: ModelContext) {
        for day in item.specialDays ?? [] where BirthdayRule.isValid(month: day.month, day: day.day, year: day.year) {
            let special = SpecialDay(label: day.label, month: day.month, day: day.day, year: day.year,
                                     remind: day.remind, position: day.position)
            context.insert(special)
            special.uuid = day.uuid
            special.createdAt = day.createdAt
            special.person = person
        }
    }

    static func item(of r: Record) -> BackupFile.RecordItem {
        BackupFile.RecordItem(
            uuid: r.uuid, title: r.title, recordType: r.recordType, occurredAt: r.occurredAt,
            location: r.location, note: r.note, tags: r.tags, participants: (r.participants ?? []).map(\.uuid),
            createdAt: r.createdAt, updatedAt: r.updatedAt, occurredPrecision: r.occurredPrecision,
            occurredMinute: r.occurredMinute,
            photos: { let data = r.sortedPhotos.compactMap(\.data); return data.isEmpty ? nil : data }(),
            repeatRule: r.repeatRule == 0 ? nil : r.repeatRule, repeatAnchorDay: r.repeatAnchorDay,
            repeatSeriesID: r.repeatSeriesID, repeatSpawned: r.repeatSpawned ? true : nil,
            didNotMeet: r.didNotMeet ? true : nil)
    }

    /// 기록 사진을 값에서 다시 붙인다 — 기록을 저장소에 넣은 **뒤에**. 많으면 앞의 `RecordPhotos.limit` 장만.
    static func attachPhotos(to record: Record, from item: BackupFile.RecordItem, in context: ModelContext) {
        for (index, data) in (item.photos ?? []).prefix(RecordPhotos.limit).enumerated() {
            let photo = RecordPhoto(data: data, position: index)
            context.insert(photo)
            photo.record = record
        }
    }

    static func item(of t: Tie) -> BackupFile.TieItem? {
        guard let a = t.first?.uuid, let b = t.second?.uuid else { return nil }
        return BackupFile.TieItem(uuid: t.uuid, first: a, second: b, since: t.since, createdAt: t.createdAt)
    }

    /// 사람의 칸을 값에서 채운다 — 관계(소개자)와 `나` 는 부르는 쪽이 정한다.
    static func fill(_ person: Person, from item: BackupFile.PersonItem) {
        person.uuid = item.uuid
        person.name = item.name
        person.nickname = item.nickname
        person.englishName = item.englishName.map { String($0.prefix(Limits.englishName)) }
        person.organization = item.organization
        person.role = item.role
        person.relationshipType = item.relationshipType
        person.metThrough = item.metThrough
        person.firstMetDate = item.firstMetDate
        person.firstMetPrecision = DatePrecision.of(item.firstMetPrecision ?? 0).rawValue
        person.firstNote = item.firstNote
        person.contactNote = item.contactNote
        person.mobilePhone = item.mobilePhone
        person.officePhone = item.officePhone
        person.faxNumber = item.faxNumber
        person.email = item.email
        person.tags = item.tags
        person.createdAt = item.createdAt
        person.updatedAt = item.updatedAt
        person.businessCard = item.businessCard
        person.photo = item.photo
        person.birthMonth = item.birthMonth
        person.birthDay = item.birthDay
        person.birthYear = item.birthYear
        person.contactCadenceMonths = item.contactCadenceMonths
        person.muteBirthdayReminder = item.muteBirthdayReminder ?? false
        person.keyNote = item.keyNote
        person.isPinned = item.isPinned ?? false
    }

    /// 기록의 칸을 값에서 채운다 — 함께한 사람은 부르는 쪽이 잇는다.
    static func fill(_ record: Record, from item: BackupFile.RecordItem) {
        record.uuid = item.uuid
        record.title = item.title
        record.recordType = item.recordType
        record.occurredAt = item.occurredAt
        record.note = item.note
        record.location = item.location
        record.occurredPrecision = DatePrecision.of(item.occurredPrecision ?? 0).rawValue
        record.occurredMinute = record.occurredPrecision == DatePrecision.day.rawValue ? TimeOfDay.clamped(item.occurredMinute) : nil
        record.tags = item.tags
        record.createdAt = item.createdAt
        record.updatedAt = item.updatedAt
        record.repeatRule = RepeatRule.of(item.repeatRule ?? 0).rawValue
        record.repeatAnchorDay = item.repeatAnchorDay
        record.repeatSeriesID = item.repeatSeriesID
        record.repeatSpawned = item.repeatSpawned ?? false
        record.didNotMeet = item.didNotMeet ?? false
    }

    static func summary(of file: BackupFile) -> Summary {
        Summary(people: file.people.count, records: file.records.count, ties: file.ties.count,
                cards: file.people.filter { $0.businessCard != nil }.count,
                photos: file.people.filter { $0.photo != nil }.count,
                recordPhotos: file.records.reduce(0) { $0 + min($1.photos?.count ?? 0, RecordPhotos.limit) })
    }

    // MARK: - 글로 · 글에서

    /// 날짜는 ISO 8601 (천분의 1초까지) — 사람이 열어 봐도 읽힌다.
    static func encode(_ file: BackupFile) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
        }
        return try encoder.encode(file)
    }

    static func decode(_ data: Data) throws -> BackupFile {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            if let date = try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) { return date }
            return try Date(text, strategy: Date.ISO8601FormatStyle())
        }
        let file: BackupFile
        do {
            file = try decoder.decode(BackupFile.self, from: data)
        } catch {
            throw Failure.notBackup
        }
        guard file.format == BackupFile.format else { throw Failure.notBackup }
        guard file.version <= BackupFile.currentVersion else { throw Failure.newerVersion(file.version) }
        return file
    }

    // MARK: - 복원

    /// 비어 있는 저장소에만 복원한다 (D-34). 주 스레드 밖 · 한 번에 저장 · 실패하면 아무것도 남기지 않는다.
    static func restore(_ file: BackupFile, container: ModelContainer) async throws -> Summary {
        try await Task.detached(priority: .userInitiated) {
            try restore(file, into: ModelContext(container))
        }.value
    }

    static func restore(_ file: BackupFile, into context: ModelContext) throws -> Summary {
        let existingPeople = (try? context.fetchCount(FetchDescriptor<Person>())) ?? 0
        let existingRecords = (try? context.fetchCount(FetchDescriptor<Record>())) ?? 0
        guard existingPeople == 0 && existingRecords == 0 else { throw Failure.notEmpty }

        var byID: [UUID: Person] = [:]
        var hasMe = false
        for item in file.people where byID[item.uuid] == nil {
            let person = Person(name: item.name)
            context.insert(person)
            fill(person, from: item)
            attachSpecialDays(to: person, from: item, in: context)
            attachTalkItems(to: person, from: item, in: context)
            // 나는 하나뿐이다 (이슈 12) — 백업에 둘이 있으면 앞의 하나만.
            person.isMe = item.isMe && !hasMe
            if person.isMe { hasMe = true }
            byID[item.uuid] = person
        }
        // 소개 관계는 사람을 다 넣은 뒤에 잇는다. 자기 자신 · 없는 사람은 잇지 않는다.
        for item in file.people {
            guard let introducer = item.introducedBy, introducer != item.uuid,
                  let person = byID[item.uuid], let other = byID[introducer] else { continue }
            person.introducedBy = other
        }
        var restoredRecords = 0
        var seenRecords = Set<UUID>()
        for item in file.records where seenRecords.insert(item.uuid).inserted {
            let participants = item.participants.compactMap { byID[$0] }
            guard !participants.isEmpty else { continue }   // 참여자 없는 기록은 보이지 않는다 — 넣지 않는다.
            let record = Record(recordType: item.recordType, occurredAt: item.occurredAt, title: item.title, note: item.note)
            context.insert(record)
            fill(record, from: item)
            record.participants = participants
            attachPhotos(to: record, from: item, in: context)
            restoredRecords += 1
        }
        var restoredTies = 0
        var seenPairs = Set<[UUID]>()
        for item in file.ties {
            guard item.first != item.second, let a = byID[item.first], let b = byID[item.second] else { continue }
            guard seenPairs.insert([item.first, item.second].sorted { $0.uuidString < $1.uuidString }).inserted else { continue }
            let tie = Tie(since: item.since)
            context.insert(tie)   // 넣고 나서 잇는다 (스키마 4판의 규칙).
            tie.uuid = item.uuid
            tie.createdAt = item.createdAt
            tie.first = a
            tie.second = b
            restoredTies += 1
        }
        // 내 선택지는 백업의 것으로 — 같은 종류가 이미 있으면 지우고 넣는다(종류마다 하나).
        let restoringKinds = Set((file.choices ?? []).map(\.kind))
        for list in (try? context.fetch(FetchDescriptor<ChoiceList>())) ?? [] where restoringKinds.contains(list.kind) {
            context.delete(list)
        }
        for choice in file.choices ?? [] where ChoiceKind(rawValue: choice.kind) != nil {
            let list = ChoiceList(kind: choice.kind)
            context.insert(list)
            list.items = choice.items
            list.hidden = choice.hidden
            list.updatedAt = choice.updatedAt
        }
        // 기록 틀 · 고쳐 둔 모임 이름 (12판) — 같은 식별자가 이미 있으면 건너뛴다.
        let haveTemplates = Set(((try? context.fetch(FetchDescriptor<RecordTemplate>())) ?? []).map(\.uuid))
        for item in file.templates ?? [] where !haveTemplates.contains(item.uuid) && !item.name.isEmpty {
            let template = RecordTemplate(name: item.name)
            context.insert(template)
            template.uuid = item.uuid
            template.recordType = item.recordType
            template.title = item.title
            template.location = item.location
            template.tags = item.tags
            template.participantIDs = item.participantIDs
            template.createdAt = item.createdAt
            template.updatedAt = item.updatedAt
        }
        for item in file.communityLabels ?? [] where !item.name.isEmpty {
            let label = CommunityLabel(name: item.name, memberIDs: item.memberIDs)
            context.insert(label)
            label.uuid = item.uuid
            label.updatedAt = item.updatedAt
        }
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        return Summary(people: byID.count, records: restoredRecords, ties: restoredTies,
                       cards: byID.values.filter { $0.businessCard != nil }.count,
                       photos: byID.values.filter { $0.photo != nil }.count,
                       recordPhotos: file.records.reduce(0) { $0 + min($1.photos?.count ?? 0, RecordPhotos.limit) })
    }
}

/// 파일 앱에 저장할 때 넘기는 문서 — 내용은 이미 만든 JSON 바이트.
/// vCard 내보내기(빌드 18)도 같은 그릇을 쓴다 — 설정 화면 하나에 파일 내보내기를 둘 걸면 SwiftUI 가 하나만 띄운다.
struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .vCard] }

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// **백업 챙김** (1.1.8 · 이슈 92 · FR-067 · D-78) — 마지막으로 백업 파일을 저장한 때를 이 기기에 기억하고 설정에 한 줄.
/// iCloud 동기화를 끈 채 `days` 일 넘게(또는 한 번도) 저장하지 않았으면 권한다 — 동기화를 켜 두었으면 자료가 iCloud 에도 있다.
enum BackupReminder {
    static let lastSavedKey = "backup.lastSavedAt"
    static let days = 30

    struct Status: Equatable {
        let text: String
        let urges: Bool
    }

    static func status(lastSaved: Double, syncOn: Bool, now: Date = Date(), calendar: Calendar = .current) -> Status {
        guard lastSaved > 0 else {
            return Status(text: syncOn ? "아직 백업 파일을 만든 적이 없습니다"
                                       : "아직 백업 파일을 만든 적이 없습니다 — 동기화가 꺼져 있어 이 기기에만 있습니다",
                          urges: !syncOn)
        }
        let saved = Date(timeIntervalSince1970: lastSaved)
        let elapsed = max(0, (calendar.dateComponents([.day], from: calendar.startOfDay(for: saved),
                                                     to: calendar.startOfDay(for: now)).day ?? 0))
        let when = elapsed == 0 ? "오늘" : "\(elapsed)일 전"
        if !syncOn && elapsed > days {
            return Status(text: "마지막 백업 \(when) — 동기화가 꺼져 있으니 새로 만들어 두세요", urges: true)
        }
        return Status(text: "마지막 백업 \(when)", urges: false)
    }
}
