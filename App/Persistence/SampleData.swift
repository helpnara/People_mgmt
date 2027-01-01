import Core
import Foundation
import SwiftData
import UIKit

/// CI 스크린샷용 **견본 자료**. 전부 지어낸 사람 · 회사 · 메모다.
///
/// 이 저장소는 public 이다. **실제 사람의 이름 · 소속 · 메모를 여기 적지 않는다** (CLAUDE.md).
/// 실행 인자 `-seedSampleData` 일 때와 견본 둘러보기(`DemoMode` · D-55) 때 인메모리 저장소에만 채운다 — 진짜 저장소에는 절대 넣지 않는다.
enum SampleData {

    /// `communities` — 모임 견본(15명 · 세 모임)도 채운다. 견본 둘러보기(D-55)는 늘 채운다.
    @MainActor
    static func seed(into context: ModelContext, communities: Bool = LaunchArguments.current.communitySample,
                     planned: Bool = LaunchArguments.current.plannedSample) {
        let calendar = Calendar.current
        func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
            let components = DateComponents(year: year, month: month, day: day)
            return DayNormalizer.noon(of: calendar.date(from: components) ?? Date(), calendar: calendar)
        }

        // 나 (이슈 12) — 지어낸 사람이다. 목록 맨 위에 선다.
        let me = Person(name: "윤다온")
        me.isMe = true
        // 나의 사진 (빌드 29) — 목록 맨 위 나 줄이 사진을 보이는지 스크린샷으로 본다.
        me.photo = renderPortrait(background: 0xEDF1F3, figure: 0x4E5E6B)
        me.organization = "청림소프트"
        me.role = "서비스 기획"
        me.mobilePhone = "010-5555-0000"
        me.email = "daon@example.com"
        context.insert(me)

        let haneul = Person(name: "김하늘")
        haneul.englishName = "Haneul Kim"
        haneul.organization = "청림소프트"
        haneul.role = "팀장"
        haneul.relationshipType = "동료"
        haneul.metThrough = "직장"
        haneul.firstMetDate = day(2019, 3, 4)
        haneul.firstNote = "입사 첫날 옆자리에 앉았다. 점심을 같이 먹으며 팀 분위기를 알려 주었다."
        haneul.tags = ["멘토", "독서모임"]
        haneul.mobilePhone = "010-1234-5678"
        haneul.birthMonth = 5   // 생일 · 연락 주기 (5판) — 지어낸 견본
        haneul.birthDay = 21
        haneul.contactCadenceMonths = 3
        haneul.officePhone = "02-555-0101"
        haneul.email = "haneul@example.com"
        haneul.businessCard = renderCard(organization: "청림소프트 주식회사", name: "김하늘", role: "개발팀 팀장",
                                         phone: "010-1234-5678", email: "haneul@example.com")
        // 사진 (FR-012) — 사람이 아닌 무늬 그림. 목록 썸네일 · 상세 사진을 스크린샷으로 본다.
        haneul.photo = renderPortrait(background: 0xE4F0EC, figure: 0x2F6B5E)

        let doyun = Person(name: "이도윤")
        doyun.nickname = "도윤 형"
        doyun.organization = "한빛대학교"
        doyun.role = "연구원"
        doyun.relationshipType = "친구"
        doyun.metThrough = "학교"
        doyun.firstMetDate = day(2011, 9, 1)
        doyun.firstNote = "대학 동아리 신입 환영회. 등산을 같이 다니기 시작했다."
        doyun.tags = ["대학", "등산"]

        let seoyeon = Person(name: "박서연")
        seoyeon.organization = "마루디자인"
        seoyeon.role = "대표"
        seoyeon.relationshipType = "협력사"
        seoyeon.metThrough = "소개"
        // 대략 날짜 (FR-033) — 언제였는지 달까지만 기억한다. 저장 규칙대로 그달 1일.
        seoyeon.firstMetDate = day(2023, 5, 1)
        seoyeon.firstMetPrecision = DatePrecision.month.rawValue
        seoyeon.firstNote = "브랜드 리뉴얼 때 김하늘 팀장이 소개해 주었다."
        seoyeon.tags = ["디자인"]

