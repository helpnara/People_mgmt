import Core
import Foundation
import SwiftData

/// 사람 추가 · 수정 화면이 들고 있는 값. 저장할 때 `PersonStore` 가 모델에 옮긴다.
///
/// 화면이 모델을 직접 묶지 않는 이유 — 취소하면 되돌려야 하고(미저장 변경 보호, FR-022),
/// 저장 실패 때 입력 내용을 그대로 쥐고 있어야 한다(FR-023).
struct PersonDraft: Equatable {
    var name = ""
    /// 영문 이름 (14판 · 이슈 167 · D-93).
    var englishName = ""
    var nickname = ""
    var organization = ""
    var role = ""
    var relationshipType: String?
    var metThrough: String?
    var introducedBy: Person?
    var hasFirstMetDate = false
    var firstMetDate = Date()
    /// 처음 만난 날의 정밀도 (FR-033) — 월까지 · 연도만이면 그달 1일 · 그해 1월 1일로 저장한다.
    var firstMetPrecision = DatePrecision.day
    var firstNote = ""
    /// 연락 수단 기타 (FR-032). 네 칸에 들지 않는 번호 · 메일 · 메모.
    var contactNote = ""
    var mobilePhone = ""
    var officePhone = ""
    var faxNumber = ""
    var email = ""
    var tags: [String] = []
    /// 명함 사진 (FR-050). JPEG.
    var businessCard: Data?
    /// 사람 사진 (FR-012 · 7판). 긴 변 1,024px JPEG.
    var photo: Data?
    /// 아는 사이 (D-30) — 기록 없이 서로 아는 사람.
    var acquaintances: [Person] = []
    /// 생일 (5판 · D-40) — 켜면 월 · 일이 저장된다. 연도는 선택.
    var hasBirthday = false
    var birthMonth = 1
    var birthDay = 1
    var birthYear: Int?
    /// 연락 주기(개월) — 고른 사람만 (5판 · D-40).
    var contactCadenceMonths: Int?
    /// 이 사람의 생일 알림 (10판 · D-77) — 기본 켬. 끄면 설정의 생일 당일이 켜져 있어도 이 사람은 알리지 않는다.
    var birthdayReminder = true
    /// 기념일 (10판 · D-77) — 화면에 보이는 차례대로.
    var specialDays: [DraftSpecialDay] = []
    /// 기억할 것 (11판 · FR-062 · D-78) — 만나기 전에 꼭 볼 짧은 글.
    var keyNote = ""

    init() {}

    init(person: Person) {
        name = person.name
        nickname = person.nickname ?? ""
        englishName = person.englishName ?? ""
        organization = person.organization ?? ""
        role = person.role ?? ""
        relationshipType = person.relationshipType
        metThrough = person.metThrough
        introducedBy = person.introducedBy
        hasFirstMetDate = person.firstMetDate != nil
        firstMetDate = person.firstMetDate ?? Date()
        firstMetPrecision = .of(person.firstMetPrecision)
        firstNote = person.firstNote ?? ""
        contactNote = person.contactNote ?? ""
        mobilePhone = person.mobilePhone ?? ""
        officePhone = person.officePhone ?? ""
        faxNumber = person.faxNumber ?? ""
        email = person.email ?? ""
        tags = person.tags
        businessCard = person.businessCard
        photo = person.photo
        acquaintances = person.acquaintances
        if let month = person.birthMonth, let day = person.birthDay {
            hasBirthday = true
            birthMonth = month
            birthDay = day
        }
        birthYear = person.birthYear
        contactCadenceMonths = person.contactCadenceMonths
        birthdayReminder = !person.muteBirthdayReminder
        specialDays = person.sortedSpecialDays.map(DraftSpecialDay.init(special:))
        keyNote = person.keyNote ?? ""
    }

    /// 다섯 칸을 한꺼번에 — 명함 · 연락처에서 가져온 값을 넣을 때. 빈 칸은 덮지 않는다.
    mutating func fill(_ fields: ContactFields) {
        if !fields.mobile.isEmpty { mobilePhone = String(PhoneFormat.normalized(fields.mobile).prefix(Limits.phone)) }
        if !fields.office.isEmpty { officePhone = String(PhoneFormat.normalized(fields.office).prefix(Limits.phone)) }
        if !fields.fax.isEmpty { faxNumber = String(PhoneFormat.normalized(fields.fax).prefix(Limits.phone)) }
        if !fields.email.isEmpty { email = String(fields.email.prefix(Limits.email)) }
        if !fields.other.isEmpty { contactNote = String(fields.other.prefix(Limits.contactNote)) }
    }

    var nameProblem: String? { PersonValidation.nameProblem(name) }
    var canSave: Bool { nameProblem == nil }
}

/// 사람 목록 정렬 (FR-027). 기기 편의라 `UserDefaults` 에 두고 iCloud 로 보내지 않는다.
enum PeopleSortOption: String, CaseIterable, Identifiable {
    case name
    case recent
    /// 최근 등록순 (FR-027 · 전수조사 이슈 23) — 방금 적은 사람부터. 하루 10명 입력 뒤 확인하기 좋게.
    case newest

    var id: String { rawValue }

    var label: String {
        switch self {
        case .name: return "이름순"
        case .recent: return "최근 기록순"
        case .newest: return "최근 등록순"
        }
    }
}

