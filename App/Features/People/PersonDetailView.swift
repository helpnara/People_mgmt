import Core
import SwiftData
import SwiftUI

/// 사람 상세 (요구사항 4.2.3) — 그 사람과의 인연을 이해하는 중심 화면.
struct PersonDetailView: View {
    let person: Person

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var addingRecord = false
    @State private var confirmingDelete = false
    /// 다른 사람과 합치기 (이슈 164 · D-91).
    @State private var merging = false
    @State private var pendingRecordDelete: Record?
    /// 기록 삭제 확인 문구 — 밀어서 `삭제` 를 누를 때 만든다. 확인 창이 닫히는 동안 지운 기록을 다시 읽지 않게 (이슈 19).
    @State private var pendingRecordDeleteMessage = ""
    @State private var errorMessage: String?
    @State private var appliedArguments = false
    /// 칸 차례 · 보이기 (D-56) — 설정의 `상세 화면 칸` 이 쓴다.
    @AppStorage(DetailLayoutView.storageKey) private var layoutStored = ""
    @State private var viewingCard = false
    /// 타임라인 거르기 (FR-013) — 기록 유형(열쇠) · 태그. 둘 다 고르면 둘 다 맞는 기록.
    /// 내보내기 확인 (FR-014) — 개인정보가 담긴 파일임을 먼저 알린다.
    @State private var confirmingExport = false
    @State private var exportFailed = false
    @State private var timelineType: String?
    @State private var timelineTag: String?
    /// 타임라인 해 칩 · 이 사람 기록 안에서 찾기 (1.1.19 · 이슈 160) — 기록 10건 넘고 해가 둘 이상일 때만 보인다.
    @State private var timelineYear: Int?
    @State private var timelineQuery = ""
    /// 함께한 사람 칩으로 거르기 (1.1.19 · 이슈 161) — 고른 사람이 모두 함께한 기록만.
    @State private var timelineCompanions: Set<UUID> = []
    /// 사진으로 보기 (이슈 184) — 사진이 있는 기록은 자료가 바뀔 때 `.task` 에서 한 번 찾아 담는다.
    @State private var photoEntries: [PersonPhotoEntry] = []
    @State private var showsPhotos = false
    @State private var photoYear: Int?
    @State private var viewingPhotos: PersonPhotoStart?
    @State private var openedRecord: OpenedRecord?
    private static let photoModeAnchor = "timelinePhotoMode"
    @State private var appliedPhotoArguments = false
    /// 다음에 이야기할 것 (11판 · FR-063) — 뺄 줄(확인 창) · 저장 실패 문구. 고정(FR-066) 실패도 여기로.
    @State private var removingTalk: TalkItem?
    @State private var saveError: String?

    private var store: PersonStore { PersonStore(context: context) }

    var body: some View {
        Group {
            // 지워진 객체를 다시 그리지 않는다 (CLAUDE.md · 느린 부자 189번).
            if person.isGone {
                ContentUnavailableView("삭제된 사람입니다", systemImage: "person.slash")
            } else {
                content
            }
        }
    }