        let minjun = Person(name: "최민준")
        minjun.relationshipType = "지인"
        minjun.metThrough = "행사·교육"
        minjun.firstNote = "데이터 시각화 세미나 뒤풀이에서 옆자리. 날짜는 기억나지 않는다."

        let yujin = Person(name: "정유진")
        yujin.organization = "청림소프트"
        yujin.role = "주니어 개발자"
        yujin.relationshipType = "후배"
        yujin.metThrough = "직장"
        yujin.firstMetDate = day(2024, 1, 8)
        yujin.firstNote = "온보딩 멘토로 배정되었다."
        yujin.tags = ["멘티"]

        let jiwoo = Person(name: "한지우")
        jiwoo.organization = "나비랩스"
        jiwoo.role = "PM"
        jiwoo.relationshipType = "고객"
        jiwoo.metThrough = "프로젝트"
        jiwoo.firstMetDate = day(2022, 11, 2)
        jiwoo.tags = ["프로젝트A"]

        let alice = Person(name: "Alice Park")
        alice.organization = "Nabi Labs"
        alice.role = "Engineer"
        alice.relationshipType = "고객"
        alice.metThrough = "온라인"
        alice.tags = ["Mentor"]

        let seoa = Person(name: "윤서아")
        seoa.relationshipType = "가족"
        seoa.metThrough = "가족·친척"
        seoa.firstNote = "사촌 동생. 명절마다 본다."

        let people = [haneul, doyun, seoyeon, minjun, yujin, jiwoo, alice, seoa]
        for person in people { context.insert(person) }
        // 기념일 (10판 · D-77) — 지어낸 견본. 넣은 뒤에 잇는다.
        let wedding = SpecialDay(label: "결혼기념일", month: 10, day: 12, year: 2018, remind: true, position: 0)
        context.insert(wedding)
        wedding.person = haneul
        // 소속 이력 (15판 · 이슈 182) — 지어낸 견본. 지금은 청림소프트 팀장, 전에는 다른 회사 · 같은 회사의 다른 팀.
        for (org, role, years, reason) in [("숲길연구소", "선임", 4, "jobChange"), ("청림소프트", "책임", 2, "promotion")] {
            let at = calendar.date(byAdding: .year, value: -years, to: Date()).map {
                ApproximateDate.noon(of: $0, precision: .month, calendar: calendar)
            }
            let entry = CareerEntry(organization: org, role: role, changedAt: at, changedPrecision: 1, reason: reason, note: nil)
            context.insert(entry)
            entry.person = haneul
        }
        // 기억할 것 · 고정 · 다음에 이야기할 것 (11판 · D-78) — 지어낸 견본.
        haneul.keyNote = "커피는 디카페인. 첫째 하준이는 내년 봄에 초등학교 입학."
        haneul.isPinned = true
        yujin.keyNote = "점심은 매운 음식을 피한다. 주말엔 등산."
        for (index, text) in ["하준이 입학 선물 물어보기", "다음 분기 멘토링 주제 정하기", "빌린 책 돌려주기"].enumerated() {
            let talk = TalkItem(text: text)
            context.insert(talk)
            talk.person = haneul
            talk.createdAt = Date().addingTimeInterval(Double(index - 10) * 3_600)
            if index == 2 {
                talk.isDone = true
                talk.doneAt = Date().addingTimeInterval(-3_600)
            }
        }
        // 다가오는 날 칸이 보이게 — 오늘부터 닷새 뒤의 입사일(해마다 같은 견본이 늘 30일 안에 든다).
        let soon = Calendar.current.dateComponents([.month, .day], from: Date().addingTimeInterval(5 * 86_400))
        let hired = SpecialDay(label: "입사일", month: soon.month ?? 1, day: soon.day ?? 1, year: 2021, remind: true, position: 0)
        context.insert(hired)
        hired.person = seoyeon
        let yujinTalk = TalkItem(text: "온보딩 문서 피드백 전하기")
        context.insert(yujinTalk)
        yujinTalk.person = yujin
        seoyeon.introducedBy = haneul
        yujin.introducedBy = haneul