/// 사람을 고치는 **유일한 문** (요구사항 8.1 아키텍처). 화면은 읽기만 `@Query` 로 하고 쓰기는 여기로 온다.
/// 저장은 사용자가 `저장` 을 누른 그 자리에서 디스크에 닿는다 — 지연 저장으로 잃는 일이 없게.
@MainActor
struct PersonStore {
    let context: ModelContext

    // MARK: 읽기

    /// 나를 뺀 사람 전원. 나는 사람 수 · 검색 · 정렬 · 고르기에 들지 않는다 (이슈 12).
    func allPeople() throws -> [Person] {
        try context.fetch(FetchDescriptor<Person>(predicate: #Predicate<Person> { $0.isMe == false }))
    }

    /// 나. 없으면 `nil`.
    func me() throws -> Person? {
        var descriptor = FetchDescriptor<Person>(predicate: #Predicate<Person> { $0.isMe == true })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    /// 이름순 (요구사항 6.7). 정렬 규칙은 `Core.NameSort` 한 곳이다.
    func sortedPeople() throws -> [Person] {
        Self.sorted(try allPeople(), by: .name)
    }

    /// 목록 정렬 (FR-027). 규칙은 Core 의 `NameSort` · `RecencySort` 다 — 화면은 이것만 부른다.
    static func sorted(_ people: [Person], by option: PeopleSortOption) -> [Person] {
        switch option {
        case .name:
            return NameSort.sorted(people, name: \.name, createdAt: \.createdAt)
        case .recent:
            return RecencySort.sorted(people, lastRecordAt: \.lastRecordAt, name: \.name, createdAt: \.createdAt)
        case .newest:
            // 등록 시각이 늦은 사람부터. 같으면 이름순 차례를 그대로 둔다 (먼저 이름순으로 줄 세우고 안정 정렬).
            let byName = NameSort.sorted(people, name: \.name, createdAt: \.createdAt)
            return byName.enumerated()
                .sorted { lhs, rhs in
                    lhs.element.createdAt != rhs.element.createdAt
                        ? lhs.element.createdAt > rhs.element.createdAt
                        : lhs.offset < rhs.offset
                }
                .map(\.element)
        }
    }

    /// 같은 이름을 가르는 열쇠 — **모든 공백을 지우고** 대소문자 · 조합을 무시한다 (FR-021 · 전수조사 이슈 22).
    /// `홍 길동` 과 `홍길동` 은 같은 이름이다. 동명이인 안내는 이 열쇠 하나로만 견준다.
    nonisolated static func sameNameKey(_ name: String) -> String {
        NameSort.key(String(name.filter { !$0.isWhitespace }))
    }

    /// 같은 이름(공백 · 대소문자 무시)인 사람들. 동명이인 안내(FR-021)에 쓴다. 등록을 막지는 않는다.
    func sameName(as name: String, excluding: Person? = nil) -> [Person] {
        Self.sameName(as: name, in: (try? allPeople()) ?? [], excluding: excluding)
    }

    /// 이미 받아 둔 목록에서 같은 이름을 찾는다. **화면 본문에서는 이것을 쓴다** — 본문에서 저장소를 다시 읽지 않는다 (이슈 10).
    static func sameName(as name: String, in people: [Person], excluding: Person? = nil) -> [Person] {
        let key = sameNameKey(name)
        guard !key.isEmpty else { return [] }
        return people.filter { $0 !== excluding && !$0.isGone && sameNameKey($0.name) == key }
    }

    // MARK: 쓰기

    /// 저장하고, 실패하면 **이번에 바꾼 것을 모두 되돌린다** (전수조사 2026-10-18).
    /// 되돌리지 않으면 넣은 사람이 문맥에 남아 `다시 시도` 가 같은 사람을 하나 더 만들고, 수정을 `버리기` 해도
    /// 바뀐 값이 남았다가 다음 저장 때 디스크에 들어간다. 입력은 초안(`PersonDraft`)에 그대로 있어 다시 시도할 수 있다.
    private func commit() throws {
        do {
            try SaveFailure.check()
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// `isMe` 면 **나**로 만든다 (이슈 12). 나는 하나뿐이다 — 이미 있으면 그 사람을 고친다.
    func create(_ draft: PersonDraft, isMe: Bool = false) throws -> Person {
        if isMe, let existing = try me() {
            try apply(draft, to: existing)
            return existing
        }
        let person = Person(name: TextNormalization.normalized(draft.name))
        person.isMe = isMe
        context.insert(person)
        fill(person, from: draft)
        try commit()
        return person
    }

    /// **나가 둘 이상이면 먼저 만든 나만 남긴다** (iCloud 동기화 · D-43) — 두 기기에서 따로 나를 적은 뒤 이어지면 생긴다.
    /// 나중 것은 지우지 않고 보통 사람으로 바꾼다(적은 내용을 잃지 않게). 바꾼 사람들의 이름을 돌려준다 — 화면이 한 번 알린다.
    @discardableResult
    func resolveDuplicateMe() throws -> [String] {
        let mine = try context.fetch(FetchDescriptor<Person>(predicate: #Predicate<Person> { $0.isMe == true }))
            .filter { !$0.isGone }
            .sorted { $0.createdAt != $1.createdAt ? $0.createdAt < $1.createdAt : $0.uuid.uuidString < $1.uuid.uuidString }
        guard mine.count > 1 else { return [] }
        let demoted = Array(mine.dropFirst())
        for person in demoted { person.isMe = false }
        try commit()
        let names = demoted.map(\.name)
        UserDefaults.standard.set(names, forKey: Self.demotedMeKey)
        return names
    }

    /// 나에서 보통 사람으로 바꾼 이름들 — 목록이 한 번 알리고 지운다.
    static let demotedMeKey = "sync.demotedMe"

    /// 여러 사람을 한 번에 저장한다 (vCard 가져오기 · D-41). 하나라도 실패하면 모두 되돌린다(`commit`).
    @discardableResult
    func createMany(_ drafts: [PersonDraft]) throws -> [Person] {
        let people = drafts.map { draft -> Person in
            let person = Person(name: TextNormalization.normalized(draft.name))
            context.insert(person)
            fill(person, from: draft)
            return person
        }
        try commit()
        return people
    }

    /// 실패하면 옛 값을 되돌려 쓴다 — `rollback()` 은 새로 넣은 것은 버리지만 **이미 있던 사람의 바뀐 칸은
    /// 되돌리지 않았다** (빌드 12 CI · `AuditFixTests`). 그대로 두면 `버리기` 를 해도 바뀐 값이 남았다가 자동 저장에 실린다.
    func apply(_ draft: PersonDraft, to person: Person) throws {
        guard !person.isGone else { throw AlreadyGone() }
        let before = PersonDraft(person: person)
        let updatedAt = person.updatedAt
        fill(person, from: draft)
        person.updatedAt = Date()
        do {
            try commit()
        } catch {
            fill(person, from: before)
            person.updatedAt = updatedAt
            throw error
        }
    }

    private func fill(_ person: Person, from draft: PersonDraft) {
        person.name = String(TextNormalization.normalized(draft.name).prefix(Limits.name))
        person.nickname = clipped(draft.nickname, Limits.nickname)
        person.englishName = clipped(draft.englishName, Limits.englishName)
        person.organization = clipped(draft.organization, Limits.organization)
        person.role = clipped(draft.role, Limits.role)
        person.relationshipType = clipped(draft.relationshipType ?? "", Limits.relationshipType)
        person.metThrough = clipped(draft.metThrough ?? "", Limits.metThrough)
        // 소개자는 경로가 "소개" 일 때만 뜻이 있고, 자기 자신일 수 없다.
        if draft.metThrough == RelationshipPresets.introducedLabel,
           let introducer = draft.introducedBy, introducer !== person, !introducer.isGone {
            person.introducedBy = introducer
        } else {
            person.introducedBy = nil
        }
        person.firstMetDate = draft.hasFirstMetDate
            ? ApproximateDate.noon(of: draft.firstMetDate, precision: draft.firstMetPrecision, calendar: .current) : nil
        person.firstMetPrecision = draft.hasFirstMetDate ? draft.firstMetPrecision.rawValue : 0
        person.firstNote = clipped(draft.firstNote, Limits.firstNote)
        person.keyNote = clipped(draft.keyNote, Limits.keyNote)
        person.contactNote = clipped(draft.contactNote, Limits.contactNote)
        // 전화번호는 한 모양으로 저장한다 — `010-5555-0101` · `02-555-0100` (이슈 139). 모르는 꼴은 그대로.
        person.mobilePhone = clipped(PhoneFormat.normalized(draft.mobilePhone), Limits.phone)
        person.officePhone = clipped(PhoneFormat.normalized(draft.officePhone), Limits.phone)
        person.faxNumber = clipped(PhoneFormat.normalized(draft.faxNumber), Limits.phone)
        person.email = clipped(draft.email, Limits.email)
        person.tags = TagNormalizer.normalizeList(draft.tags)
        // 같은 사진이면 다시 쓰지 않는다 — 바깥 파일을 매번 새로 쓰지 않게.
        if person.businessCard != draft.businessCard { person.businessCard = draft.businessCard }
        if person.photo != draft.photo { person.photo = draft.photo }
        // 생일은 맞는 날일 때만 (2월 30일 · 4월 31일은 저장하지 않는다). 끄면 연도까지 비운다.
        if draft.hasBirthday, BirthdayRule.isValid(month: draft.birthMonth, day: draft.birthDay, year: draft.birthYear) {
            person.birthMonth = draft.birthMonth
            person.birthDay = draft.birthDay
            person.birthYear = draft.birthYear
        } else {
            person.birthMonth = nil
            person.birthDay = nil
            person.birthYear = nil
        }
        person.muteBirthdayReminder = person.birthMonth != nil && !draft.birthdayReminder
        syncSpecialDays(of: person, to: draft.specialDays)
        // 연락 주기는 나에게 없다 — 나와의 기록은 따로 없다.
        person.contactCadenceMonths = person.isMe ? nil : draft.contactCadenceMonths.flatMap { $0 > 0 ? $0 : nil }
        // 나는 아는 사이를 두지 않는다 — 나는 모두를 안다.
        if !person.isMe { syncTies(of: person, to: draft.acquaintances) }
    }

    // MARK: 고정 · 다음에 이야기할 것 (11판 · D-78)

    /// 목록 위 고정 칸에 두거나 뺀다 (FR-066). 고친 때(`updatedAt`)는 바꾸지 않는다 — 내용이 바뀐 것이 아니다.
    func setPinned(_ person: Person, _ pinned: Bool) throws {
        guard person.isPinned != pinned else { return }
        person.isPinned = pinned
        do {
            try commit()
        } catch {
            person.isPinned = !pinned
            throw error
        }
    }

    /// 다음에 이야기할 것 한 줄을 더한다 (FR-063). 빈 글은 더하지 않는다. 더한 줄을 돌려준다.
    @discardableResult
    func addTalkItem(_ text: String, to person: Person) throws -> TalkItem? {
        let cleaned = String(TextNormalization.normalized(text).prefix(Limits.talkItem))
        guard !cleaned.isEmpty, !person.isGone else { return nil }
        let item = TalkItem(text: cleaned)
        context.insert(item)   // 넣고 나서 잇는다.
        item.person = person
        try commit()
        return item
    }

    /// 끝냄 · 다시 열기. 실패하면 옛 값으로.
    func setTalkItem(_ item: TalkItem, done: Bool) throws {
        guard item.isDone != done else { return }
        let before = (item.isDone, item.doneAt)
        item.isDone = done
        item.doneAt = done ? Date() : nil
        do {
            try commit()
        } catch {
            item.isDone = before.0
            item.doneAt = before.1
            throw error
        }
    }

    /// 한 줄을 지운다 — 화면이 확인을 받은 뒤 부른다 (모든 삭제에 확인 · CLAUDE.md).
    func removeTalkItem(_ item: TalkItem) throws {
        guard !item.isGone else { return }
        context.delete(item)
        try commit()
    }

    /// 기념일을 고른 대로 맞춘다 (10판 · D-77) — 같은 줄(`id` = 저장된 `uuid`)은 고치고, 빠진 줄은 지우고, 새 줄은 만든다.
    /// 맞지 않는 날(2월 30일 · 평년의 2월 29일)은 저장하지 않는다. 차례는 화면에 보이는 차례.
    private func syncSpecialDays(of person: Person, to wanted: [DraftSpecialDay]) {
        let valid = wanted.filter { BirthdayRule.isValid(month: $0.month, day: $0.day, year: $0.year) }
        var existing: [UUID: SpecialDay] = [:]
        for special in person.specialDays ?? [] where !special.isGone {
            if existing[special.uuid] != nil { context.delete(special) } else { existing[special.uuid] = special }
        }
        let keep = Set(valid.map(\.id))
        for (id, special) in existing where !keep.contains(id) { context.delete(special) }
        for (position, item) in valid.enumerated() {
            let label = String(TextNormalization.normalized(item.label).prefix(Limits.specialDayLabel))
            if let special = existing[item.id] {
                if special.label != label { special.label = label }
                if special.month != item.month { special.month = item.month }
                if special.day != item.day { special.day = item.day }
                if special.year != item.year { special.year = item.year }
                if special.remind != item.remind { special.remind = item.remind }
                if special.position != position { special.position = position }
            } else {
                let special = SpecialDay(label: label, month: item.month, day: item.day, year: item.year,
                                         remind: item.remind, position: position)
                context.insert(special)   // 넣고 나서 잇는다.
                special.uuid = item.id
                special.person = person
            }
        }
    }

    /// 아는 사이를 고른 대로 맞춘다 (D-30) — 빠진 연결은 지우고 새 연결은 만든다. 같은 두 사람은 한 줄.
    private func syncTies(of person: Person, to wanted: [Person]) {
        var wantedByID: [PersistentIdentifier: Person] = [:]
        for other in wanted where other !== person && !other.isGone && !other.isMe {
            wantedByID[other.persistentModelID] = other
        }
        var existing: [PersistentIdentifier: Tie] = [:]
        for tie in person.tiesAsFirst ?? [] {
            guard let other = tie.second else { continue }
            if existing[other.persistentModelID] != nil { context.delete(tie) } else { existing[other.persistentModelID] = tie }
        }
        for tie in person.tiesAsSecond ?? [] {
            guard let other = tie.first else { continue }
            if existing[other.persistentModelID] != nil { context.delete(tie) } else { existing[other.persistentModelID] = tie }
        }
        for (id, tie) in existing where wantedByID[id] == nil {
            context.delete(tie)
        }
        for (id, other) in wantedByID where existing[id] == nil {
            let tie = Tie()
            context.insert(tie)
            tie.first = person
            tie.second = other
        }
    }

    /// 두 사람을 아는 사이로 잇는다 (아는 사이 후보 · 빌드 16). 이미 이어져 있으면 아무것도 하지 않는다.
    /// 나 · 지운 사람 · 자기 자신은 잇지 않는다. 실패하면 넣은 연결을 버린다(`commit`).
    func link(_ a: Person, _ b: Person) throws {
        guard a !== b, !a.isMe, !b.isMe, !a.isGone, !b.isGone else { return }
        let already = (a.tiesAsFirst ?? []).contains { $0.second === b } || (a.tiesAsSecond ?? []).contains { $0.first === b }
        guard !already else { return }
        let tie = Tie()
        context.insert(tie)   // 넣고 나서 잇는다 (스키마 4판의 규칙).
        tie.first = a
        tie.second = b
        try commit()
    }

    /// 여러 쌍을 한 번에 잇는다 (이슈 162 — 기록 저장 뒤 *서로 아는 사이로 넣을까요?*). 이미 이어진 쌍 · 나 · 지운 사람은 건너뛴다.
    /// 하나라도 저장에 실패하면 모두 버린다(`commit`). 이은 쌍의 수를 돌려준다.
    @discardableResult
    func link(pairs: [(Person, Person)]) throws -> Int {
        var made = 0
        var done = Set<String>()
        for (a, b) in pairs {
            guard a !== b, !a.isMe, !b.isMe, !a.isGone, !b.isGone else { continue }
            guard done.insert(AcquaintanceSuggestions.pairKey(a.uuid, b.uuid)).inserted else { continue }
            let already = (a.tiesAsFirst ?? []).contains { $0.second === b } || (a.tiesAsSecond ?? []).contains { $0.first === b }
            guard !already else { continue }
            let tie = Tie()
            context.insert(tie)
            tie.first = a
            tie.second = b
            made += 1
        }
        guard made > 0 else { return 0 }
        try commit()
        return made
    }

    /// 기록의 함께한 사람 가운데 **아직 서로 아는 사이가 아닌 쌍** (이슈 162). `newcomers` 가 있으면 그 사람이 낀 쌍만
    /// (고친 기록에 사람이 더해졌을 때). `skip` 은 다시 묻지 않을 쌍 열쇠(후보 화면의 `아니요`). 이름 순.
    static func unacquaintedPairs(among participants: [Person], newcomers: Set<UUID>? = nil,
                                  skip: Set<String> = []) -> [(Person, Person)] {
        var seen = Set<UUID>()
        let people = NameSort.sorted(participants.filter { !$0.isGone && !$0.isMe && seen.insert($0.uuid).inserted },
                                     name: \.name, createdAt: \.createdAt)
        var pairs: [(Person, Person)] = []
        for i in people.indices {
            let known = Set(people[i].acquaintances.map(\.uuid))
            for j in people.indices where j > i {
                let a = people[i], b = people[j]
                if let newcomers, !newcomers.contains(a.uuid) && !newcomers.contains(b.uuid) { continue }
                guard !known.contains(b.uuid), !skip.contains(AcquaintanceSuggestions.pairKey(a.uuid, b.uuid)) else { continue }
                pairs.append((a, b))
            }
        }
        return pairs
    }

    // MARK: 합치기 (이슈 164 · D-91)

    /// 합치기 확인 창에 보여 줄 것 — 옮겨 갈 기록 · 아는 사이 수와 채워질 칸 · 이어 붙일 칸 이름.
    struct MergeSummary {
        let records: Int
        let ties: Int
        let filled: [String]
        let appended: [String]
    }

    /// `removed` 를 `kept` 에 합치면 무엇이 옮겨 가는가. **남길 사람 값이 먼저, 빈 칸만 채운다** (2026-12-10 사용자).
    func mergeSummary(removing removed: Person, into kept: Person) -> MergeSummary {
        let records = (removed.records ?? []).filter { record in
            !record.isGone && !(record.participants ?? []).contains { $0 === kept }
        }.count
        let keptKnown = Set(kept.acquaintances.map(\.uuid))
        let ties = removed.acquaintances.filter { $0 !== kept && !$0.isMe && !keptKnown.contains($0.uuid) }.count
        func empty(_ value: String?) -> Bool { (value ?? "").isEmpty }
        var filled: [String] = []
        let checks: [(String, Bool)] = [
            ("영문 이름", empty(kept.englishName) && !empty(removed.englishName)),
            ("별명", empty(kept.nickname) && !empty(removed.nickname)),
            ("소속", empty(kept.organization) && !empty(removed.organization)),
            ("직무", empty(kept.role) && !empty(removed.role)),
            ("관계 유형", empty(kept.relationshipType) && !empty(removed.relationshipType)),
            ("알게 된 경로", empty(kept.metThrough) && !empty(removed.metThrough)),
            ("처음 만난 날", kept.firstMetDate == nil && removed.firstMetDate != nil),
            ("생일", kept.birthMonth == nil && removed.birthMonth != nil),
            ("휴대전화", empty(kept.mobilePhone) && !empty(removed.mobilePhone)),
            ("사무실 전화", empty(kept.officePhone) && !empty(removed.officePhone)),
            ("팩스", empty(kept.faxNumber) && !empty(removed.faxNumber)),
            ("메일", empty(kept.email) && !empty(removed.email)),
            ("사진", kept.photo == nil && removed.photo != nil),
            ("명함", kept.businessCard == nil && removed.businessCard != nil),
        ]
        for (label, yes) in checks where yes { filled.append(label) }
        var appended: [String] = []
        if Self.joinedNote(kept.keyNote, removed.keyNote) != kept.keyNote && !empty(kept.keyNote) { appended.append("기억할 것") }
        if Self.joinedNote(kept.firstNote, removed.firstNote) != kept.firstNote && !empty(kept.firstNote) { appended.append("첫 인연 메모") }
        if !Self.extraContacts(kept: kept, removed: removed).isEmpty || (!empty(kept.contactNote) && !empty(removed.contactNote)
            && kept.contactNote != removed.contactNote) {
            appended.append("기타 연락")
        }
        return MergeSummary(records: records, ties: ties, filled: filled, appended: appended)
    }

    /// 두 글을 잇는다 — 하나가 비었거나 같으면 그대로, 다르면 줄을 바꿔 붙인다.
    static func joinedNote(_ mine: String?, _ theirs: String?) -> String? {
        let a = TextNormalization.nilIfEmpty(mine ?? ""), b = TextNormalization.nilIfEmpty(theirs ?? "")
        guard let b else { return a }
        guard let a else { return b }
        if a == b || a.contains(b) { return a }
        return a + "\n" + b
    }

    /// 남길 사람에게 이미 다른 값이 있는 번호 · 메일 — `기타 연락` 에 한 줄씩 붙인다(잃지 않게).
    static func extraContacts(kept: Person, removed: Person) -> [String] {
        func digits(_ value: String?) -> String { (value ?? "").filter(\.isNumber) }
        var lines: [String] = []
        let phones: [(String, String?, String?)] = [
            ("휴대전화", kept.mobilePhone, removed.mobilePhone),
            ("사무실", kept.officePhone, removed.officePhone),
            ("팩스", kept.faxNumber, removed.faxNumber),
        ]
        for (label, mine, theirs) in phones {
            guard let theirs, !theirs.isEmpty, !(mine ?? "").isEmpty, digits(mine) != digits(theirs) else { continue }
            lines.append("\(label) \(theirs)")
        }
        if let theirs = removed.email, !theirs.isEmpty, let mine = kept.email, !mine.isEmpty,
           mine.lowercased() != theirs.lowercased() {
            lines.append("메일 \(theirs)")
        }
        return lines
    }

    /// `removed` 를 `kept` 에 합치고 `removed` 를 지운다 (이슈 164 · D-91). **되돌릴 수 없다** — 화면이 확인을 받은 뒤 부른다.
    ///
    /// 기록 참여 · 아는 사이 · 소개 관계 · 기념일 · 다음에 이야기할 것은 옮긴다. 칸은 남길 사람 값이 먼저이고 빈 칸만 채운다.
    /// 기억할 것 · 첫 인연 메모 · 기타 연락은 이어 붙이고, 이미 다른 번호 · 메일은 기타 연락에 한 줄로 남긴다. 태그는 합친다.
    /// 틀(`RecordTemplate`)의 함께한 사람 · 고쳐 둔 모임 이름의 사람 열쇠도 바꾼다. 나는 합치지 않는다.
    func merge(_ removed: Person, into kept: Person) throws {
        try merge([removed], into: kept)
    }

    /// 여러 사람을 한 사람에게 — **한 번에 저장한다**(이슈 169). 실패하면 바꾼 것을 모두 되돌리고 던진다.
    /// `rollback()` 은 지운 것 · 넣은 것만 되돌리고 이미 있던 객체의 바뀐 칸 · 관계는 그대로 둔다(빌드 12 교훈) —
    /// 그래서 바꾸기 **전 값**을 하나하나 `undo` 에 적어 두고, 실패하면 거꾸로 되돌린다. `fill` 은 부르지 않는다 —
    /// 부르면 `syncTies` · `syncSpecialDays` 가 옮겨 온 아는 사이 · 기념일을 지운다(1.1.20 까지의 결함).
    func merge(_ others: [Person], into kept: Person) throws {
        guard !kept.isMe, !kept.isGone else { return }
        let removing = others.filter { $0 !== kept && !$0.isMe && !$0.isGone }
        guard !removing.isEmpty else { return }
        var undo: [() -> Void] = []
        for removed in removing { stageMerge(removed, into: kept, undo: &undo) }
        do {
            try commit()
        } catch {
            for step in undo.reversed() { step() }
            throw error
        }
        for removed in removing { PairMemory.replace(removed.uuid, with: kept.uuid) }
    }

    /// 합치기 한 사람 몫 — 저장하지 않는다. 바꾸는 값마다 되돌릴 일을 `undo` 에 적는다.
    private func stageMerge(_ removed: Person, into kept: Person, undo: inout [() -> Void]) {
        let snapshot = KeptSnapshot(kept)
        undo.append { snapshot.restore(kept) }
        let movedRecords = (removed.records ?? []).filter { !$0.isGone }
        for record in movedRecords {
            let participants = record.participants ?? []
            undo.append { record.participants = participants }
        }

        // 기록 — 지울 사람을 빼고 남길 사람을 넣는다(이미 있으면 한 번).
        for record in movedRecords {
            var list = (record.participants ?? []).filter { $0 !== removed }
            if !list.contains(where: { $0 === kept }) { list.append(kept) }
            record.participants = list
        }

        // 아는 사이 — 겹치거나 서로 잇던 줄은 지우고, 나머지는 남길 사람으로 옮긴다.
        var known = Set(kept.acquaintances.map(\.uuid))
        for tie in (removed.tiesAsFirst ?? []) + (removed.tiesAsSecond ?? []) where !tie.isGone {
            let other = tie.first === removed ? tie.second : tie.first
            guard let other, !other.isGone, other !== kept, !other.isMe, known.insert(other.uuid).inserted else {
                context.delete(tie)
                continue
            }
            let first = tie.first, second = tie.second
            undo.append { tie.first = first; tie.second = second }
            if tie.first === removed { tie.first = kept } else { tie.second = kept }
        }

        // 소개 — 지울 사람이 소개한 사람은 남길 사람이 소개한 것으로. 남길 사람의 소개자가 비면 지울 사람의 것을.
        for child in removed.introduced ?? [] where !child.isGone {
            let previous = child.introducedBy
            undo.append { child.introducedBy = previous }
            child.introducedBy = child === kept ? nil : kept
        }
        if kept.introducedBy == nil, let theirs = removed.introducedBy, theirs !== kept, !theirs.isGone {
            kept.introducedBy = theirs
        }

        // 칸 — 남길 사람 값이 먼저, 빈 칸만 채운다.
        func fillEmpty(_ mine: inout String?, _ theirs: String?) {
            if (mine ?? "").isEmpty, let theirs, !theirs.isEmpty { mine = theirs }
        }
        let extras = Self.extraContacts(kept: kept, removed: removed)
        fillEmpty(&kept.englishName, removed.englishName)
        fillEmpty(&kept.nickname, removed.nickname)
        fillEmpty(&kept.organization, removed.organization)
        fillEmpty(&kept.role, removed.role)
        fillEmpty(&kept.relationshipType, removed.relationshipType)
        fillEmpty(&kept.metThrough, removed.metThrough)
        fillEmpty(&kept.mobilePhone, removed.mobilePhone)
        fillEmpty(&kept.officePhone, removed.officePhone)
        fillEmpty(&kept.faxNumber, removed.faxNumber)
        fillEmpty(&kept.email, removed.email)
        if kept.firstMetDate == nil, let date = removed.firstMetDate {
            kept.firstMetDate = date
            kept.firstMetPrecision = removed.firstMetPrecision
        }
        if kept.birthMonth == nil, let month = removed.birthMonth, let day = removed.birthDay {
            kept.birthMonth = month
            kept.birthDay = day
            kept.birthYear = removed.birthYear
            kept.muteBirthdayReminder = removed.muteBirthdayReminder
        }
        if kept.photo == nil, let photo = removed.photo { kept.photo = photo }
        if kept.businessCard == nil, let card = removed.businessCard { kept.businessCard = card }
        if kept.contactCadenceMonths == nil { kept.contactCadenceMonths = removed.contactCadenceMonths }
        kept.isPinned = kept.isPinned || removed.isPinned
        kept.keyNote = Self.joinedNote(kept.keyNote, removed.keyNote).map { String($0.prefix(Limits.keyNote)) }
        kept.firstNote = Self.joinedNote(kept.firstNote, removed.firstNote).map { String($0.prefix(Limits.firstNote)) }
        var note = Self.joinedNote(kept.contactNote, removed.contactNote)
        for line in extras { note = Self.joinedNote(note, line) }
        kept.contactNote = note.map { String($0.prefix(Limits.contactNote)) }
        kept.tags = TagNormalizer.normalizeList(kept.tags + removed.tags)
        kept.createdAt = min(kept.createdAt, removed.createdAt)

        // 기념일 · 다음에 이야기할 것 — 옮긴다. 같은 이름 · 같은 날의 기념일은 하나만.
        var position = kept.sortedSpecialDays.count
        let keptDays = Set(kept.sortedSpecialDays.map { "\($0.label)|\($0.month)|\($0.day)" })
        for special in removed.sortedSpecialDays {
            if keptDays.contains("\(special.label)|\(special.month)|\(special.day)") {
                context.delete(special)
            } else {
                let owner = special.person, oldPosition = special.position
                undo.append { special.person = owner; special.position = oldPosition }
                special.person = kept
                special.position = position
                position += 1
            }
        }
        for item in removed.talkItems ?? [] where !item.isGone {
            let owner = item.person
            undo.append { item.person = owner }
            item.person = kept
        }
        // 소속 이력 (15판) — 옮긴다.
        for career in removed.careerEntries ?? [] where !career.isGone {
            let owner = career.person
            undo.append { career.person = owner }
            career.person = kept
        }

        // 사람 열쇠를 들고 있는 것 — 틀의 함께한 사람 · 고쳐 둔 모임 이름.
        let oldKey = removed.uuid.uuidString, newKey = kept.uuid.uuidString
        for template in (try? context.fetch(FetchDescriptor<RecordTemplate>())) ?? [] where template.participantIDs.contains(oldKey) {
            var ids: [String] = []
            for id in template.participantIDs.map({ $0 == oldKey ? newKey : $0 }) where !ids.contains(id) { ids.append(id) }
            let previous = template.participantIDs
            undo.append { template.participantIDs = previous }
            template.participantIDs = ids
        }
        for label in (try? context.fetch(FetchDescriptor<CommunityLabel>())) ?? [] where label.memberIDs.contains(oldKey) {
            var ids: [String] = []
            for id in label.memberIDs.map({ $0 == oldKey ? newKey : $0 }) where !ids.contains(id) { ids.append(id) }
            let previous = label.memberIDs
            undo.append { label.memberIDs = previous }
            label.memberIDs = ids
        }

        kept.updatedAt = Date()
        context.delete(removed)
    }

    /// 합치기에서 남길 사람의 칸 — 실패하면 이 값으로 그대로 되돌린다(이슈 169).
    private struct KeptSnapshot {
        let englishName, nickname, organization, role, relationshipType, metThrough: String?
        let mobilePhone, officePhone, faxNumber, email, keyNote, firstNote, contactNote: String?
        let firstMetDate: Date?
        let firstMetPrecision: Int
        let birthMonth, birthDay, birthYear, cadence: Int?
        let muteBirthday: Bool
        let photo, businessCard: Data?
        let pinned: Bool
        let tags: [String]
        let createdAt, updatedAt: Date
        let introducedBy: Person?

        init(_ p: Person) {
            englishName = p.englishName; nickname = p.nickname; organization = p.organization; role = p.role
            relationshipType = p.relationshipType; metThrough = p.metThrough
            mobilePhone = p.mobilePhone; officePhone = p.officePhone; faxNumber = p.faxNumber; email = p.email
            keyNote = p.keyNote; firstNote = p.firstNote; contactNote = p.contactNote
            firstMetDate = p.firstMetDate; firstMetPrecision = p.firstMetPrecision
            birthMonth = p.birthMonth; birthDay = p.birthDay; birthYear = p.birthYear; cadence = p.contactCadenceMonths
            muteBirthday = p.muteBirthdayReminder
            photo = p.photo; businessCard = p.businessCard
            pinned = p.isPinned; tags = p.tags; createdAt = p.createdAt; updatedAt = p.updatedAt
            introducedBy = p.introducedBy
        }

        func restore(_ p: Person) {
            p.englishName = englishName; p.nickname = nickname; p.organization = organization; p.role = role
            p.relationshipType = relationshipType; p.metThrough = metThrough
            p.mobilePhone = mobilePhone; p.officePhone = officePhone; p.faxNumber = faxNumber; p.email = email
            p.keyNote = keyNote; p.firstNote = firstNote; p.contactNote = contactNote
            p.firstMetDate = firstMetDate; p.firstMetPrecision = firstMetPrecision
            p.birthMonth = birthMonth; p.birthDay = birthDay; p.birthYear = birthYear; p.contactCadenceMonths = cadence
            p.muteBirthdayReminder = muteBirthday
            if p.photo != photo { p.photo = photo }
            if p.businessCard != businessCard { p.businessCard = businessCard }
            p.isPinned = pinned; p.tags = tags; p.createdAt = createdAt; p.updatedAt = updatedAt
            p.introducedBy = introducedBy
        }
    }

    private func clipped(_ text: String, _ limit: Int) -> String? {
        guard let cleaned = TextNormalization.nilIfEmpty(text) else { return nil }
        return String(cleaned.prefix(limit))
    }

    // MARK: 삭제 (요구사항 6.5 · 7.6)

    struct DeletionSummary {
        /// 이 사람만 참여한 기록 — 함께 지워진다.
        let sole: Int
        /// 다른 사람도 참여한 기록 — 이 사람만 빠진다.
        let shared: Int
    }

    func deletionSummary(for person: Person) -> DeletionSummary {
        var sole = 0
        var shared = 0
        for record in person.records ?? [] {
            if (record.participants ?? []).count <= 1 { sole += 1 } else { shared += 1 }
        }
        return DeletionSummary(sole: sole, shared: shared)
    }

    /// 확인 창에 보여 줄 문장. 삭제 범위를 숫자로 말한다 (7.6).
    func deletionMessage(for person: Person) -> String {
        let summary = deletionSummary(for: person)
        let name = person.name
        if summary.sole == 0 && summary.shared == 0 {
            return "'\(name)'\(Josa.eulReul(name)) 삭제하시겠습니까? 지운 뒤 5초 안에는 되돌릴 수 있습니다."
        }
        if summary.shared == 0 {
            return "'\(name)'\(Josa.gwaWa(name)) 기록 \(summary.sole)건을 모두 삭제하시겠습니까? 지운 뒤 5초 안에는 되돌릴 수 있습니다."
        }
        if summary.sole == 0 {
            // 혼자 참여한 기록이 없으면 `기록 0건이 삭제되고` 를 말하지 않는다 (전수조사 이슈 19).
            return "'\(name)'\(Josa.eulReul(name)) 삭제하시겠습니까? 다른 사람과 함께한 기록 \(summary.shared)건에서 이 사람만 빠지고, 기록은 남습니다. 지운 뒤 5초 안에는 되돌릴 수 있습니다."
        }
        return "'\(name)'\(Josa.eulReul(name)) 삭제하시겠습니까? 기록 \(summary.sole)건이 삭제되고, 다른 사람과 함께한 기록 \(summary.shared)건에서는 이 사람만 빠집니다. 지운 뒤 5초 안에는 되돌릴 수 있습니다."
    }

    /// 사람을 지운다. 혼자 참여한 기록은 함께, 공동 기록에서는 빠지기만, 소개자 칸은 비워진다(nullify).
    func delete(_ person: Person) throws {
        for record in person.records ?? [] where (record.participants ?? []).count <= 1 {
            context.delete(record)
        }
        context.delete(person)
        try commit()
    }
}

// MARK: - 검색이 보는 값 (Core 는 SwiftData 를 모른다)

extension SearchablePerson {
    /// 주 스레드에 묶지 않는다 — 검색 색인은 따로 연 문맥에서 만든다 (이슈 8 · `SearchIndexBuilder`).
    init(person: Person) {
        self.init(
            id: person.uuid,
            name: person.name,
            nickname: person.nickname,
            organization: person.organization,
            role: person.role,
            relationshipType: person.relationshipType,
            metThrough: person.metThrough,
            firstNote: person.firstNote,
            keyNote: person.keyNote,
            tags: person.tags,
            records: (person.records ?? [])
                .sorted { $0.occurredAt > $1.occurredAt }
                .map { record in
                    SearchableRecord(
                        id: record.uuid,
                        displayTitle: DisplayTitle.make(title: record.title, note: record.note),
                        title: record.title,
                        note: record.note,
                        location: record.location,
                        tags: record.tags)
                },
            englishName: person.englishName,
            pastOrganizations: person.pastOrganizationsText)
    }
}

/// 사람 편집 화면이 들고 있는 기념일 한 줄 (10판 · D-77). `id` 는 저장된 기념일의 `uuid`(새 줄은 새 값).
struct DraftSpecialDay: Identifiable, Equatable {
    var id = UUID()
    var label: String
    var month: Int
    var day: Int
    var year: Int?
    var remind = true

    init(label: String, month: Int, day: Int, year: Int? = nil, remind: Bool = true) {
        self.label = label
        self.month = month
        self.day = day
        self.year = year
        self.remind = remind
    }

    init(special: SpecialDay) {
        id = special.uuid
        label = special.label
        month = special.month
        day = special.day
        year = special.year
        remind = special.remind
    }

    /// 화면 이름 — 비면 `기념일`.
    var shownLabel: String { label.isEmpty ? "기념일" : label }
}