    private var content: some View {
        ScrollViewReader { proxy in
        List {
            headerSection
            // 다음에 이야기할 것 (11판 · 이슈 88 · FR-063) — 맨 위 칸 바로 아래에 늘 둔다(만나기 전에 보는 칸이라 숨기지 않는다).
            if !person.isMe {
                TalkItemsSection(person: person, removing: $removingTalk, onError: { saveError = $0 })
                // 소속 이력 (15판 · 이슈 182) — 이력이 있을 때만.
                CareerHistorySection(person: person)
            }
            // 그 아래 칸은 설정의 상세 화면 칸에서 고른 차례 · 보이기대로 (D-56 · 이 기기에만).
            ForEach(DetailLayout(stored: layoutStored).visible) { section in
                detailSection(section)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.ground)
        .task(id: PersonPhotos.signature(of: person)) {
            photoEntries = PersonPhotos.entries(of: person)
            // CI 스크린샷: -timelinePhotos 면 사진으로 보기를, -viewTimelinePhoto 면 크게 보기까지 연다 (한 번만).
            guard !appliedPhotoArguments else { return }
            appliedPhotoArguments = true
            if LaunchArguments.current.timelinePhotos, !photoEntries.isEmpty {
                showsPhotos = true
                if LaunchArguments.current.viewTimelinePhoto, let first = photoEntries.first {
                    viewingPhotos = PersonPhotos.start(photoEntries, at: first)
                } else {
                    // 사진 격자가 머리 카드 아래라 첫 화면에 안 보인다 — 바꿔 보는 단추까지 내린다.
                    try? await Task.sleep(for: .milliseconds(500))
                    proxy.scrollTo(Self.photoModeAnchor, anchor: .top)
                }
            }
        }
        .task {
            // CI 스크린샷: 관계 돌아보기 · 다음에 이야기할 것 구역까지 내린다.
            guard !person.isMe else { return }
            if LaunchArguments.current.scrollToReview {
                try? await Task.sleep(for: .milliseconds(500))
                proxy.scrollTo(RelationshipReviewSection.anchor, anchor: .top)
            } else if LaunchArguments.current.scrollToTalk {
                try? await Task.sleep(for: .milliseconds(500))
                proxy.scrollTo(TalkItemsSection.anchor(for: person), anchor: .top)
            }
        }
        }
        // 자주 쓰는 `기록 추가` 는 한 손이 닿는 아래에 — 키보드 툴바가 아니라 화면 안의 띠로 (CLAUDE.md).
        // iOS 26 은 시스템 아래 막대로 — 뒤 줄 글자가 막대처럼 흐려진다 (1.1.12 · 이슈 113 → 114).
        .floatingBottomBar {
            if !person.isMe {
            HStack {
                Spacer()
                Button {
                    addingRecord = true
                } label: {
                    Label("기록 추가", systemImage: "plus")
                        .font(.scaled(16, weight: .semibold))
                        .padding(.horizontal, Font.scaledLength(18))
                        .padding(.vertical, Font.scaledLength(12))
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.accent)
                .padding(.trailing, 16)
                .padding(.bottom, 8)
            }
            }
        }
        .navigationTitle(person.isMe ? "나" : person.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button {
                        editing = true
                    } label: {
                        Label("편집", systemImage: "pencil")
                    }
                    if !person.isMe {
                        // 고정 (11판 · 이슈 91 · FR-066) — 목록 위 고정 칸.
                        Button {
                            togglePin()
                        } label: {
                            Label(person.isPinned ? "고정 풀기" : "고정", systemImage: person.isPinned ? "pin.slash" : "pin")
                        }
                    }
                    Button {
                        confirmingExport = true
                    } label: {
                        Label("내보내기", systemImage: "square.and.arrow.up")
                    }
                    if !person.isMe {
                        // 같은 사람을 두 번 넣었을 때 (이슈 164 · D-91) — 이름이 달라도 합칠 수 있다.
                        Button {
                            merging = true
                        } label: {
                            Label("다른 사람과 합치기", systemImage: "arrow.triangle.merge")
                        }
                    }
                    Button(role: .destructive) {
                        confirmingDelete = true
                    } label: {
                        Label("삭제", systemImage: "trash")
                    }
                } label: {
                    Label("더보기", systemImage: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $editing) {
            PersonEditView(mode: .edit(person)) { _ in }
        }
        .sheet(isPresented: $addingRecord) {
            RecordEditView(mode: .create(anchor: person)) { _ in }
        }
        .sheet(isPresented: $merging) {
            NavigationStack {
                MergeChooseView(people: [person]) { kept in
                    // 이 사람이 다른 사람에게 합쳐졌으면 상세를 닫는다 — 지운 사람을 다시 그리지 않게.
                    if kept !== person { dismiss() }
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("취소") { merging = false }
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $viewingCard) {
            if let card = person.businessCard { BusinessCardViewer(data: card) }
        }
        .fullScreenCover(item: $viewingPhotos) { start in
            PersonPhotoViewer(pages: start.pages, anchor: person, selection: start.first) { record in
                viewingPhotos = nil
                if !record.isGone { openedRecord = OpenedRecord(record: record) }
            }
        }
        // 타임라인 줄의 `NavigationLink(value: record)` 와 같은 꼴(Record)로 받으면 줄을 눌러도 안 열린다 (CI 52042766978) — 감싼 꼴로.
        .navigationDestination(item: $openedRecord) { opened in
            RecordDetailView(record: opened.record)
        }
        .confirmationDialog("내보내기", isPresented: $confirmingExport, titleVisibility: .visible) {
            Button("Markdown 파일") { export(.markdown) }
            Button("PDF 파일") { export(.pdf) }
            Button("취소", role: .cancel) {}
        } message: {
            Text("\(person.name) 님의 정보와 기록 \(RecordStore.timeline(of: person).count)건이 그대로 담긴 파일을 만듭니다. 이 파일은 앱 밖으로 나가면 보호되지 않습니다 — 믿을 수 있는 곳에만 보내세요.")
        }
        .confirmationDialog("삭제", isPresented: $confirmingDelete, titleVisibility: .hidden) {
            Button("삭제", role: .destructive) { deletePerson() }
            Button("취소", role: .cancel) {}
        } message: {
            Text(store.deletionMessage(for: person))
        }
        .confirmationDialog(
            "기록 삭제",
            isPresented: Binding(get: { pendingRecordDelete != nil }, set: { if !$0 { pendingRecordDelete = nil } }),
            titleVisibility: .hidden,
            presenting: pendingRecordDelete
        ) { record in
            Button("삭제", role: .destructive) { deleteRecord(record) }
            Button("취소", role: .cancel) { pendingRecordDelete = nil }
        } message: { _ in
            Text(pendingRecordDeleteMessage)
        }
        .modifier(TalkItemAlerts(removing: $removingTalk, error: $saveError, store: store))
        .alert("내보내지 못했습니다", isPresented: $exportFailed) {
            Button("닫기", role: .cancel) {}
        } message: {
            Text("파일을 만들지 못했습니다. 기기 저장 공간이 부족하지 않은지 확인한 뒤 다시 시도해 주세요.")
        }
        .alert("삭제하지 못했습니다", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("닫기", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .onAppear {
            // CI 큰 견본: 목록에서 연 뒤 상세가 뜨기까지 (요구사항 8.5 · 기록 500건 0.5초).
            LaunchTiming.end("상세") { "상세 첫 표시 (기록 \(RecordStore.timeline(of: person).count)건)" }
            // CI 스크린샷: -addRecord 면 기록 추가 시트를 바로 연다 (한 번만).
            if !appliedArguments {
                appliedArguments = true
                if LaunchArguments.current.addRecord { addingRecord = true }
                if LaunchArguments.current.editPerson { editing = true }
                if LaunchArguments.current.viewCard, person.businessCard != nil { viewingCard = true }
            }
        }
    }

    // MARK: 구역

    /// 맨 위 칸 아래의 칸 하나. 자료가 없는 칸은 전처럼 그리지 않는다.
    @ViewBuilder
    private func detailSection(_ section: DetailSection) -> some View {
        switch section {
        case .milestones:
            // 인연 연표 (빌드 41 · FR-056) — 처음 차례는 맨 앞. 설정의 상세 화면 칸에서 숨기거나 옮긴다. 나는 없다.
            if !person.isMe { MilestoneSection(person: person) }
        case .card:
            if let card = person.businessCard {
                Section("명함") {
                    Button {
                        viewingCard = true
                    } label: {
                        BusinessCardThumbnail(data: card, maxHeight: 160)
                    }
                    .buttonStyle(.plain)
                }
            }
        // 나는 첫 인연 · 소개 · 기록이 없다 — 모든 기록에 나는 늘 있다 (이슈 12).
        case .firstEncounter:
            if !person.isMe { firstEncounterSection }
        case .review:
            if !person.isMe { RelationshipReviewSection(person: person) }
        case .introduced:
            if !person.isMe, let introduced = person.introduced, !introduced.isEmpty {
                introducedSection(introduced)
            }
        case .acquaintances:
            if !person.isMe { acquaintanceSection }
        case .timeline:
            if !person.isMe { timelineSection }
        }
    }

    /// 머리 칸의 날짜 줄 — 연락 수단 줄(`ContactRows`)과 같은 그림 칸: 14pt · 흐린 색 · 폭 20 (이슈 113).
    private func infoLine(_ text: String, symbol: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .font(.scaled(14))
                .foregroundStyle(Color.muted)
                .frame(width: Font.scaledLength(20))
                .accessibilityHidden(true)
            Text(text)
                .font(.scaled(15))
                .foregroundStyle(Color.bodyText)
        }
        .accessibilityElement(children: .combine)
    }

    private var headerSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 14) {
                    // 사진 (FR-012) — 없으면 이름 첫 글자.
                    PersonAvatar(person: person, size: 60)
                    Text(person.name)
                        .font(.scaled(26, weight: .bold))
                        .foregroundStyle(Color.ink)
                }
                // 영문 이름 (14판 · 이슈 167) — 이름 아래 작게.
                if let english = person.englishName, !english.isEmpty {
                    Text(english).font(.scaled(15)).foregroundStyle(Color.muted)
                }
                if let nickname = person.nickname, !nickname.isEmpty {
                    Text(nickname).font(.scaled(15)).foregroundStyle(Color.muted)
                }
                if let subtitle = person.subtitle, subtitle != person.relationshipType {
                    Text(subtitle).font(.scaled(16)).foregroundStyle(Color.bodyText)
                }
                // 기억할 것 (11판 · 이슈 87 · FR-062) — 만나기 전에 꼭 볼 것이라 맨 위 칸에서 눈에 띄게.
                if let note = person.keyNote, !note.isEmpty {
                    KeyNoteBox(text: note)
                }
                WrapLayout(spacing: 8) {
                    if let type = person.relationshipType, !type.isEmpty {
                        Chip(text: type, selected: true)
                    }
                    if let path = person.metThrough, !path.isEmpty {
                        Chip(text: path)
                    }
                    ForEach(person.tags, id: \.self) { tag in
                        Chip(text: "#\(tag)")
                    }
                }
                // 연락 수단 · 날짜 줄은 같은 그림 칸(폭 · 크기 · 색)에 맞춘다 (1.1.12 · 이슈 113 · 디자인 정리 2).
                ContactRows(person: person)
                    .padding(.top, 4)
                // 생일 · 연락 주기 (5판 · D-40) — 적은 사람만.
                if let month = person.birthMonth, let day = person.birthDay {
                    infoLine("생일 " + BirthdayRule.text(month: month, day: day, year: person.birthYear), symbol: "gift")
                        .padding(.top, 4)
                }
                // 기념일 (10판 · D-77) — 더한 차례대로. 해를 적었으면 몇 주년인지.
                ForEach(person.sortedSpecialDays) { special in
                    infoLine(SpecialDayText.line(special), symbol: "heart")
                }
                if let months = person.contactCadenceMonths, !person.isMe {
                    infoLine("연락 주기 \(months)개월", symbol: "bell")
                }
                if let introducer = person.introducedBy, !introducer.isGone {
                    NavigationLink(value: introducer) {
                        Label("\(introducer.name)의 소개로", systemImage: "arrow.turn.down.right")
                            .font(.scaled(15))
                            .foregroundStyle(Color.accent)
                    }
                    .accessibilityIdentifier("introducerLink")
                }
            }
            .padding(.vertical, 6)
        }
    }

    private var firstEncounterSection: some View {
        Section("첫 인연") {
            if person.hasFirstEncounter {
                VStack(alignment: .leading, spacing: 6) {
                    Text(firstMetText)
                        .font(.scaled(14, weight: .medium))
                        .foregroundStyle(Color.muted)
                    if let note = person.firstNote, !note.isEmpty {
                        Text(LinkedText.attributed(note))
                            .font(.scaled(16))
                            .foregroundStyle(Color.bodyText)
                    }
                }
                .padding(.vertical, 4)
            } else {
                Button {
                    editing = true
                } label: {
                    Label("첫 인연을 기록해 보세요 — 어떤 계기로 알게 되었나요?", systemImage: "sparkles")
                        .font(.scaled(15))
                        .foregroundStyle(Color.accent)
                }
            }
        }
    }

    /// 아는 사이 (D-30). 없으면 그리지 않는다 — 편집에서 고른다.
    @ViewBuilder
    private var acquaintanceSection: some View {
        let known = person.acquaintances
        if !known.isEmpty {
            Section("아는 사이 \(known.count)명") {
                ForEach(NameSort.sorted(known, name: \.name, createdAt: \.createdAt)) { other in
                    NavigationLink(value: other) {
                        PersonRow(person: other, evidence: nil)
                    }
                    .accessibilityIdentifier("acquaintanceRow")
                }
            }
        }
    }

    private func introducedSection(_ introduced: [Person]) -> some View {
        Section("소개한 인연 \(introduced.count)명") {
            ForEach(NameSort.sorted(introduced, name: \.name, createdAt: \.createdAt)) { other in
                NavigationLink(value: other) {
                    PersonRow(person: other, evidence: nil)
                }
                .accessibilityIdentifier("introducedRow")
            }
        }
    }

    /// 타임라인 (4.2.3). 최신순, 맨 아래에 첫 인연 시작점. 기록 행을 밀면 삭제(확인 뒤).
    /// 정렬은 한 번 그릴 때 한 번 (빌드 11 까지는 세 번 셌다 · 이슈 18).
    private var timelineSection: some View {
        let all = LaunchTiming.measure("상세 · 타임라인 정렬") { RecordStore.timeline(of: person) }
        let calendar = Calendar.current
        let years = Self.years(of: all, calendar: calendar)
        let showsFinder = all.count > Self.finderThreshold && years.count >= 2
        let query = showsFinder ? timelineQuery.trimmingCharacters(in: .whitespaces) : ""
        let year = showsFinder ? timelineYear : nil
        let companionsWanted = timelineCompanions
        let filtering = timelineType != nil || timelineTag != nil || year != nil || !query.isEmpty || !companionsWanted.isEmpty
        let timeline = filtering
            ? all.filter { record in
                ListFilter.matches(type: record.recordType, tags: record.tags, wantedType: timelineType, wantedTag: timelineTag)
                    && (year == nil || calendar.component(.year, from: record.occurredAt) == year)
                    && (companionsWanted.isEmpty || companionsWanted.isSubset(of: Set((record.participants ?? []).map(\.uuid))))
                    && (query.isEmpty || RecordFinder.matches(
                        RecordFinder.Item(day: 0, location: record.location, title: record.title, note: record.note, tags: record.tags),
                        range: nil, place: nil, query: query))
            }
            : all
        // 사진으로 보기 (이슈 184) — 사진이 있는 기록이 있을 때만 바꿔 볼 수 있다.
        let photoTotal = photoEntries.reduce(0) { $0 + $1.count }
        let photoMode = showsPhotos && photoTotal > 0
        return Section {
            if photoTotal > 0 {
                Picker("보기", selection: $showsPhotos) {
                    Text("타임라인").tag(false)
                    Text("사진 " + String(photoTotal)).tag(true)
                }
                .pickerStyle(.segmented)
                .listRowSeparator(.hidden)
                .accessibilityIdentifier("timelineMode")
                .id(Self.photoModeAnchor)
            }
            if photoMode {
                PersonPhotoGrid(entries: photoEntries.filter { !$0.record.isGone }, year: $photoYear) { entry in
                    viewingPhotos = PersonPhotos.start(photoEntries, at: entry)
                }
            } else {
            if all.isEmpty {
                Text("아직 기록이 없습니다. 함께한 일을 남겨 보세요.")
                    .font(.scaled(15))
                    .foregroundStyle(Color.muted)
            } else if all.count >= 2 {
                if showsFinder { timelineFinder(years) }
                timelineFilter(all)
            }
            // 함께 자주 있던 사람 (이슈 161) — 누르면 아래 타임라인을 거른다(여럿 고르면 모두 함께한 기록 · 다시 누르면 풀림).
            let companions: [CompanionItem] = all.isEmpty ? [] : CompanionChips.companions(of: person, in: all)
            if !companions.isEmpty {
                CompanionChips(companions: companions, selected: timelineCompanions) { other in
                    if timelineCompanions.contains(other.uuid) {
                        timelineCompanions.remove(other.uuid)
                    } else {
                        timelineCompanions.insert(other.uuid)
                    }
                }
            }
            if filtering && timeline.isEmpty {
                Text("조건에 맞는 기록이 없습니다")
                    .font(.scaled(15))
                    .foregroundStyle(Color.muted)
            }
            // 소속이 바뀐 때도 같은 줄에 (이슈 182) — 거르는 중에는 기록만. 만남이 아니라 만남 수에는 들지 않는다.
            ForEach(TimelineItem.merge(timeline, careers: filtering ? [] : person.sortedCareerEntries)) { item in
                switch item {
                case .record(let record):
                    recordRow(record)
                case .career(let entry):
                    CareerMarkerRow(entry: entry)
                }
            }
            if person.hasFirstEncounter {
                Button {
                    editing = true
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "flag")
                            .font(.scaled(15))
                            .foregroundStyle(Color.accent)
                            .frame(width: Font.scaledLength(22))
                            .padding(.top, 2)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(firstMetText)
                                .font(.scaled(13))
                                .foregroundStyle(Color.muted)
                            Text("시작점 — 처음 만남")
                                .font(.scaled(16, weight: .medium))
                                .foregroundStyle(Color.ink)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            }
        } header: {
            Text(photoMode ? "사진 · " + String(photoTotal) + "장" : all.isEmpty ? "타임라인" : (filtering ? "타임라인 · 기록 \(timeline.count) / \(all.count)건" : "타임라인 · 기록 \(all.count)건"))
        }
    }

    @ViewBuilder
    private func recordRow(_ record: Record) -> some View {
        NavigationLink(value: record) {
            TimelineRow(record: record, viewer: person)
        }
        // 기준 5 — 타임라인 줄이 실제로 그려진 때.
        .onAppear { LaunchTiming.end("상세 타임라인") { "상세 타임라인 첫 줄 그려짐" } }
        // 화면 이동 시험(UI)이 이 줄을 찾는다 (이슈 50).
        .accessibilityIdentifier("timelineRow")
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button {
                pendingRecordDeleteMessage = record.deletionMessage(viewer: person)
                pendingRecordDelete = record
            } label: {
                Label("삭제", systemImage: "trash")
            }
            .tint(Color.danger)
        }
    }

    /// 해 칩 · 찾기를 보이는 기록 수 (이슈 160 · 2026-12-08 사용자 — 10건 넘고 해가 둘 이상일 때).
    static let finderThreshold = 10

    /// 기록이 있는 해 — 늦은 해부터.
    private static func years(of records: [Record], calendar: Calendar) -> [Int] {
        Set(records.map { calendar.component(.year, from: $0.occurredAt) }).sorted(by: >)
    }

    /// 이 사람 기록 안에서 찾기 · 해 칩 (1.1.19 · 이슈 160) — 오래 알던 사람의 옛 기록으로 바로. 찾기는 제목 · 메모 · 장소 · 태그
    /// (`Core.RecordFinder` 와 같은 규칙), 해 칩은 그해 기록만. 유형 · 태그 칩과 함께 쓴다.
    @ViewBuilder
    private func timelineFinder(_ years: [Int]) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.scaled(14))
                .foregroundStyle(Color.muted)
                .accessibilityHidden(true)
            // 글자를 칠 때마다 상세 전체(타임라인 정렬 · 거르기)를 다시 그리지 않게 — 칸이 글자를 들고, 멈춘 뒤에 넘긴다 (이슈 173).
            TimelineQueryField(query: $timelineQuery)
        }
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Image(systemName: "calendar")
                    .font(.scaled(13))
                    .foregroundStyle(Color.muted)
                    .accessibilityHidden(true)
                ForEach(years, id: \.self) { year in
                    filterChip(String(year), selected: timelineYear == year) {
                        timelineYear = timelineYear == year ? nil : year
                    }
                }
            }
        }
        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
        .accessibilityIdentifier("timelineYears")
    }

    /// 타임라인 거르기 칩 (FR-013) — 이 사람의 기록에 쓰인 유형 · 태그만. 고를 것이 하나뿐이면 두지 않는다.
    @ViewBuilder
    private func timelineFilter(_ records: [Record]) -> some View {
        let usedTypes = Set(records.map(\.recordType))
        let types = RecordType.all.filter { usedTypes.contains($0.key) }
        let tags = TagCatalog(personTags: [], recordTags: records.map(\.tags)).entries.map(\.tag)
        if types.count >= 2 || !tags.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    filterChip("전체", selected: timelineType == nil && timelineTag == nil && timelineYear == nil && timelineCompanions.isEmpty) {
                        timelineType = nil
                        timelineTag = nil
                        timelineYear = nil
                        timelineCompanions = []
                    }
                    if types.count >= 2 {
                        ForEach(types) { type in
                            filterChip(type.label, selected: timelineType == type.key) {
                                timelineType = timelineType == type.key ? nil : type.key
                            }
                        }
                    }
                    ForEach(tags, id: \.self) { tag in
                        filterChip("#\(tag)", selected: timelineTag == tag) {
                            timelineTag = timelineTag == tag ? nil : tag
                        }
                    }
                }
            }
            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
        }
    }

    private func filterChip(_ text: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Chip(text: text, selected: selected)
                .tapTarget()
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var firstMetText: String {
        if let date = person.firstMetDate {
            return date.shown(precision: person.firstMetPrecision, style: .long)
        }
        return "날짜 미상"
    }

    private func export(_ format: PersonExporter.Format) {
        // 확인 창이 닫히는 동안 공유 시트를 띄우면 뜨지 않는다 — 잠깐 쉬었다가.
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            if !PersonExporter.share(person, as: format) { exportFailed = true }
        }
    }

    private func togglePin() {
        do {
            try store.setPinned(person, !person.isPinned)
        } catch {
            saveError = "\(error.localizedDescription) 기기 저장 공간이 부족하지 않은지 확인한 뒤 다시 시도해 주세요."
        }
    }

    private func deletePerson() {
        do {
            try DeletionUndo.shared.delete(person, in: context)
            dismiss()
        } catch {
            errorMessage = "\(error.localizedDescription) 기기 저장 공간이 부족하지 않은지 확인한 뒤 다시 시도해 주세요."
        }
    }

    private func deleteRecord(_ record: Record) {
        do {
            try DeletionUndo.shared.delete(record, in: context)
        } catch {
            errorMessage = "\(error.localizedDescription) 기기 저장 공간이 부족하지 않은지 확인한 뒤 다시 시도해 주세요."
        }
        pendingRecordDelete = nil
    }
}