        func record(_ type: String, _ date: Date, title: String?, note: String?, location: String? = nil,
                    tags: [String] = [], photos: [Data?] = [], with participants: [Person]) {
            let item = Record(recordType: type, occurredAt: date, title: title, note: note)
            item.location = location
            item.tags = tags
            context.insert(item)
            item.participants = participants
            // 기록 사진 (9판 · FR-058) — 기록을 넣은 뒤에 잇는다.
            for (index, data) in photos.compactMap({ $0 }).enumerated() {
                let photo = RecordPhoto(data: data, position: index)
                context.insert(photo)
                photo.record = item
            }
        }

        record("meeting", day(2026, 9, 29), title: "분기 회의", note: "로드맵 우선순위 논의. 예산은 보류.",
               location: "본사 3층", tags: ["업무"],
               photos: [renderScene(sky: 0xDDE7F0, hill: 0x47607A, sun: 0xF0D9A8)], with: [haneul, yujin])
        record("meal", day(2026, 8, 14), title: "점심", note: "이직 고민을 들었다. 당분간은 지켜보기로.",
               location: "국숫집", photos: [renderScene(sky: 0xF3E3C3, hill: 0xC9895B, sun: 0xE8A33D)], with: [haneul])
        record("collaboration", day(2023, 6, 1), title: "킥오프", note: "브랜드 리뉴얼 범위 합의.",
               tags: ["프로젝트"],
               photos: [renderScene(sky: 0xF6E7DA, hill: 0x8C5E6B, sun: 0xF2B36B),
                        renderScene(sky: 0xD9EDE6, hill: 0x2F6B5E, sun: 0xF4F1E8)],
               with: [seoyeon, haneul])
        record("trip", day(2025, 4, 10), title: nil, note: "봄 산행. 지리산 둘레길 2코스.\n다음엔 가족과 함께 가기로.",
               tags: ["등산"],
               photos: [renderScene(sky: 0xCFE3F1, hill: 0x5E8C61, sun: 0xF2C14E),
                        renderScene(sky: 0xE5D9F2, hill: 0x3F6E8C, sun: 0xF4F1E8)],
               with: [doyun])
        record("event", day(2024, 10, 18), title: nil, note: "세미나 뒤풀이\n데이터 시각화 이야기를 길게 했다.",
               location: "강남", with: [minjun])
        record("help", day(2026, 2, 3), title: "이력서 봐 주기", note: "포트폴리오 구성 조언.", with: [yujin])
        record("contact", day(2026, 10, 1), title: "안부 전화", note: nil, with: [jiwoo])

        // 아는 사이 (D-30) — 기록 없이 서로 아는 두 쌍.
        for (a, b) in [(doyun, minjun), (jiwoo, alice)] {
            let tie = Tie()
            context.insert(tie)
            tie.first = a
            tie.second = b
        }