/// 기념일 한 줄 글 (10판 · D-77) — `결혼기념일 2016년 11월 20일 · 10주년`. 몇 주년은 올해 그날이 지났든 아니든 올해 해 빼기 그 해.
enum SpecialDayText {
    static func line(_ special: SpecialDay, now: Date = Date()) -> String {
        let label = special.label.isEmpty ? "기념일" : special.label
        var text = label + " " + BirthdayRule.text(month: special.month, day: special.day, year: special.year)
        if let year = special.year {
            let years = Calendar.current.component(.year, from: now) - year
            if years >= 1 { text += " · \(years)주년" }
        }
        return text
    }
}

/// **기억할 것** 상자 (11판 · FR-062) — 사람 상세 맨 위 칸 · 만나기 전에 칸이 같이 쓴다.
struct KeyNoteBox: View {
    let text: String

    var body: some View {
        Label {
            Text(LinkedText.attributed(text))
                .font(.scaled(15))
                .foregroundStyle(Color.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
        } icon: {
            Image(systemName: "lightbulb")
                .foregroundStyle(Color.accent)
        }
        .padding(Font.scaledLength(12))
        .background(Color.accentSoft, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("기억할 것, \(text)")
        .accessibilityIdentifier("keyNoteBox")
    }
}

/// 사람 상세의 `이 사람 기록에서 찾기` 칸 (이슈 160 · 173) — 친 글자는 이 칸이 들고 있다가 0.3초 멈추면 상세에 넘긴다.
/// 상세가 글자마다 다시 그려지면 기록이 많은 사람에서 칠 때 버벅였다.
private struct TimelineQueryField: View {
    @Binding var query: String
    @State private var text = ""

    var body: some View {
        HStack(spacing: 8) {
            TextField("이 사람 기록에서 찾기 — 제목 · 메모 · 장소 · 태그", text: $text)
                .font(.scaled(15))
                .submitLabel(.search)
                .onSubmit { query = text }
                .accessibilityIdentifier("timelineQuery")
            if !text.isEmpty {
                Button {
                    text = ""
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.faint)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("찾기 지우기")
            }
        }
        .onAppear { text = query }
        .task(id: text) {
            guard text != query else { return }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            query = text
        }
    }
}

/// 사진 크게 보기에서 `기록 열기` 로 여는 기록 (이슈 184).
private struct OpenedRecord: Identifiable, Hashable {
    let record: Record
    var id: UUID { record.uuid }
    static func == (lhs: OpenedRecord, rhs: OpenedRecord) -> Bool { lhs.record.uuid == rhs.record.uuid }
    func hash(into hasher: inout Hasher) { hasher.combine(record.uuid) }
}