        try? context.save()
        if communities { seedCommunities(into: context, doyun: doyun, jiwoo: jiwoo, alice: alice) }
        if planned { seedPlanned(into: context, haneul: haneul, yujin: yujin) }
        if LaunchArguments.current.largeSample { seedLarge(into: context) }
    }

    /// **예정된 만남 견본** (빌드 38 · D-62) — 다가오는 만남 넷(3일 뒤 오전 10시 · 오후 12:30, 5일 뒤 저녁 7시 매주 반복, 12일 뒤)과 결과를 적을 만남 하나(어제 · 엿새 전에 적어 둠).
    /// 날은 오늘에서 센다. 미리 적어 둔 예정이라 만든 때 · 고친 때를 그날보다 앞으로 둔다.
    @MainActor
    static func seedPlanned(into context: ModelContext, haneul: Person, yujin: Person) {
        let calendar = Calendar.current
        func make(_ type: String, in days: Int, at minute: Int? = nil, title: String, note: String?, location: String?,
                  with people: [Person], writtenDaysAgo: Int) {
            let occurred = calendar.date(byAdding: .day, value: days, to: Date()) ?? Date()
            let item = Record(recordType: type, occurredAt: DayNormalizer.noon(of: occurred, calendar: calendar),
                              title: title, note: note)
            item.location = location
            item.occurredMinute = minute
            let written = calendar.date(byAdding: .day, value: -writtenDaysAgo, to: Date()) ?? Date()
            item.createdAt = written
            item.updatedAt = written
            context.insert(item)
            item.participants = people
        }
        // 같은 날 약속 둘 — 시각 순으로 선다 (8판 · D-63).
        make("meal", in: 3, at: 12 * 60 + 30, title: "점심 약속", note: "새 프로젝트 이야기를 나누기로.", location: "국숫집",
             with: [haneul], writtenDaysAgo: 0)
        make("conversation", in: 3, at: 10 * 60, title: "커피 약속", note: nil, location: nil, with: [yujin], writtenDaysAgo: 0)
        make("social", in: 12, title: "독서모임 송년회", note: nil, location: nil, with: [haneul, yujin], writtenDaysAgo: 0)
        make("meeting", in: -1, title: "프로젝트 시작 회의", note: "일정과 역할을 정하기로.", location: "본사 3층",
             with: [yujin], writtenDaysAgo: 6)
        // 반복 약속 (12판 · FR-069) — 5일 뒤 저녁 7시, 매주. 상세에 반복 줄이 보이는지 찍는다.
        make("social", in: 5, at: 19 * 60, title: "저녁 산책", note: nil, location: "호숫가 공원", with: [haneul], writtenDaysAgo: 0)
        if let walk = ((try? context.fetch(FetchDescriptor<Record>())) ?? []).first(where: { $0.title == "저녁 산책" }) {
            walk.repeatRule = RepeatRule.weekly.rawValue
            walk.repeatSeriesID = UUID()
        }
        // 안 만난 약속 (13판 · 이슈 117) — 열흘 전 북카페 약속을 못 만나 남겨 두었다. 타임라인에 흐리게 서고 셈에서는 빠진다.
        make("meal", in: -10, at: 15 * 60, title: "북카페 약속", note: "새로 연 북카페에 가 보기로.", location: "북카페 소요",
             with: [haneul], writtenDaysAgo: 16)
        if let missed = ((try? context.fetch(FetchDescriptor<Record>())) ?? []).first(where: { $0.title == "북카페 약속" }) {
            missed.didNotMeet = true
        }
        // 기록 틀 (12판 · FR-070) — 기록 추가 맨 위 틀 칩에 보인다.
        let lunch = RecordTemplate(name: "점심 약속")
        context.insert(lunch)
        lunch.recordType = "meal"
        lunch.title = "점심 약속"
        lunch.location = "국숫집"
        lunch.participantIDs = [haneul.uuid.uuidString]
        try? context.save()
    }

    /// **모임 견본** (D-30) — 지어낸 15명을 다섯씩 세 모임으로, 모임 안은 아는 사이로 촘촘히, 모임 사이는 한 줄씩.
    /// 진한 선 20개 · 이어진 사람 10명을 넘겨 관계도에 모임 테두리가 그려지는지 찍는다.
    @MainActor
    static func seedCommunities(into context: ModelContext, doyun: Person, jiwoo: Person, alice: Person) {
        func make(_ names: [String], configure: (Person) -> Void) -> [Person] {
            names.map { name in
                let person = Person(name: name)
                configure(person)
                context.insert(person)
                return person
            }
        }
        let reading = make(["서지호", "문채원", "오하린", "신태오", "장윤슬"]) {
            $0.relationshipType = "지인"
            $0.metThrough = "동호회·모임"
            $0.tags = ["독서모임"]
        }
        let hiking = make(["배준서", "노은채", "류시온", "임도하", "홍지안"]) {
            $0.relationshipType = "친구"
            $0.metThrough = "동호회·모임"
            $0.tags = ["등산"]
        }
        let project = make(["송예준", "권나윤", "황서진", "안지후", "조이안"]) {
            $0.relationshipType = "고객"
            $0.metThrough = "프로젝트"
            $0.organization = "나비랩스"
        }
        // 다섯 명마다 고리 + 대각선 둘 = 7줄. 모임 사이는 한 줄씩.
        var pairs: [(Person, Person)] = []
        for group in [reading, hiking, project] {
            for i in 0..<5 { pairs.append((group[i], group[(i + 1) % 5])) }
            pairs.append((group[0], group[2]))
            pairs.append((group[1], group[3]))
        }
        pairs += [(hiking[0], doyun), (project[0], jiwoo), (project[1], alice), (reading[0], hiking[1])]
        for (a, b) in pairs {
            let tie = Tie()
            context.insert(tie)
            tie.first = a
            tie.second = b
        }

        // 지난 시점의 관계도 (D-32) — 모임마다 다른 시기에 만난 기록. 독서 모임은 2025년 1~9월, 등산은 2025년 4월 ~
        // 2026년 3월, 프로젝트는 2026년 1~9월. 시점 막대를 옮기면 모임이 생기고 기록이 끊기는 것이 보인다.
        let calendar = Calendar.current
        func monthly(_ group: [Person], from start: (Int, Int), months: Int, type: String, title: String) {
            for k in 0..<months {
                let month = (start.1 - 1 + k) % 12 + 1
                let year = start.0 + (start.1 - 1 + k) / 12
                guard let date = calendar.date(from: DateComponents(year: year, month: month, day: 12)) else { continue }
                let record = Record(recordType: type, occurredAt: DayNormalizer.noon(of: date, calendar: calendar), title: title)
                context.insert(record)
                record.participants = group
            }
        }
        monthly(reading, from: (2025, 1), months: 9, type: "event", title: "독서 모임")
        monthly(hiking, from: (2025, 4), months: 12, type: "trip", title: "산행")
        monthly(project, from: (2026, 1), months: 9, type: "meeting", title: "프로젝트 회의")
        try? context.save()
    }

    /// **큰 견본** — 사람 5,000명 · 기록 50,000건 (요구사항 8.5 를 하루 10명 입력 기준으로 올린 규모).
    /// 이름은 음절을 조합해 만든다 — 실제 사람이 아니다. 시드를 고정해 매번 같은 자료가 나온다.
    @MainActor
    static func seedLarge(into context: ModelContext) {
        let started = Date()
        var generator = SeededGenerator(seed: 20_261_017)
        let surnames = ["김", "이", "박", "최", "정", "강", "조", "윤", "장", "임", "한", "오", "서", "신", "권"]
        let given = ["하늘", "도윤", "서연", "민준", "유진", "지우", "서아", "예준", "수빈", "지호", "다은", "현우", "시우", "채원", "준서", "하린"]
        let organizations = ["청림소프트", "한빛대학교", "마루디자인", "나비랩스", "푸른물류", "온새미로", "다온전자", "해솔병원", "별무리출판", "들꽃식품"]
        let types = RelationshipPresets.relationshipTypes
        let paths = RelationshipPresets.metThroughOptions
        let tagPool = ["멘토", "독서모임", "등산", "프로젝트A", "대학", "동네", "운동", "스터디"]
        let recordTypes = RecordType.all.map(\.key)
        let calendar = Calendar.current
        let today = DayNormalizer.noon(of: Date(), calendar: calendar)

        var people: [Person] = []
        people.reserveCapacity(5_000)
        for index in 0..<5_000 {
            let person = Person(name: surnames[Int(generator.next() % 15)] + given[Int(generator.next() % 16)] + (index < 100 ? "" : String(index)))
            person.organization = organizations[Int(generator.next() % 10)]
            person.relationshipType = types[Int(generator.next() % UInt64(types.count))]
            person.metThrough = paths[Int(generator.next() % UInt64(paths.count))]
            if generator.next() % 3 == 0 { person.tags = [tagPool[Int(generator.next() % 8)]] }
            if generator.next() % 2 == 0 {
                person.firstMetDate = calendar.date(byAdding: .day, value: -Int(generator.next() % 3_000), to: today)
                person.firstNote = "견본 첫 인연 메모 \(index)"
            }
            context.insert(person)
            people.append(person)
        }
        // 기록 500건인 사람 하나 — 상세 시간을 재려고(요구사항 8.5 · `-openPerson 견본상세`). 첫 기록 500건을 이 사람에게 몰아도
        // 생성기 차례는 그대로라 나머지 자료는 전과 같다.
        people[0].name = "견본상세"
        for index in 0..<50_000 {
            let drawn = people[Int(generator.next() % 5_000)]
            let anchor = index < 500 ? people[0] : drawn
            let record = Record(recordType: recordTypes[Int(generator.next() % UInt64(recordTypes.count))],
                                occurredAt: calendar.date(byAdding: .day, value: -Int(generator.next() % 1_500), to: today) ?? today,
                                title: index % 4 == 0 ? nil : "견본 기록 \(index)",
                                note: "견본 메모 \(index). 성능 측정용 자료다.")
            context.insert(record)
            if generator.next() % 5 == 0 {
                record.participants = [anchor, people[Int(generator.next() % 5_000)]]
            } else {
                record.participants = [anchor]
            }
        }
        try? context.save()
        let elapsed = Int(Date().timeIntervalSince(started) * 1000)
        print("⏱ 큰 견본 채우기 \(elapsed)ms (사람 5,000 · 기록 50,000)")
    }

    /// 견본 사진 — 사람 얼굴이 아니라 둥근 무늬(머리 · 어깨 실루엣)다. 실제 인물 사진을 넣지 않는다 (CLAUDE.md §2).
    static func renderPortrait(background: UInt32, figure: UInt32) -> Data? {
        let size = CGSize(width: 600, height: 600)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(hex: background).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor(hex: figure).setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 210, y: 120, width: 180, height: 180))
            context.cgContext.fillEllipse(in: CGRect(x: 110, y: 340, width: 380, height: 360))
        }
        return image.jpegData(compressionQuality: 0.85)
    }

    /// 견본 기록 사진 (9판 · FR-058) — 하늘 · 해 · 언덕 무늬. 실제 사진을 넣지 않는다 (CLAUDE.md §2).
    static func renderScene(sky: UInt32, hill: UInt32, sun: UInt32) -> Data? {
        let size = CGSize(width: 800, height: 600)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(hex: sky).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor(hex: sun).setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 540, y: 90, width: 140, height: 140))
            UIColor(hex: hill).setFill()
            context.cgContext.fillEllipse(in: CGRect(x: -200, y: 360, width: 760, height: 520))
            context.cgContext.fillEllipse(in: CGRect(x: 300, y: 400, width: 760, height: 480))
        }
        return image.jpegData(compressionQuality: 0.85)
    }

    /// 견본 명함 그림 — 지어낸 회사 · 사람 · 번호 · `example.com` 메일. CI 스크린샷과 글자 읽기 시험에 쓴다.
    /// 그림을 그리는 자리라 색은 `UIColor` 로 직접 적는다 (화면의 색 토큰 규칙은 SwiftUI 화면에 대한 것이다).
    static func renderCard(organization: String, name: String, role: String, phone: String, email: String) -> Data? {
        let size = CGSize(width: 1_050, height: 600)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(hex: 0xFBFAF6).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor(hex: 0x2F6B5E).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 24, height: size.height))
            func draw(_ text: String, size: CGFloat, weight: UIFont.Weight, color: UInt32, y: CGFloat) {
                (text as NSString).draw(at: CGPoint(x: 90, y: y), withAttributes: [
                    .font: UIFont.systemFont(ofSize: size, weight: weight),
                    .foregroundColor: UIColor(hex: color),
                ])
            }
            draw(organization, size: 40, weight: .semibold, color: 0x2F6B5E, y: 70)
            draw(name, size: 88, weight: .bold, color: 0x14181D, y: 190)
            draw(role, size: 40, weight: .regular, color: 0x33414F, y: 310)
            draw("M. \(phone)", size: 36, weight: .regular, color: 0x33414F, y: 430)
            draw("E. \(email)", size: 36, weight: .regular, color: 0x33414F, y: 490)
        }
        return image.jpegData(compressionQuality: 0.85)
    }

    /// 시드 고정 난수 (SplitMix64). 같은 입력에 같은 견본 — CI 에서 수치를 비교할 수 있게.
    struct SeededGenerator {
        private var state: UInt64
        init(seed: UInt64) { state = seed }
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }
}
