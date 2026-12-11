import CoreData
import Combine
import Core
import SwiftData
import SwiftUI

/// 홈 — 사람 목록 (요구사항 4.2.1). 검색은 같은 화면의 검색 모드다 (4.2.6).
///
/// **속도 (이슈 6).** 5,000명 · 50,000건에서 정렬 · 검색을 본문이 그려질 때마다 다시 셈하니 목록 정렬이
/// 0.6~1초씩 되풀이되고 검색이 1.4~2.3초(첫 번 18초) 걸렸다. 그래서
/// - 정렬 결과와 검색 색인을 **상태에 담아** 자료가 바뀔 때만 다시 만든다 (`ModelContext.didSave` 로 자료 판을 센다)
/// - 정렬은 이름 열쇠를 항목마다 한 번만 만든다 (`Core.NameSort.sorted`)
/// - 검색 색인은 칸을 미리 접어 두고(`Core.SearchIndex`), 찾기는 주 스레드 밖에서 한다
struct PeopleListView: View {
    let arguments: LaunchArguments
    let isSampleData: Bool
    /// 견본 둘러보기 중 (D-55) — 견본 안내 줄 대신 뿌리의 띠가 말한다.
    var isDemo = false

    @Environment(\.modelContext) private var context
    /// 나를 뺀 사람들. 나는 맨 위 칸에 따로 서고 사람 수 · 검색 · 정렬에 들지 않는다 (이슈 12).
    @Query(filter: #Predicate<Person> { $0.isMe == false }) private var fetched: [Person]
    @Query(filter: #Predicate<Person> { $0.isMe == true }) private var meList: [Person]

    @State private var path = NavigationPath()

    // 아이패드 (이슈 32) — 왼쪽 바 · 사람 목록 · 상세를 나란히. 아이폰(좁은 폭)은 위의 스택 하나 그대로.
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// **뼈대는 아이패드만 폭을 따라 바꾼다** (이슈 77 · 2026-11-04 사용자). 큰 아이폰(Plus · Pro Max · Air)은 가로로 돌리면
    /// 넓은 폭이 되어 빌드 52 까지 스택 → 칸 나누기로 뼈대가 통째로 바뀌었고, 그 안의 사람 상세 · 기록 상세가 띄운 편집 창이
    /// 함께 내려가 적던 것이 사라졌다(보던 화면도 처음으로). 아이폰은 돌려도 스택 하나 그대로다.
    private var splitsByWidth: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    /// 입력 창이 열릴 때의 뼈대 — 열린 동안 폭이 바뀌어도(아이패드 화면 나누기) 이것을 쓴다 (`EditingPresence`).
    @State private var heldWide: Bool?
    private var isWide: Bool {
        guard splitsByWidth else { return false }
        return heldWide ?? (sizeClass == .regular)
    }
    @State private var section: AppSection? = .people
    @State private var selectedPersonID: UUID?
    @State private var detailPath = NavigationPath()
    @State private var networkPath = NavigationPath()
    @State private var searchText = ""
    /// 목록 정렬 (FR-027). 기기 편의라 UserDefaults.
    @AppStorage("people.sort") private var sortOption: PeopleSortOption = .name
    /// 사람 추가 창 — 명함 찍기로 열지를 창의 값으로 함께 (이슈 170 · `명함 찍기` 단축어가 그냥 추가로 열리던 것).
    @State private var addSheet: AddPersonSheet?
    @State private var addingMe = false
    @State private var pendingDelete: Person?
    @State private var errorMessage: String?
    @State private var appliedArguments = false

    /// 저장할 때마다 하나씩 오른다. 정렬 · 색인을 다시 만들 때를 이것으로 안다.
    @State private var dataVersion = 0
    /// 앱이 뒤에 있거나 잠긴 동안 들어온 변경 — 앞으로 나올 때 한 번에 센다 (이슈 31).
    @State private var pendingChange = false
    @State private var pendingRemoteChange = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var sortedPeople: [Person] = []
    @State private var searchIndex: SearchIndex?
    @State private var indexVersion = -1
    @State private var searchRows: [SearchRow] = []
    /// `searchRows` 가 어느 검색어의 결과인가 — 아직 찾는 중인지 가르려고.
    @State private var searchedText = ""
    /// 입력 상태 한 줄 (D-31). 따로 연 문맥에서 자료가 바뀔 때만 센다 — 본문에서 세지 않는다. 모두 준비되면 nil(이슈 112).
    @State private var readinessLine: String?
    /// 홈 `확인할 것` (이슈 163 · D-91) — 아는 사이 후보 · 같은 이름 쌍. 자료가 바뀔 때와 홈에 돌아올 때 센다(본문에서 세지 않는다).
    @State private var homeSuggestions: [AcquaintanceSuggestionRoute.Item] = []
    @State private var newSuggestionCount = 0
    @State private var mergeGroupCount = 0
    private let syncMonitor = CloudSyncMonitor.shared
    /// 최근 기록 3건 (FR-028) — 오늘까지의 기록 가운데 날짜가 늦은 것부터. 자료가 바뀔 때만 읽는다.
    @State private var recentRecords: [Record] = []
    /// 예정된 만남 (D-62) — 다가오는 만남 · 결과를 적을 만남. 규칙은 `Core.PlannedMeetings`, 자료가 바뀔 때만 읽는다.
    @State private var upcomingRecords: [Record] = []
    /// 고정한 사람 (11판 · 이슈 91 · FR-066) — 이름순. 자료가 바뀔 때만 센다(본문에서 전원을 훑지 않는다 · 이슈 10).
    @State private var pinnedPeople: [Person] = []
    /// 다가오는 날 (1.1.8 · 이슈 93 · FR-068) — 한 해 안의 생일 · 기념일. 홈은 30일 안의 다섯, 모두 보기는 한 해.
    @State private var upcomingDays: [UpcomingDay] = []
    @State private var showingAllDays = false
    @State private var showingCardBatch = false
    /// 공유로 받은 초안 (1.1.9 · 이슈 101 · FR-076) — 고른 초안 · 기록 추가에 채울 값 · 버릴 초안.
    @State private var sharedDrafts: [SharedDraft] = []
    @State private var pendingShare: SharedDraft?
    @State private var shareSeed: RecordSeed?
    @State private var discardingShare: SharedDraft?
    /// 기간 · 장소로 찾기 (1.1.9 · 이슈 97 · FR-072) — 검색 아래 칩. 규칙은 `Core.RecordFinder` · `PlaceCatalog`.
    @State private var searchPeriod: RecordPeriod?
    @State private var searchPlace: String?
    @State private var placeChoices: [String] = []
    @State private var foundRecords: [Record] = []
    @State private var foundTotal = 0
    /// 찾은 기록의 걸린 곳 한 줄 (이슈 158) · 기록 칸을 다 펼쳤는지 (처음 20건).
    @State private var foundSnippets: [UUID: String] = [:]
    @State private var showAllFound = false
    @State private var openAfterDays: Person?
    /// 올해 기록 모두 보기 (1.1.19 · 이슈 156) — 건수는 자료가 바뀔 때 세고, 목록은 열 때 읽는다.
    @State private var yearRecordCount = 0
    /// 올해 모두 보기 창 (이슈 156 · 168) — 기록을 **창의 값으로** 함께 넘긴다. 따로 둔 상태 배열을 창이 읽으면
    /// 본문이 그 배열을 읽지 않아 SwiftUI 가 바뀜을 따라가지 않고, 창에 빈 배열이 넘어갔다(1.1.20 · `올해 적은 기록이 아직 없습니다`).
    @State private var yearSheet: YearRecordsSheet?
    @State private var openAfterYear: Record?
    /// 이날의 추억 (1.1.19 · 이슈 159) — 지난해들의 오늘(없으면 이번 주) 기록 최대 셋 · 날짜 앞말(`1년 전 오늘`).
    @State private var onThisDayRecords: [Record] = []
    @State private var onThisDayLeads: [UUID: String] = [:]
    @State private var saveError: String?
    @State private var awaitingRecords: [Record] = []
    /// 오늘 시각을 넣은 다가오는 만남 가운데 가장 이른 시각 — 그때 예정을 다시 가른다 (이슈 108).
    @State private var plannedBoundary: Date?
    /// 목록 거르기 (FR-013) — 관계 유형 · 태그. 둘 다 고르면 둘 다 맞는 사람. 기기 편의라 저장하지 않는다.
    @State private var filterType: String?
    @State private var filterTag: String?
    /// 고를 수 있는 것 · 거른 결과 — 자료 · 정렬 · 거르기가 바뀔 때만 센다 (본문에서 전원을 훑지 않는다).
    @State private var typeChoices: [String] = []
    @State private var tagChoices: [String] = []
    @State private var filteredPeople: [Person] = []

    // 단축어 (빌드 16) — 사람 추가 · 기록 추가 · 명함 찍기.
    @ObservedObject private var shortcuts = ShortcutRequests.shared
    /// 사람 추가를 열자마자 명함 촬영을 띄운다.
    /// 누구와의 기록인지 고르는 창 — 고를 사람 목록을 창의 값으로 (이슈 170).
    @State private var recordPickSheet: RecordPickSheet?
    /// 고를 사람 — 고르기 창을 열 때 한 번 정렬한다 (본문에서 정렬하지 않는다).
    @State private var recordPick: Person?
    /// 기록 쓰기 창 — 공유 초안의 글 · 사진과 초안을 창의 값으로 (이슈 170).
    @State private var recordAnchor: RecordStart?
    /// 나에서 보통 사람으로 바꾼 이름 (iCloud 동기화 · D-43) — 한 번 알린다.
    @State private var demotedMe: [String] = UserDefaults.standard.stringArray(forKey: PersonStore.demotedMeKey) ?? []

    private var store: PersonStore { PersonStore(context: context) }

    /// 보여 줄 목록. 정렬이 끝나기 전(첫 화면 · 사람 수가 막 바뀐 때)에는 받은 차례 그대로.
    ///
    /// **여기서 사람마다 SwiftData 에 묻지 않는다 (이슈 10).** 빌드 4 에서 주 스레드가 이 자리(`filter { !$0.isGone }`)를
    /// 10초 넘게 돌다 시스템에 꺼졌다 — 본문이 그려질 때마다 전원의 삭제 여부를 두 번씩 물었다.
    /// 지운 사람은 저장과 함께 `@Query` 에서 빠지고 사람 수가 달라져 정렬 결과 대신 받은 차례를 쓴다.
    /// 그 틈의 지운 객체는 **화면에 그려지는 줄에서만** 거른다 (`ForEach` 안).
    private var displayedPeople: [Person] {
        if isFiltering { return filteredPeople }
        return sortedPeople.count == fetched.count ? sortedPeople : fetched
    }

    private var isFiltering: Bool { filterType != nil || filterTag != nil }

    /// 머리말 · 풀기 줄에 쓰는 지금 거른 것.
    private var filterSummary: String {
        [filterType, filterTag.map { "#" + $0 }].compactMap { $0 }.joined(separator: " · ")
    }

    private var isQuerying: Bool { !SearchQuery(parsing: searchText).isEmpty }
    /// 사람 칸의 결과 — 기록에서 걸린 것은 아래 기록 칸에 있다 (이슈 158).
    private var personRows: [SearchRow] { searchRows.filter { $0.hit.kind != .recordField } }

    private struct ListKey: Hashable {
        let version: Int
        let sort: PeopleSortOption
        let count: Int
        let type: String?
        let tag: String?
    }

    private struct SearchKey: Hashable {
        let text: String
        let version: Int
    }

    private struct RecordSearchKey: Hashable {
        let text: String
        let period: RecordPeriod?
        let place: String?
        let version: Int
    }

    /// 기간 · 장소 칩을 골랐나 (FR-072).
    private var isRecordSearching: Bool { searchPeriod != nil || searchPlace != nil }

    var body: some View {
        // 긴 수정자 사슬을 넷으로 나눈다 — 한 식이면 컴파일러가 형식을 제때 못 맞춘다 (CI 150 · 빌드 45 교훈).
        withObservers(withAlerts(withSheets(rootView)))
    }

    private var rootView: some View {
        Group {
            if isWide {
                wideLayout
            } else {
                NavigationStack(path: $path) {
                    home
                        .appDestinations()
                }
            }
        }
    }

    /// 시트 — 사람 추가 · 명함 여러 장 · 기록 추가 · 다가오는 날 · 나.
    private func withSheets<Content: View>(_ content: Content) -> some View {
        content
        .sheet(item: $addSheet) { sheet in
            PersonEditView(mode: .create, startsScan: sheet.scan) { person in
                show(person)
            }
        }
        // 명함 여러 장 등록 (1.1.9 · 이슈 103) — 홈 `+` 차림표에서. 저장하면 최근 등록순 목록에서 바로 보인다.
        .sheet(isPresented: $showingCardBatch) {
            CardBatchView { _ in noteChange() }
        }
        // 단축어 기록 추가 — 누구와의 기록인지 고르고, 고르기 창이 닫힌 뒤 기록 쓰기를 띄운다.
        .sheet(item: $recordPickSheet, onDismiss: {
            if let person = recordPick {
                recordPick = nil
                recordAnchor = RecordStart(person: person, seed: shareSeed, share: pendingShare)
            } else {
                // 사람을 고르지 않고 닫았으면 초안은 그대로 남는다.
                pendingShare = nil
                shareSeed = nil
            }
        }) { sheet in
            NavigationStack {
                PersonPickerView(people: sheet.people, selection: $recordPick, title: "누구와의 기록인가요")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("취소") { recordPickSheet = nil }
                        }
                    }
            }
        }
        .sheet(item: $recordAnchor, onDismiss: {
            pendingShare = nil
            shareSeed = nil
        }) { start in
            RecordEditView(mode: .create(anchor: start.person), seed: start.seed) { _ in
                // 공유 초안으로 쓴 기록이면 저장한 뒤에 초안을 지운다 — 취소하면 남는다.
                if let draft = start.share {
                    SharedDraftStore.remove(draft)
                    loadSharedDrafts()
                }
                show(start.person)
            }
        }
        .modifier(SharedDraftDialogs(discarding: $discardingShare, scenePhase: scenePhase, onChange: loadSharedDrafts))
        .sheet(isPresented: $showingAllDays, onDismiss: {
            if let person = openAfterDays {
                openAfterDays = nil
                show(person)
            }
        }) {
            UpcomingDaysView(days: upcomingDays) { person in
                openAfterDays = person
                showingAllDays = false
            }
        }
        .sheet(item: $yearSheet, onDismiss: {
            if let record = openAfterYear {
                openAfterYear = nil
                openRecord(record)
            }
        }) { sheet in
            ThisYearRecordsView(year: sheet.year, records: sheet.records) { record in
                openAfterYear = record
                yearSheet = nil
            }
        }
        .sheet(isPresented: $addingMe) {
            PersonEditView(mode: .createMe) { _ in }
        }
    }

    /// 확인 창 · 알림.
    private func withAlerts<Content: View>(_ content: Content) -> some View {
        content
        .confirmationDialog(
            "삭제",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .hidden,
            presenting: pendingDelete
        ) { person in
            Button("삭제", role: .destructive) { delete(person) }
            Button("취소", role: .cancel) { pendingDelete = nil }
        } message: { person in
            Text(store.deletionMessage(for: person))
        }
        .alert("삭제하지 못했습니다", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("닫기", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .alert("저장하지 못했습니다", isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
            Button("닫기", role: .cancel) {}
        } message: {
            Text(saveError ?? "")
        }
        .alert("나는 한 사람만 둡니다", isPresented: Binding(get: { !demotedMe.isEmpty }, set: { if !$0 { demotedMe = [] } })) {
            Button("확인", role: .cancel) {
                UserDefaults.standard.removeObject(forKey: PersonStore.demotedMeKey)
            }
        } message: {
            Text("다른 기기에서도 나를 적어 두어 나가 둘이 되었습니다. 먼저 만든 나를 남기고 나머지는 보통 사람으로 바꿨습니다 — \(demotedMe.joined(separator: ", ")). 지우지는 않았습니다.")
        }
    }

    /// 저장소 · 장면 · 단축어 감시와 자료 세기.
    private func withObservers<Content: View>(_ content: Content) -> some View {
        content
        .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in
            noteChange()
        }
        // 입력 창이 열린 동안 뼈대를 붙잡는다 — 닫히면 그때의 폭을 따른다 (이슈 77).
        .onChange(of: EditingPresence.shared.isEditing) { _, editing in
            heldWide = editing ? (splitsByWidth && sizeClass == .regular) : nil
        }
        // 다른 기기에서 바뀐 자료가 iCloud 로 들어왔을 때 (D-42) — 정렬 · 색인 · 요약을 다시 세고, 나가 둘이면 정리한다.
        // 앱이 뒤에 있거나 잠긴 동안(조용한 푸시로 깨어남)에는 표시만 하고, 앞으로 나올 때 센다 (이슈 31).
        .onReceive(NotificationCenter.default.publisher(for: .NSPersistentStoreRemoteChange).receive(on: RunLoop.main)) { _ in
            guard CloudSync.isActive else { return }
            guard StoreAccess.isReadable(scenePhase) else {
                pendingChange = true
                pendingRemoteChange = true
                return
            }
            applyRemoteChange()
        }
        .onChange(of: scenePhase) { _, _ in
            guard StoreAccess.isReadable(scenePhase) else { return }
            if pendingRemoteChange { applyRemoteChange() }
            if pendingChange {
                pendingChange = false
                dataVersion += 1
            }
            // 잠긴 채 받은 위젯 URL 은 풀린 뒤에 연다 (FR-075).
            handleShortcut()
            // 뒤에 있는 동안 약속 시각 · 날이 지났을 수 있다 — 예정을 다시 가른다 (이슈 108).
            if scenePhase == .active {
                loadPlannedRecords()
                loadRecentRecords()
            }
        }
        .task(id: plannedBoundary) {
            // 앱을 켜 둔 채 오늘 약속의 시각이 오면 다가오는 만남 → 결과를 적을 만남 (이슈 108).
            guard let boundary = plannedBoundary else { return }
            let wait = boundary.timeIntervalSinceNow
            if wait > 0 { try? await Task.sleep(for: .seconds(wait + 1)) }
            guard !Task.isCancelled else { return }
            loadPlannedRecords()
            loadRecentRecords()
        }
        .onChange(of: fetched.count) { _, _ in handleShortcut() }
        .task(id: ListKey(version: dataVersion, sort: sortOption, count: fetched.count, type: filterType, tag: filterTag)) {
            // 저장 · iCloud 받기가 잇따르면 한 번만 센다 (이슈 173) — 처음 그릴 때는 기다리지 않는다.
            if !sortedPeople.isEmpty {
                try? await Task.sleep(for: .milliseconds(200))
                guard !Task.isCancelled else { return }
            }
            sortedPeople = LaunchTiming.measure("목록 정렬 (\(fetched.count)명)") {
                PersonStore.sorted(fetched, by: sortOption)
            }
            if !sortedPeople.isEmpty { LaunchTiming.once("목록 정렬 끝 (\(sortedPeople.count)명)") }
            refreshFilter()
            pinnedPeople = NameSort.sorted(fetched.filter { !$0.isGone && $0.isPinned }, name: \.name, createdAt: \.createdAt)
            loadPlaceChoices()
            // 예정을 먼저 — 최근 기록은 결과를 적을 만남과 겹치는 기록을 뺀다.
            LaunchTiming.measure("예정된 만남 읽기") { loadPlannedRecords() }
            LaunchTiming.measure("최근 기록 3건 읽기") { loadRecentRecords() }
            LaunchTiming.measure("다가오는 날 읽기") {
                upcomingDays = StoreAccess.isReadable(scenePhase)
                    ? UpcomingDays.all(in: context, today: UpcomingDays.today(), within: UpcomingDays.year) : upcomingDays
            }
        }
        .task(id: SearchKey(text: searchText, version: dataVersion)) {
            await runSearch()
        }
        .task(id: RecordSearchKey(text: searchText, period: searchPeriod, place: searchPlace, version: dataVersion)) {
            // 글자로 찾을 때는 칠 때마다 모든 기록을 훑지 않게 사람 찾기와 같이 멈춘 뒤에 (이슈 158).
            if isQuerying {
                try? await Task.sleep(for: PeopleSearch.debounce)
                guard !Task.isCancelled else { return }
            }
            await findRecords()
        }
        // 자료가 바뀌면 센 마지막 기록일을 바로 비운다 — 다시 셀 때까지 줄이 직접 센다 (이슈 173).
        .onChange(of: dataVersion) { _, _ in LastRecordIndex.shared.invalidate() }
        .task(id: dataVersion) {
            // 저장이 이어지면(하루 10명 입력) 마지막 저장 뒤 한 번만 센다.
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            // 그 1초 사이에 뒤로 가거나 잠겼으면 앞으로 나올 때 다시 (이슈 31).
            guard StoreAccess.isReadable(scenePhase) else {
                pendingChange = true
                return
            }
            await BackgroundGrace.run("home") { await refreshAfterChange() }
        }
        .task { await applyArgumentsOnce() }
        .onAppear { LaunchTiming.once("목록 화면 나타남 (사람 \(fetched.count)명 읽힘)") }
        // 후보 화면 · 같은 이름 화면에서 돌아오면 다시 센다 — 본 후보 · 다른 사람임이 바뀌었을 수 있다.
        .onAppear { refreshAttention() }
        .onChange(of: shortcuts.pending) { _, _ in handleShortcut() }
        .onAppear(perform: handleShortcut)
    }

    /// 목록 화면 — 아이폰은 이것이 뿌리, 아이패드는 사람 칸의 왼쪽 목록이다.
    private var home: some View {
        Group {
            if fetched.isEmpty && meList.isEmpty && searchText.isEmpty {
                EmptyPeopleView(onAdd: { addSheet = AddPersonSheet(scan: false) }, onDemo: { DemoMode.shared.start() })
            } else {
                // 아래 찾기 칸 뒤로 목록 글자가 비치지 않게 — 시스템 가장자리 흐림 (1.1.12 · 이슈 113 → 114).
                list.softBottomEdge()
            }
        }
        .background(Color.ground)
        .navigationTitle(isWide ? "사람" : "느린 인연")
        .searchable(text: $searchText, prompt: PeopleSearch.prompt)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                // 정렬 · 거르기 (FR-027 · FR-013) — 위 줄 단추를 늘리지 않게 차림표 하나에.
                Menu {
                    Picker("정렬", selection: $sortOption) {
                        ForEach(PeopleSortOption.allCases) { option in
                            Text(option.label).tag(option)
                        }
                    }
                    if !typeChoices.isEmpty {
                        Picker("관계 유형", selection: $filterType) {
                            Text("관계 유형 전체").tag(String?.none)
                            ForEach(typeChoices, id: \.self) { type in
                                Text(type).tag(String?.some(type))
                            }
                        }
                    }
                    if !tagChoices.isEmpty {
                        Picker("태그", selection: $filterTag) {
                            Text("태그 전체").tag(String?.none)
                            ForEach(tagChoices, id: \.self) { tag in
                                Text("#\(tag)").tag(String?.some(tag))
                            }
                        }
                    }
                    if isFiltering {
                        Button {
                            clearFilter()
                        } label: {
                            Label("거르기 풀기", systemImage: "xmark.circle")
                        }
                    }
                } label: {
                    Label("정렬 · 거르기", systemImage: isFiltering ? "line.3.horizontal.decrease.circle.fill" : "arrow.up.arrow.down")
                }
            }
            // 아이패드는 왼쪽 바에 내 인맥 · 설정이 있다 (이슈 32) — 위 단추는 아이폰에만.
            if !isWide {
                ToolbarItem(placement: .topBarLeading) {
                    // 내 인맥 (6번째 묶음) — 목록 위 단추 (2026-10-18 사용자 결정).
                    NavigationLink(value: NetworkRoute(tab: .graph)) {
                        Label("내 인맥", systemImage: "point.3.connected.trianglepath.dotted")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    // 설정 (FR-030 · D-34) — 백업 · 복원 · 개인정보 안내. 값으로 연다 (이슈 16).
                    NavigationLink(value: SettingsRoute()) {
                        Label("설정", systemImage: "gearshape")
                    }
                }
            }
            ToolbarItem(placement: .primaryAction) {
                // 사람 추가 · 명함 여러 장 등록 (1.1.9 · 이슈 103 · 2026-11-06 사용자) — 여러 장은 따로 메뉴로.
                Menu {
                    Button {
                        addSheet = AddPersonSheet(scan: false)
                    } label: {
                        Label("사람 추가", systemImage: "person.badge.plus")
                    }
                    Button {
                        showingCardBatch = true
                    } label: {
                        Label("명함 여러 장 등록", systemImage: "rectangle.stack.badge.plus")
                    }
                } label: {
                    Label("추가", systemImage: "plus")
                }
                .accessibilityIdentifier("addMenu")
            }
        }
    }

    /// 저장 뒤 — 앞에 있으면 바로 다시 세고, 뒤에 있거나 잠겼으면 표시만 (이슈 31).
    private func noteChange() {
        if StoreAccess.isReadable(scenePhase) {
            dataVersion += 1
        } else {
            pendingChange = true
        }
    }

    /// 다른 기기의 변경을 반영한다 — 다시 세고, 나가 둘이면 정리한다 (D-43).
    private func applyRemoteChange() {
        pendingRemoteChange = false
        dataVersion += 1
        if let names = try? store.resolveDuplicateMe(), !names.isEmpty { demotedMe = names }
    }

    /// 단축어가 남긴 요청을 한 번 처리한다 (빌드 16). 앱이 꺼져 있었으면 목록이 뜬 뒤에, 켜져 있었으면 바로.
    private func handleShortcut() {
        guard let request = shortcuts.pending else { return }
        // 잠겨 있거나 아직 자료를 못 읽었으면 두었다가 — 풀리면 `onChange(scenePhase)` · 자료를 읽으면 다시 온다.
        let needsPeople: Bool
        switch request {
        case .open, .addRecordWith: needsPeople = true
        case .addPerson, .addRecord, .scanCard: needsPeople = false
        }
        if needsPeople, !StoreAccess.isReadable(scenePhase) || fetched.isEmpty { return }
        shortcuts.pending = nil
        switch request {
        case .open(let target):
            // 위젯에서 (1.1.9 · FR-075) — 그 사람 · 그 기록. 지운 사람이면 아무것도 열지 않는다.
            let personID: UUID
            var recordID: UUID?
            switch target {
            case .person(let id): personID = id
            case .record(let id, let person):
                personID = person
                recordID = id
            }
            guard let person = fetched.first(where: { $0.uuid == personID && !$0.isGone }) else { return }
            path = NavigationPath()
            open(person, recordID: recordID)
        case .addPerson:
            addSheet = AddPersonSheet(scan: false)
        case .scanCard:
            addSheet = AddPersonSheet(scan: true)
        case .addRecordWith(let id):
            // `이 사람과 기록 남기기` 단축어 (1.1.18 · 이슈 155) — 그 사람이 함께한 사람으로 들어간 기록 추가. 지운 사람이면 아무것도.
            guard let person = fetched.first(where: { $0.uuid == id && !$0.isGone }) else { return }
            pendingShare = nil
            shareSeed = nil
            recordAnchor = RecordStart(person: person, seed: nil, share: nil)
        case .addRecord:
            // 사람이 없으면 기록을 붙일 곳이 없다 — 사람 추가부터.
            guard !fetched.isEmpty else {
                addSheet = AddPersonSheet(scan: false)
                return
            }
            recordPick = nil
            recordPickSheet = RecordPickSheet(people: PersonStore.sorted(fetched.filter { !$0.isGone }, by: .name))
        }
    }

    private var list: some View {
        List {
            // 기간 · 장소로 찾기 (1.1.9 · FR-072) — 검색창을 열었을 때만(또는 칩을 골라 둔 동안) 보인다.
            SearchFilterChips(period: $searchPeriod, place: $searchPlace, places: placeChoices)
            // 견본 둘러보기 (D-55) — 목록 첫 칸. 화면 위에 띄우면 내비게이션 막대의 단추를 덮는다(빌드 33 CI 스크린샷 36).
            if isDemo {
                Section {
                    DemoBanner(demo: DemoMode.shared)
                }
            }
            if isSampleData && !isDemo && !arguments.storeShots {
                Section {
                    Label("견본 자료입니다. 실제 인연이 아닙니다.", systemImage: "info.circle")
                        .font(.scaled(13))
                        .foregroundStyle(Color.muted)
                }
            }
            if !isQuerying && !isRecordSearching {
                // 확인할 것 (이슈 163 · D-91) — 있을 때만 홈 맨 위에. 누르면 그 화면으로 바로.
                if hasAttention { attentionSection }
                if !sharedDrafts.isEmpty { sharedDraftSection }
                meSection
                if !pinnedPeople.isEmpty && !isFiltering {
                    pinnedSection
                }
                if let readinessLine, !fetched.isEmpty {
                    Section {
                        // 입력 상태 (D-31) — 무엇을 더 적으면 무엇이 보이는지. 내 인맥의 입력 상태 칸으로 간다.
                        let label = Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("입력 상태").font(.scaled(15, weight: .semibold)).foregroundStyle(Color.ink)
                                Text(readinessLine).font(.scaled(13)).foregroundStyle(Color.muted)
                            }
                        } icon: {
                            Image(systemName: "checklist").foregroundStyle(Color.accent)
                        }
                        if isWide {
                            // 아이패드는 왼쪽 바의 입력 상태 칸으로 (이슈 32).
                            Button { openSection(.network(.readiness)) } label: { label }
                                .buttonStyle(.plain)
                        } else {
                            NavigationLink(value: NetworkRoute(tab: .readiness)) { label }
                        }
                    }
                }
                if !awaitingRecords.isEmpty {
                    recordSection(awaitingRecords, title: "결과를 적을 만남", id: "awaitingSection") { _ in "결과 적기" }
                }
                if !upcomingRecords.isEmpty {
                    recordSection(upcomingRecords, title: "다가오는 만남", id: "upcomingSection") { $0.upcomingPhrase }
                }
                if upcomingDays.contains(where: { $0.daysAway <= UpcomingDays.soon }) {
                    upcomingDaysSection
                }
                // 이날의 추억 (이슈 159) — 없는 날은 칸이 안 보인다.
                if !onThisDayRecords.isEmpty {
                    recordSection(onThisDayRecords, title: "이날의 추억", id: "onThisDaySection") { onThisDayLeads[$0.uuid] ?? "" }
                }
                if !recentRecords.isEmpty {
                    recordSection(recentRecords, title: "최근 기록", id: "recentSection", lead: nil,
                                  moreLabel: yearRecordCount > recentRecords.count ? "올해 모두 보기 · \(yearRecordCount)건" : nil) {
                        yearSheet = YearRecordsSheet(year: Calendar.current.component(.year, from: Date()), records: loadYearRecords())
                    }
                }
                Section {
                    if isFiltering {
                        Button {
                            clearFilter()
                        } label: {
                            Label("\(filterSummary)만 보는 중 — 누르면 모두 보기", systemImage: "line.3.horizontal.decrease.circle.fill")
                                .font(.scaled(14))
                                .foregroundStyle(Color.accent)
                        }
                        if displayedPeople.isEmpty {
                            Text("조건에 맞는 사람이 없습니다")
                                .font(.scaled(15))
                                .foregroundStyle(Color.muted)
                        }
                    }
                    // 줄마다 정확히 한 칸 (`LiveRow`) — 줄 안에 `if` 를 바로 두면 줄 수가 정해지지 않아 SwiftUI 가 5,000줄을
                    // 미리 다 만든다(기준 5 · 실행 80: 화면이 나타난 뒤 첫 줄까지 2.3초). 지운 사람 거르기는 그 칸 안에서.
                    ForEach(displayedPeople) { person in
                        LiveRow(isGone: person.isGone) {
                            personLink(person) {
                                PersonRow(person: person, evidence: nil, showsLastRecord: true, showsPhoto: true)
                            }
                            // 기준 5 — 사람 줄이 실제로 그려진 때 (정렬이 끝난 때보다 늦다).
                            .onAppear { LaunchTiming.once("첫 사람 줄 그려짐") }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                // 역할 없는 단추 — `role: .destructive` 는 확인 전에 줄을 먼저 접는다 (느린 부자 178~182).
                                Button {
                                    pendingDelete = person
                                } label: {
                                    Label("삭제", systemImage: "trash")
                                }
                                .tint(Color.danger)
                            }
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                pinButton(person)
                            }
                        }
                    }
                } header: {
                    Text(isFiltering
                         ? "\(displayedPeople.count)명 · \(sortOption.label) · \(filterSummary)"
                         : "\(displayedPeople.count)명 · \(sortOption.label)")
                }
            } else {
                // 찾기 결과는 `사람` · `기록` 두 칸 (1.1.19 · 이슈 158 · 2026-12-07 사용자) — 기록에서 걸린 것은 사람이 아니라
                // 기록 줄(날짜 · 함께한 사람 · 제목 · 걸린 곳)로 아래 칸에. 장소로 찾으면 누구랑 언제가 바로 보인다(이슈 157).
                if isQuerying && (!personRows.isEmpty || foundRecords.isEmpty) {
                Section {
                    if personRows.isEmpty && searchedText == searchText {
                        noPeopleFound
                    }
                    ForEach(personRows) { row in
                        LiveRow(isGone: row.person.isGone) {
                            // 기록에서 일치했으면 그 기록 상세까지 바로 연다 (FR-034). 그래서 NavigationLink 가 아니라 Button 이다.
                            Button {
                                open(row.person, recordID: row.hit.recordID)
                            } label: {
                                HStack {
                                    PersonRow(person: row.person, evidence: row.hit.evidence, showsPhoto: true)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.scaled(13, weight: .semibold))
                                        .foregroundStyle(Color.faint)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } header: {
                    Text(searchedText == searchText ? "사람 \(personRows.count)명" : "찾는 중…")
                }
                }
                if isRecordSearching || (isQuerying && !foundRecords.isEmpty) { recordSearchSection }
            }
        }
        .listStyle(.insetGrouped)
        // 홈 칸 사이를 한 간격으로 (1.1.12 · 이슈 113) — 머리글 없는 칸과 있는 칸의 간격이 들쭉날쭉했다.
        .listSectionSpacing(.custom(24))
        .scrollContentBackground(.hidden)
        // 검색하는 동안 키보드가 가린 아래 결과까지 내려갈 수 있게 (이슈 80).
        .keyboardScrollRoom()
    }

    /// 홈에 보이는 예정 · 결과 대기 기록의 수. 더 있으면 칸 머리에 모두 몇 건인지 적는다.
    static let plannedShown = 5
    /// 찾은 기록 — 처음 보이는 수 · 읽어 두는 끝 (이슈 158).
    static let foundShown = 20
    static let foundLimit = 300

    /// 최근 기록 (FR-028) · 결과를 적을 만남 · 다가오는 만남 (D-62) — 누르면 그 기록으로.
    /// 아이패드는 함께한 사람의 상세를 오른쪽에 열고 그 위에 기록을 연다. `lead` 는 날짜 앞의 말(`3일 후` · `결과 적기`).
    private func recordSection(_ records: [Record], title: String, id: String,
                               lead: ((Record) -> String)?, moreLabel: String? = nil,
                               onMore: @escaping () -> Void = {}) -> some View {
        Section {
            ForEach(records.prefix(Self.plannedShown)) { record in
                if !record.isGone {
                    if isWide {
                        Button {
                            if let person = Self.firstCompanion(of: record) { open(person, recordID: record.uuid) }
                        } label: {
                            HStack {
                                RecentRecordRow(record: record, lead: lead?(record))
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    } else {
                        NavigationLink(value: record) {
                            RecentRecordRow(record: record, lead: lead?(record))
                        }
                    }
                }
            }
            // 올해 모두 보기 (1.1.19 · 이슈 156) — 다가오는 날의 `한 해 모두 보기` 와 같은 꼴.
            if let moreLabel {
                Button(action: onMore) {
                    Label(moreLabel, systemImage: "calendar")
                        .font(.scaled(15))
                        .foregroundStyle(Color.accent)
                }
                .accessibilityIdentifier(id + "More")
            }
        } header: {
            Text(records.count > Self.plannedShown ? "\(title) · 모두 \(records.count)건" : title)
                .accessibilityIdentifier(id)
        }
    }

    /// 기록 하나를 연다 — 아이폰은 스택에, 아이패드는 함께한 사람의 상세 위에 (최근 기록 줄과 같다).
    private func openRecord(_ record: Record) {
        guard !record.isGone else { return }
        if isWide {
            if let person = Self.firstCompanion(of: record) { open(person, recordID: record.uuid) }
        } else {
            path.append(record)
        }
    }

    /// 이날의 추억 (이슈 159) — 해마다 그해 오늘의 앞뒤 3일만 읽어(기록이 있는 첫 해까지 · 길어도 60해) `Core.OnThisDay` 가 고른다.
    /// 날짜 정밀도가 `일` 인 기록 · 안 만난 약속이 아닌 기록만. 홈이 자료를 다시 셀 때 함께 센다.
    private func loadOnThisDay(calendar: Calendar) {
        var first = FetchDescriptor<Record>(sortBy: [SortDescriptor(\.occurredAt)])
        first.fetchLimit = 1
        guard let earliest = (try? context.fetch(first))?.first else {
            onThisDayRecords = []
            onThisDayLeads = [:]
            return
        }
        let today = UpcomingDays.today(calendar: calendar)
        let firstYear = max(calendar.component(.year, from: earliest.occurredAt), today.year - 60)
        var pool: [Record] = []
        var year = today.year - 1
        while year >= firstYear - 1 {
            let anchor = CivilDate.clamped(year: year, month: today.month, day: today.day)
            if let center = calendar.date(from: DateComponents(year: anchor.year, month: anchor.month, day: anchor.day)),
               let from = calendar.date(byAdding: .day, value: -OnThisDay.window, to: center),
               let to = calendar.date(byAdding: .day, value: OnThisDay.window + 1, to: center) {
                let descriptor = FetchDescriptor<Record>(
                    predicate: #Predicate<Record> { $0.occurredAt >= from && $0.occurredAt < to && $0.didNotMeet == false }
                )
                pool += (try? context.fetch(descriptor)) ?? []
            }
            year -= 1
        }
        var byID: [String: Record] = [:]
        var items: [OnThisDay.Item] = []
        for record in pool where !record.isGone && DatePrecision.of(record.occurredPrecision) == .day {
            let key = record.uuid.uuidString
            guard byID[key] == nil else { continue }
            byID[key] = record
            let parts = calendar.dateComponents([.year, .month, .day], from: record.occurredAt)
            items.append(OnThisDay.Item(id: key, date: CivilDate(year: parts.year ?? 2000, month: parts.month ?? 1, day: parts.day ?? 1)))
        }
        let picks = OnThisDay.pick(items, today: today)
        onThisDayRecords = picks.compactMap { byID[$0.id] }
        var leads: [UUID: String] = [:]
        for pick in picks {
            if let record = byID[pick.id] { leads[record.uuid] = pick.phrase }
        }
        onThisDayLeads = leads
    }

    /// 저장 · iCloud 받기 뒤 홈을 다시 센다 (`.task(id: dataVersion)`). 단계마다 **앱이 아직 앞에 있는지** 다시 본다 —
    /// 처음에 한 번만 보면 도중에 뒤로 가도 저장소를 이어서 읽어 0xdead10cc 로 꺼질 수 있다 (이슈 172). 못 끝낸 것은 앞으로 나올 때 다시.
    private func refreshAfterChange() async {
        func stillHere() -> Bool {
            guard !Task.isCancelled else { return false }
            guard StoreAccess.isReadable(scenePhase) else {
                pendingChange = true
                return false
            }
            return true
        }
        // 반복 약속의 다음 회차 (1.1.9 · 이슈 94 · FR-069) — 때가 된 회차마다 하나. 만들면 저장 알림으로 다시 센다.
        _ = try? RecordStore(context: context).spawnDueRepeats()
        // 목록 줄의 마지막 기록일 — 줄마다 세지 않게 한 번에 (이슈 173).
        await LastRecordIndex.shared.rebuild(container: context.container)
        guard stillHere() else { return }
        LaunchTiming.once("입력 상태 세기 시작 (자료 판 \(dataVersion))")
        let status = await NetworkSnapshotBuilder.homeStatus(container: context.container, version: dataVersion)
        guard stillHere() else { return }
        let input = status.readiness
        homeSuggestions = status.suggestions
        refreshAttention()
        // 모두 준비되면 홈에서는 접는다 (1.1.11 · 이슈 112 · 2026-11-14 사용자) — 덜 된 칸이 다시 생기면(사람이 늘어 비율이
        // 내려가는 등) 다시 보인다. 내 인맥 → 입력 상태에서는 늘 본다.
        let readiness = InputReadiness.evaluate(input)
        readinessLine = input.people > 0 && readiness.contains(where: { $0.level != .ready })
            ? InputReadiness.summary(readiness) : nil
        // 알림도 다시 건다 (D-40) — 생일 · 처음 만난 날 · 기록이 바뀌었을 수 있다. 켠 알림이 없으면 바로 끝난다.
        await ReminderScheduler.refresh(container: context.container)
        guard stillHere() else { return }
        // 홈 화면 위젯의 요약 (1.1.9 · 이슈 100) · 공유로 받은 초안 (이슈 101).
        await WidgetBridge.refresh(container: context.container)
        guard stillHere() else { return }
        // 단축어가 고를 사람 목록 (1.1.18 · 이슈 155).
        await ShortcutPeopleIndex.refresh(container: context.container)
        guard stillHere() else { return }
        loadSharedDrafts()
        // 검색 색인도 미리 만들어 둔다 (이슈 8) — 첫 검색이 기다리지 않게.
        if !fetched.isEmpty, indexVersion != dataVersion {
            await rebuildIndex()
        }
    }

    /// 올해 1월 1일 0시 · 내일 0시.
    private static func thisYearBounds(calendar: Calendar = .current) -> (from: Date, to: Date) {
        let now = Date()
        let year = calendar.component(.year, from: now)
        let from = calendar.date(from: DateComponents(year: year, month: 1, day: 1)) ?? now
        let to = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        return (from, to)
    }

    /// 올해 기록 모두 (이슈 156) — 오늘까지 · 안 만난 약속 빼고 · 날짜가 늦은 것부터. 창을 열 때 한 번 읽는다.
    private func loadYearRecords() -> [Record] {
        guard StoreAccess.isReadable(scenePhase) else { return [] }
        let bounds = Self.thisYearBounds()
        let from = bounds.from, to = bounds.to
        let descriptor = FetchDescriptor<Record>(
            predicate: #Predicate<Record> { $0.occurredAt >= from && $0.occurredAt < to && $0.didNotMeet == false }
        )
        return ((try? context.fetch(descriptor)) ?? []).filter { !$0.isGone }.sorted {
            TimelineSort.areInIncreasingOrder((occurredAt: $0.occurredAt, minute: $0.occurredMinute, createdAt: $0.createdAt),
                                              (occurredAt: $1.occurredAt, minute: $1.occurredMinute, createdAt: $1.createdAt))
        }
    }

    /// 함께한 사람 가운데 이름 순으로 처음 — 나는 뺀다.
    private static func firstCompanion(of record: Record) -> Person? {
        let others = (record.participants ?? []).filter { !$0.isGone && !$0.isMe }
        return NameSort.sorted(others, name: \.name, createdAt: \.createdAt).first
    }

    /// 고를 수 있는 관계 유형 · 태그와 거른 결과 (FR-013). 규칙은 `Core.ListFilter` · `TagCatalog` 하나다.
    /// 고른 것이 자료에서 사라졌으면(태그 이름을 바꾸는 등) 거르기를 푼다.
    private func refreshFilter() {
        let people = fetched.filter { !$0.isGone }
        LaunchTiming.measure("거르기 고를 것 (\(people.count)명)") {
            typeChoices = ListFilter.typeChoices(people.map(\.relationshipType))
            tagChoices = TagCatalog(personTags: people.map(\.tags), recordTags: []).entries.map(\.tag)
        }
        if let type = filterType, !typeChoices.contains(where: { NameSort.key($0) == NameSort.key(type) }) { filterType = nil }
        if let tag = filterTag, !tagChoices.contains(where: { TagNormalizer.key($0) == TagNormalizer.key(tag) }) { filterTag = nil }
        guard isFiltering else {
            filteredPeople = []
            return
        }
        filteredPeople = sortedPeople.filter {
            !$0.isGone && ListFilter.matches(type: $0.relationshipType, tags: $0.tags, wantedType: filterType, wantedTag: filterTag)
        }
    }

    private func clearFilter() {
        filterType = nil
        filterTag = nil
    }

    /// 오늘까지의 기록 가운데 날짜가 늦은 셋 (같은 날이면 나중에 적은 것부터). 잠긴 동안은 읽지 않는다 (이슈 31).
    /// 앱이 막 뜰 때는 아직 앞에 나오기 전이라 여기서 걸린다 — 표시만 해 두면 앞으로 나올 때 다시 센다(빌드 27 CI 스크린샷 02).
    private func loadRecentRecords() {
        guard StoreAccess.isReadable(scenePhase) else {
            pendingChange = true
            return
        }
        let calendar = Calendar.current
        let endOfToday = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: Date())) ?? Date()
        var descriptor = FetchDescriptor<Record>(
            // 안 만난 약속은 최근 기록이 아니다 (이슈 117).
            predicate: #Predicate<Record> { $0.occurredAt < endOfToday && $0.didNotMeet == false },
            sortBy: [SortDescriptor(\.occurredAt, order: .reverse), SortDescriptor(\.createdAt, order: .reverse)]
        )
        // 결과를 적을 만남(D-62) · 오늘의 다가오는 만남(시각 전 · 이슈 108)에 이미 보이는 기록은 빼고 셋 — 홈에 같은 기록이 두 번 서지 않게.
        descriptor.fetchLimit = 3 + Self.plannedShown * 2
        let shown = Set(awaitingRecords.map(\.uuid) + upcomingRecords.map(\.uuid))
        // 같은 날 안의 차례는 시각까지 (8판 · D-63) — 규칙은 `Core.TimelineSort` 하나다.
        let fetchedRecent = ((try? context.fetch(descriptor)) ?? []).filter { !shown.contains($0.uuid) }.sorted {
            TimelineSort.areInIncreasingOrder((occurredAt: $0.occurredAt, minute: $0.occurredMinute, createdAt: $0.createdAt),
                                              (occurredAt: $1.occurredAt, minute: $1.occurredMinute, createdAt: $1.createdAt))
        }
        recentRecords = Array(fetchedRecent.prefix(3))
        loadOnThisDay(calendar: calendar)
        // 올해 모두 보기의 건수 (이슈 156) — 세기만 한다.
        let bounds = Self.thisYearBounds(calendar: calendar)
        let yearFrom = bounds.from, yearTo = bounds.to
        yearRecordCount = (try? context.fetchCount(FetchDescriptor<Record>(
            predicate: #Predicate<Record> { $0.occurredAt >= yearFrom && $0.occurredAt < yearTo && $0.didNotMeet == false }
        ))) ?? 0
    }

    /// 예정된 만남 (D-62) — 다가오는 만남(오늘보다 뒤)과 결과를 적을 만남(지난 60일 안 · 미리 적고 그날 이후 안 고친 것).
    /// 지난 60일부터의 기록만 읽는다 — 그보다 앞은 어느 쪽에도 들지 않는다. 가르는 규칙은 `Core.PlannedMeetings` 하나다.
    private func loadPlannedRecords() {
        guard StoreAccess.isReadable(scenePhase) else {
            pendingChange = true
            return
        }
        let calendar = Calendar.current
        let today = DayIndex.of(Date(), calendar: calendar)
        let from = calendar.date(byAdding: .day, value: -(PlannedMeetings.window + 1),
                                 to: calendar.startOfDay(for: Date())) ?? .distantPast
        let descriptor = FetchDescriptor<Record>(predicate: #Predicate<Record> { $0.occurredAt >= from })
        // 안 만난 약속은 다가오는 만남 · 결과를 적을 만남에 서지 않는다 (이슈 117).
        let records = ((try? context.fetch(descriptor)) ?? []).filter { !$0.isGone && $0.countsAsMeeting }
        let now = Date()
        let nowMinute = Record.nowMinute(now, calendar: calendar)
        let entries = records.map { $0.plannedEntry(calendar: calendar) }
        let plan = PlannedMeetings.plan(entries, today: today, nowMinute: nowMinute)
        let byID = Dictionary(records.map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
        upcomingRecords = plan.upcoming.compactMap { byID[$0] }
        awaitingRecords = plan.awaiting.compactMap { byID[$0] }
        // 오늘 시각을 넣은 다가오는 만남 가운데 가장 이른 시각 — 그때 다시 가른다(앱을 켜 둔 채 시각을 넘길 때 · 이슈 108).
        let nextMinute = entries
            .filter { PlannedMeetings.isLaterToday($0, today: today, nowMinute: nowMinute) }
            .compactMap(\.minute)
            .min()
        plannedBoundary = nextMinute.flatMap {
            calendar.date(bySettingHour: $0 / 60, minute: $0 % 60, second: 0, of: now)
        }
    }

    /// **공유로 받은 초안** (1.1.9 · 이슈 101 · FR-076) — 누르면 누구와의 기록인지 고르고 기록 추가로. 밀어서 버리기(확인).
    // MARK: 확인할 것 (이슈 163 · D-91)

    /// iCloud 와 주고받지 못했을 때의 설명 — 동기화를 켠 때만.
    private var syncFailure: String? {
        guard CloudSync.isActive else { return nil }
        return syncMonitor.uploadError ?? syncMonitor.downloadError ?? syncMonitor.lastError
    }

    private var hasAttention: Bool {
        newSuggestionCount > 0 || mergeGroupCount > 0 || syncFailure != nil
    }

    /// 새 후보 수 · 같은 사람 후보 묶음 수 · 구분 표시할 사람. 자료가 바뀔 때와 홈에 돌아올 때만.
    /// 묶음 찾기는 이름을 로마자로 바꿔 보는 계산이라 본문 밖(떼어 낸 작업)에서 센다.
    private func refreshAttention() {
        let seen = SeenSuggestionPairs.load()
        newSuggestionCount = homeSuggestions.filter { !seen.contains($0.id) }.count
        let people = fetched.filter { !$0.isGone }
        SameNameIndex.ids = MergeCandidates.sameNameIDs(in: people)
        let inputs = MergeCandidates.inputs(people)
        let distinct = DistinctPairs.load()
        Task {
            let groups = await MergeCandidates.groups(inputs, distinct: distinct)
            mergeGroupCount = groups.count
        }
    }

    private var attentionSection: some View {
        Section {
            if newSuggestionCount > 0 {
                let route = AcquaintanceSuggestionRoute(items: homeSuggestions)
                let label = attentionLabel("새 아는 사이 후보", detail: "모임 · 만남에서 새로 이어진 사람들",
                                           count: "\(newSuggestionCount)쌍", systemImage: "person.2")
                if isWide {
                    Button {
                        openSection(.network(.readiness))
                        networkPath.append(route)
                    } label: { label }
                    .buttonStyle(.plain)
                } else {
                    NavigationLink(value: route) { label }
                }
            }
            if mergeGroupCount > 0 {
                NavigationLink {
                    MergeCandidatesView()
                } label: {
                    attentionLabel("같은 사람 후보", detail: "같은 사람이면 합치고, 다른 사람이면 그대로",
                                   count: "\(mergeGroupCount)묶음", systemImage: "person.crop.rectangle.stack")
                }
            }
            if let failure = syncFailure {
                let label = attentionLabel("iCloud 동기화 실패", detail: failure, count: nil, systemImage: "exclamationmark.icloud")
                if isWide {
                    Button { openSection(.settings) } label: { label }
                        .buttonStyle(.plain)
                } else {
                    NavigationLink(value: SettingsRoute()) { label }
                }
            }
        } header: {
            Text("확인할 것")
                .accessibilityIdentifier("attentionSection")
        }
    }

    private func attentionLabel(_ title: String, detail: String, count: String?, systemImage: String) -> some View {
        Label {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.scaled(15, weight: .semibold)).foregroundStyle(Color.ink)
                    Text(detail).font(.scaled(13)).foregroundStyle(Color.muted).readableLineLimit(1)
                }
                Spacer(minLength: 8)
                if let count {
                    Text(count).font(.scaled(15)).monospacedDigit().foregroundStyle(Color.accent)
                }
            }
        } icon: {
            Image(systemName: systemImage).foregroundStyle(Color.accent)
        }
    }

    private var sharedDraftSection: some View {
        Section {
            ForEach(sharedDrafts) { draft in
                Button {
                    startShare(draft)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: draft.photoFiles.isEmpty ? "square.and.arrow.down" : "photo")
                            .font(.scaled(16))
                            .foregroundStyle(Color.accent)
                            .frame(width: Font.scaledLength(24))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(draft.headline)
                                .font(.scaled(16, weight: .medium))
                                .foregroundStyle(Color.ink)
                                .lineLimit(2)
                            Text(sharedDetail(draft))
                                .font(.scaled(13))
                                .foregroundStyle(Color.muted)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.scaled(13, weight: .semibold))
                            .foregroundStyle(Color.faint)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    // 역할 없는 단추 — 확인 전에 줄을 접지 않게 (느린 부자 178~182).
                    Button {
                        discardingShare = draft
                    } label: {
                        Label("버리기", systemImage: "trash")
                    }
                    .tint(Color.danger)
                }
                .accessibilityIdentifier("sharedDraftRow")
            }
        } header: {
            Text("공유로 받은 초안 \(sharedDrafts.count)")
        } footer: {
            Text("누르면 누구와의 기록인지 고른 뒤 기록 추가로 이어집니다. 왼쪽으로 밀면 버립니다.")
        }
    }

    private func sharedDetail(_ draft: SharedDraft) -> String {
        let when = RelativeDay.phrase(from: draft.createdAt, to: Date(), calendar: .current)
        return draft.photoFiles.isEmpty ? "\(when) 받음" : "\(when) 받음 · 사진 \(draft.photoFiles.count)장"
    }

    private func loadSharedDrafts() {
        sharedDrafts = SharedDraftStore.drafts()
    }

    /// 초안의 사진을 기록 사진 크기로 줄여 두고 사람을 고르게 한다. 사람이 없으면 사람 추가부터.
    private func startShare(_ draft: SharedDraft) {
        guard !fetched.isEmpty else {
            addSheet = AddPersonSheet(scan: false)
            return
        }
        Task {
            var photos: [Data] = []
            for data in SharedDraftStore.photos(of: draft) {
                if let photo = await RecordPhotos.normalized(from: data) { photos.append(photo) }
            }
            pendingShare = draft
            shareSeed = RecordSeed(note: draft.text, photos: photos)
            recordPick = nil
            recordPickSheet = RecordPickSheet(people: PersonStore.sorted(fetched.filter { !$0.isGone }, by: .name))
        }
    }

    /// 일치하는 사람이 없을 때 — 요구사항 문구 그대로 (전수조사 이슈 22). 조사는 `Core.Josa` 로.
    /// 1.1.9 부터 목록 안의 줄이다 — 화면 전체를 덮으면 기간 · 장소 칩(FR-072)까지 가린다.
    private var noPeopleFound: some View {
        let shown = TextNormalization.normalized(searchText)
        return VStack(alignment: .leading, spacing: 6) {
            Label("'\(shown)'\(Josa.gwaWa(shown)) 일치하는 사람이 없습니다", systemImage: "magnifyingglass")
                .font(.scaled(16, weight: .medium))
                .foregroundStyle(Color.ink)
            Text("이름 · 소속 · 장소 · 메모 · 태그로 찾습니다. 태그만 찾으려면 #을 붙이세요.")
                .font(.scaled(14))
                .foregroundStyle(Color.muted)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    /// 기간 · 장소 칩으로 찾은 기록 (FR-072) — 최근 것부터 50건. 누르면 그 기록.
    private var recordSearchSection: some View {
        Section {
            if foundRecords.isEmpty {
                Text("조건에 맞는 기록이 없습니다")
                    .font(.scaled(15))
                    .foregroundStyle(Color.muted)
            }
            ForEach(showAllFound ? foundRecords : Array(foundRecords.prefix(Self.foundShown))) { record in
                if !record.isGone {
                    if isWide {
                        Button {
                            if let person = Self.firstCompanion(of: record) { open(person, recordID: record.uuid) }
                        } label: {
                            HStack {
                                RecentRecordRow(record: record, snippet: foundSnippets[record.uuid])
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    } else {
                        NavigationLink(value: record) {
                            RecentRecordRow(record: record, snippet: foundSnippets[record.uuid])
                        }
                    }
                }
            }
            // 처음 20건 · 더 보기 (이슈 158 · 2026-12-07 사용자).
            if !showAllFound && foundRecords.count > Self.foundShown {
                Button {
                    showAllFound = true
                } label: {
                    Label("더 보기 · \(foundRecords.count - Self.foundShown)건", systemImage: "chevron.down")
                        .font(.scaled(15))
                        .foregroundStyle(Color.accent)
                }
                .accessibilityIdentifier("moreFoundRecords")
            }
        } header: {
            Text(foundTotal > foundRecords.count ? "기록 \(foundTotal)건 · 최근 \(foundRecords.count)건" : "기록 \(foundTotal)건")
                .accessibilityIdentifier("recordSearchSection")
        }
    }

    /// 자주 쓴 장소 여섯 (FR-072) — 최근 기록 500건에서. 자료가 바뀔 때만 센다.
    private func loadPlaceChoices() {
        guard StoreAccess.isReadable(scenePhase) else { return }
        var descriptor = FetchDescriptor<Record>(sortBy: [SortDescriptor(\.occurredAt, order: .reverse)])
        descriptor.fetchLimit = 500
        let records = ((try? context.fetch(descriptor)) ?? []).filter { !$0.isGone }
        placeChoices = PlaceCatalog.top(records.map(\.location))
        if let place = searchPlace, !placeChoices.contains(place) { searchPlace = nil }
    }

    /// 칩 · 검색어로 기록을 찾는다 (FR-072) — 기간이 있으면 그 날들만 읽는다. 규칙은 `Core.RecordFinder` 하나다.
    /// 기록 찾기 (이슈 158 · 173) — 모든 기록을 견주는 일은 **주 스레드 밖**에서 따로 연 문맥으로 하고(칠 때마다 수만 건을 훑으면
    /// 화면이 멈췄다), 보일 300건만 열쇠로 다시 읽는다. 규칙은 그대로 `Core.RecordFinder` · `TimelineSort`.
    private func findRecords() async {
        showAllFound = false
        // 칩을 고르지 않아도 글자로 찾으면 기록 칸이 나온다 (이슈 158). `#` 은 태그만 찾기 표시라 기록 찾기에서는 뗀다.
        guard isRecordSearching || isQuerying, StoreAccess.isReadable(scenePhase) else {
            foundRecords = []
            foundTotal = 0
            foundSnippets = [:]
            return
        }
        let calendar = Calendar.current
        let today = UpcomingDays.today(calendar: calendar)
        let range = searchPeriod.map { RecordFinder.range($0, today: today) }
        func start(of dayNumber: Int) -> Date? {
            let civil = CivilDate(dayNumber: dayNumber)
            return calendar.date(from: DateComponents(year: civil.year, month: civil.month, day: civil.day))
        }
        let bounds: (from: Date, to: Date)? = {
            guard let range, let from = start(of: range.lowerBound), let to = start(of: range.upperBound + 1) else { return nil }
            return (from, to)
        }()
        let query = searchText.replacingOccurrences(of: "#", with: "")
        let place = searchPlace
        let container = context.container
        let limit = Self.foundLimit
        let result = await Task.detached(priority: .userInitiated) {
            Self.matchRecords(container: container, bounds: bounds, range: range, place: place, query: query,
                              calendar: calendar, limit: limit)
        }.value
        guard !Task.isCancelled else { return }
        let ids = result.ids
        let rows = (try? context.fetch(FetchDescriptor<Record>(predicate: #Predicate<Record> { ids.contains($0.uuid) }))) ?? []
        var byID: [UUID: Record] = [:]
        for record in rows where !record.isGone { byID[record.uuid] = record }
        foundTotal = result.total
        foundRecords = ids.compactMap { byID[$0] }
        foundSnippets = result.snippets
    }

    private struct RecordMatches: Sendable {
        let total: Int
        let ids: [UUID]
        let snippets: [UUID: String]
    }

    /// 따로 연 문맥에서 — 걸린 기록의 열쇠(시간 역순 · 앞 `limit` 건)와 걸린 글 조각.
    nonisolated private static func matchRecords(container: ModelContainer, bounds: (from: Date, to: Date)?, range: ClosedRange<Int>?,
                                                 place: String?, query: String, calendar: Calendar, limit: Int) -> RecordMatches {
        let context = ModelContext(container)
        var descriptor = FetchDescriptor<Record>()
        if let bounds {
            let from = bounds.from, to = bounds.to
            descriptor.predicate = #Predicate<Record> { $0.occurredAt >= from && $0.occurredAt < to }
        }
        struct Hit {
            let id: UUID
            let occurredAt: Date
            let minute: Int?
            let createdAt: Date
            let item: RecordFinder.Item
        }
        var hits: [Hit] = []
        for record in (try? context.fetch(descriptor)) ?? [] {
            let parts = calendar.dateComponents([.year, .month, .day], from: record.occurredAt)
            let day = CivilDate(year: parts.year ?? 2000, month: parts.month ?? 1, day: parts.day ?? 1).dayNumber
            let item = RecordFinder.Item(day: day, location: record.location, title: record.title, note: record.note, tags: record.tags)
            guard RecordFinder.matches(item, range: range, place: place, query: query) else { continue }
            hits.append(Hit(id: record.uuid, occurredAt: record.occurredAt, minute: record.occurredMinute,
                            createdAt: record.createdAt, item: item))
        }
        hits.sort {
            TimelineSort.areInIncreasingOrder((occurredAt: $0.occurredAt, minute: $0.minute, createdAt: $0.createdAt),
                                              (occurredAt: $1.occurredAt, minute: $1.minute, createdAt: $1.createdAt))
        }
        let top = hits.prefix(limit)
        var snippets: [UUID: String] = [:]
        if !query.trimmingCharacters(in: .whitespaces).isEmpty {
            for hit in top {
                let item = RecordFinder.Item(day: 0, location: hit.item.location, title: hit.item.title, note: hit.item.note, tags: hit.item.tags)
                if let line = RecordFinder.snippet(item, query: query) { snippets[hit.id] = line }
            }
        }
        return RecordMatches(total: hits.count, ids: top.map(\.id), snippets: snippets)
    }

    /// **다가오는 날** (1.1.8 · 이슈 93 · FR-068) — 30일 안의 생일 · 기념일 다섯. 누르면 그 사람. 더 있으면 모두 보기(한 해).
    private var upcomingDaysSection: some View {
        let soon = upcomingDays.filter { $0.daysAway <= UpcomingDays.soon }
        return Section {
            ForEach(soon.prefix(Self.plannedShown)) { day in
                LiveRow(isGone: day.person.isGone) {
                    personLink(day.person) {
                        UpcomingDayRow(day: day)
                    }
                    .accessibilityIdentifier("upcomingDayRow")
                }
            }
            if upcomingDays.count > min(soon.count, Self.plannedShown) {
                Button {
                    showingAllDays = true
                } label: {
                    Label("한 해 모두 보기 · \(upcomingDays.count)건", systemImage: "calendar")
                        .font(.scaled(15))
                        .foregroundStyle(Color.accent)
                }
                .accessibilityIdentifier("allUpcomingDays")
            }
        } header: {
            Text("다가오는 날")
                .accessibilityIdentifier("upcomingDaysSection")
        }
    }

    /// **고정** (11판 · 이슈 91 · FR-066) — 자주 만나는 사람을 목록 위에. 아래 목록에도 그대로 남는다.
    private var pinnedSection: some View {
        Section {
            ForEach(pinnedPeople) { person in
                LiveRow(isGone: person.isGone) {
                    personLink(person) {
                        PersonRow(person: person, evidence: nil, showsLastRecord: true, showsPhoto: true)
                    }
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        pinButton(person)
                    }
                    .accessibilityIdentifier("pinnedRow")
                }
            }
        } header: {
            Text("고정")
        }
    }

    /// 줄을 왼쪽에서 밀어 고정 · 고정 풀기. 지우는 일이 아니라 확인 없이 바로 한다.
    private func pinButton(_ person: Person) -> some View {
        Button {
            do {
                try store.setPinned(person, !person.isPinned)
            } catch {
                saveError = "\(error.localizedDescription) 기기 저장 공간이 부족하지 않은지 확인한 뒤 다시 시도해 주세요."
            }
        } label: {
            Label(person.isPinned ? "고정 풀기" : "고정", systemImage: person.isPinned ? "pin.slash" : "pin")
        }
        .tint(Color.accent)
    }

    /// **나** (이슈 12). 인맥은 나를 기준으로 그린다 — 목록 맨 위에 늘 있다.
    @ViewBuilder
    private var meSection: some View {
        Section {
            if let me = meList.first, !me.isGone {
                personLink(me) {
                    HStack(spacing: 12) {
                        // 사진이 있으면 사진, 없으면 사람 그림 (빌드 29 실기기 — 나에게 넣은 사진이 목록에 안 보였다).
                        // 크기는 큰 글씨에서 1.6배에서 멈춘다 — 가장 큰 글씨에서 이름보다 커지지 않게 (빌드 18).
                        PersonAvatar(person: me, size: 36, placeholderSymbol: "person.crop.circle.fill")
                        PersonRow(person: me, evidence: nil)
                    }
                }
            } else {
                Button {
                    addingMe = true
                } label: {
                    Label("내 정보를 적어 보세요", systemImage: "person.crop.circle.badge.plus")
                        .font(.scaled(16, weight: .semibold))
                        .foregroundStyle(Color.accent)
                }
            }
        } header: {
            Text("나")
        } footer: {
            if meList.isEmpty {
                Text("인맥은 나를 기준으로 그립니다. 내 이름 · 소속 · 연락 수단 · 명함을 적어 두세요.")
            }
        }
    }

    /// 검색어가 멈춘 뒤 300ms 에 한 번만 센다 (요구사항 5.3). 색인은 자료가 바뀐 뒤 처음 찾을 때만 다시 만든다.
    private func runSearch() async {
        let text = searchText
        let query = SearchQuery(parsing: text)
        guard !query.isEmpty else {
            searchRows = []
            searchedText = text
            return
        }
        try? await Task.sleep(for: PeopleSearch.debounce)
        guard !Task.isCancelled else { return }

        if searchIndex == nil || indexVersion != dataVersion {
            await rebuildIndex()
            guard !Task.isCancelled else { return }
        }
        guard let index = searchIndex else { return }
        let started = Date()
        let hits = await Task.detached(priority: .userInitiated) { SearchMatcher.hits(query, in: index) }.value
        LaunchTiming.log("검색 '\(text)' (\(index.count)명)", since: started)
        guard !Task.isCancelled else { return }

        var byID: [UUID: Person] = [:]
        for person in fetched { byID[person.uuid] = person }
        searchRows = hits.compactMap { hit in byID[hit.personID].map { SearchRow(person: $0, hit: hit) } }
        searchedText = text
    }

    /// 색인을 따로 연 문맥에서 만든다 (이슈 8) — 주 스레드는 기다리기만 한다.
    private func rebuildIndex() async {
        let version = dataVersion
        let index = await SearchIndexBuilder.build(container: context.container)
        // 만드는 사이 저장이 또 있었으면 이 색인은 옛것이다 — 다음 검색 · 다음 미리 만들기가 다시 만든다.
        guard version == dataVersion else { return }
        searchIndex = index
        indexVersion = version
    }

    /// 사람 상세를 열고, 기록이 지정됐으면 그 기록 상세까지 연다.
    private func open(_ person: Person, recordID: UUID?) {
        show(person)
        if let recordID, let record = (person.records ?? []).first(where: { $0.uuid == recordID }) {
            if isWide { detailPath.append(record) } else { path.append(record) }
        }
    }

    /// 사람을 연다 — 아이폰은 스택에 쌓고, 아이패드는 사람 칸의 오른쪽에 (이슈 32).
    private func show(_ person: Person) {
        if isWide {
            section = .people
            selectedPersonID = person.uuid
            detailPath = NavigationPath()
        } else {
            path.append(person)
        }
    }

    /// 아이패드 왼쪽 바의 칸을 연다 — 그 칸에서 쌓아 둔 화면 · 고른 점은 비운다.
    private func openSection(_ next: AppSection) {
        section = next
        networkPath = NavigationPath()
    }

    /// 목록의 사람 한 줄 — 아이폰은 상세로 넘어가고, 아이패드는 오른쪽에 연다(고른 줄은 옅게 칠한다).
    @ViewBuilder
    private func personLink<Content: View>(_ person: Person, @ViewBuilder content: () -> Content) -> some View {
        if isWide {
            Button {
                show(person)
            } label: {
                HStack {
                    content()
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .listRowBackground(selectedPersonID == person.uuid ? Color.accent.opacity(0.15) : nil)
            .accessibilityAddTraits(selectedPersonID == person.uuid ? .isSelected : [])
        } else {
            NavigationLink(value: person) { content() }
        }
    }

    // MARK: - 아이패드 (이슈 32)

    /// 아이패드 칸 나누기 — **한 칸에 화면 쌓기(NavigationStack)는 하나만** (이슈 50).
    ///
    /// 빌드 25~34 는 왼쪽 바 옆 한 칸 안에 목록 쌓기와 상세 쌓기를 나란히 두었다. 그러면 시스템이 상세 쪽 쌓기를 따로 보지 않아,
    /// 상세 안의 링크(타임라인 기록 · 소개자 · 소개한 인연 · 아는 사이 · 함께한 사람)를 눌러도 목적지가 없는 목록 쪽으로 가서
    /// 아무 일도 없었다(화면 이동 시험 · 아이패드 4개 모두 실패). 그래서 사람 칸은 애플이 권하는 **세 칸 분할**(왼쪽 바 · 목록 · 상세)로,
    /// 다른 칸은 두 칸 분할로 둔다. 칸을 바꾸면 분할 화면이 새로 만들어지지만, 고른 칸 · 사람은 상태로 남는다.
    @ViewBuilder
    private var wideLayout: some View {
        switch section ?? .people {
        case .people:
            NavigationSplitView {
                sidebar
            } content: {
                home
                    .navigationSplitViewColumnWidth(min: 320, ideal: Self.listWidth, max: 460)
            } detail: {
                personDetailStack
            }
        case .network(let tab):
            NavigationSplitView {
                sidebar
            } detail: {
                networkPane(tab)
            }
        case .settings:
            NavigationSplitView {
                sidebar
            } detail: {
                NavigationStack {
                    SettingsView()
                        .appDestinations()
                }
            }
        }
    }

    /// 왼쪽 바 — 사람 · 내 인맥 넷 · 설정. 세로로 돌리면 숨김 단추로 접힌다(시스템 기본).
    private var sidebar: some View {
        List(selection: Binding(get: { section }, set: { if let next = $0 { openSection(next) } })) {
            Section {
                Label("사람", systemImage: "person.2").tag(AppSection.people)
            }
            Section("내 인맥") {
                ForEach(NetworkView.Tab.allCases) { tab in
                    Label(tab.label, systemImage: tab.symbol).tag(AppSection.network(tab))
                }
            }
            Section {
                Label("설정", systemImage: "gearshape").tag(AppSection.settings)
            }
        }
        .navigationTitle("느린 인연")
    }

    /// 사람 칸의 상세 — 분할 화면의 상세 칸 뿌리가 쌓기 하나다. 상세 안에서 기록 · 소개한 사람으로 더 들어간다.
    private var personDetailStack: some View {
        NavigationStack(path: $detailPath) {
            Group {
                if let id = selectedPersonID {
                    PersonByIDView(id: id)
                        .id(id)
                } else {
                    ContentUnavailableView("사람을 고르세요", systemImage: "person.crop.rectangle",
                                           description: Text("왼쪽 목록에서 사람을 누르면 여기에 그 사람과의 인연이 보입니다."))
                }
            }
            .appDestinations()
        }
    }

    /// 내 인맥 칸 — 칸 전체를 쓴다. 관계도는 **칸 전체 높이**, 누른 사람은 관계도 위에 **떠 있는 요약 카드** (이슈 51 · 2026-10-28 사용자 —
    /// 빌드 25~35 의 아래 4분의 1 칸에 사람 상세 전체를 두니 보기 불편했다). 카드의 `자세히 보기` 는 칸 전체에 상세를 열고,
    /// 뒤로 가면 관계도로 돌아온다 — 쌓기는 하나다 (이슈 50 · D-57).
    private func networkPane(_ tab: NetworkView.Tab) -> some View {
        NavigationStack(path: $networkPath) {
            NetworkView(initialTab: tab, showsTabs: false, floatsCard: tab == .graph)
                .appDestinations()
        }
        .id(tab)
    }

    /// 목록 칸 너비 — 글자 크기를 따르되 너무 좁거나 넓지 않게.
    private static var listWidth: CGFloat { min(max(Font.scaledLength(340), 320), 460) }

    private func delete(_ person: Person) {
        if selectedPersonID == person.uuid { selectedPersonID = nil }
        do {
            // 지운 직후 5초 동안 되돌리기 (FR-031).
            try DeletionUndo.shared.delete(person, in: context)
        } catch {
            errorMessage = "\(error.localizedDescription) 기기 저장 공간이 부족하지 않은지 확인한 뒤 다시 시도해 주세요."
        }
        pendingDelete = nil
    }

    /// CI 스크린샷용 실행 인자를 **한 번만** 적용한다. `@Query` 가 첫 결과를 내놓을 시간을 조금 준다.
    private func applyArgumentsOnce() async {
        guard !appliedArguments else { return }
        appliedArguments = true
        try? await Task.sleep(for: .milliseconds(300))
        LaunchTiming.mark("목록 첫 표시 (\(fetched.count)명)")
        if let search = arguments.search { searchText = search }
        if let tag = arguments.filterTag { filterTag = tag }
        if arguments.previewTour {
            await runPreviewTour()
            return
        }
        if arguments.openSettings {
            if isWide { openSection(.settings) } else { path.append(SettingsRoute()) }
            return
        }
        if arguments.openFillFirstMet {
            let snapshot = await NetworkSnapshotBuilder.build(container: context.container)
            let route = PeopleListRoute(title: "처음 만난 날이 빈 사람", ids: snapshot.gaps.noFirstMet, fill: .firstMet)
            if isWide {
                openSection(.network(.readiness))
                networkPath.append(route)
            } else {
                path.append(route)
            }
            return
        }
        if arguments.openSuggestions {
            let snapshot = await NetworkSnapshotBuilder.build(container: context.container)
            let route = AcquaintanceSuggestionRoute(items: snapshot.suggestions)
            if isWide {
                openSection(.network(.readiness))
                networkPath.append(route)
            } else {
                path.append(route)
            }
            return
        }
        if let name = arguments.openNetwork {
            let tab = NetworkView.Tab(rawValue: name) ?? .graph
            if isWide { openSection(.network(tab)) } else { path.append(NetworkRoute(tab: tab)) }
            return
        }
        if arguments.measureSave { measureSaves() }
        if arguments.addPerson { addSheet = AddPersonSheet(scan: false) }
        if arguments.cardBatch { showingCardBatch = true }
        var opened: Person?
        if arguments.openMe {
            opened = meList.first
        } else if let name = arguments.openPerson {
            opened = fetched.first { NameSort.key($0.name) == NameSort.key(name) }
        } else if arguments.openFirstPerson {
            opened = PersonStore.sorted(fetched, by: .name).first
        }
        if let opened {
            LaunchTiming.begin("상세")
            LaunchTiming.begin("상세 타임라인")
            show(opened)
            if arguments.openRecord, let latest = RecordStore.timeline(of: opened).first {
                if isWide { detailPath.append(latest) } else { path.append(latest) }
            } else if let title = arguments.openRecordTitle,
                      let record = RecordStore.timeline(of: opened).first(where: { $0.displayTitle == title }) {
                if isWide { detailPath.append(record) } else { path.append(record) }
            }
        }
    }
}

/// 목록의 한 줄 — 지운 사람이면 높이 없는 빈 줄. 줄마다 언제나 한 칸이라 목록이 보이는 줄만 그린다 (기준 5).
/// 지운 객체는 그려지는 줄에서만 거른다(CLAUDE.md) — 거르는 자리는 그대로이고, `ForEach` 바로 안의 `if` 만 이 칸 안으로 옮겼다.
private struct LiveRow<Content: View>: View {
    let isGone: Bool
    @ViewBuilder let content: () -> Content

    var body: some View {
        if isGone {
            Color.clear
                .frame(height: 0)
                .listRowSeparator(.hidden)
                .accessibilityHidden(true)
        } else {
            content()
        }
    }
}

extension PeopleListView {
    /// **스토어 미리보기 영상** (`-previewTour`) — 녹화가 붙을 시간을 두고, 정해진 차례로 화면을 넘긴다. 아이폰 약 24초 · 아이패드 약 25초.
    /// 스토어 영상은 15~30초여야 한다 — 차례를 바꾸면 CI 의 자르는 길이(`-t`)와 함께 본다.
    @MainActor fileprivate func runPreviewTour() async {
        func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        func post(_ name: Notification.Name, _ object: Any?) { NotificationCenter.default.post(name: name, object: object) }
        guard let person = fetched.first(where: { NameSort.key($0.name) == NameSort.key("김하늘") }) else { return }
        if isWide {
            await pause(2.5)
            show(person)                                   // 목록 + 그 사람의 인연
            await pause(4)
            openSection(.network(.graph))                  // 관계도
            await pause(3)
            post(PreviewTour.selectPerson, person.name)    // 점을 누른 것처럼 — 떠 있는 요약 카드
            await pause(3.5)
            networkPath.append(PersonID(id: person.uuid))  // 자세히 보기
            await pause(3.5)
            networkPath.removeLast()
            await pause(1.5)
            post(PreviewTour.timeSlice, 2025)              // 시점 막대 — 지난해
            await pause(3)
            post(PreviewTour.timeSlice, nil)
            await pause(1.5)
            openSection(.network(.overview))               // 돌아보기
        } else {
            await pause(3.5)
            show(person)                                   // 사람 상세
            await pause(4)
            if let latest = RecordStore.timeline(of: person).first {
                path.append(latest)                        // 기록 상세
                await pause(3)
            }
            path = NavigationPath()
            await pause(1.2)
            path.append(NetworkRoute(tab: .graph))         // 관계도
            await pause(3.5)
            post(PreviewTour.timeSlice, 2025)              // 시점 막대 — 지난해
            await pause(3)
            post(PreviewTour.timeSlice, nil)
            await pause(1.5)
            path.removeLast()
            await pause(0.8)
            path.append(NetworkRoute(tab: .overview))      // 돌아보기
        }
    }

    /// CI 큰 견본(`-measureSave`): 사람 한 명 · 기록 한 건을 저장소 문으로 저장해 시간을 남긴다 (요구사항 8.5 저장 0.3초).
    /// 견본은 메모리 저장소라 실기기 디스크보다 빠를 수 있다 — 숫자는 참고로 본다.
    @MainActor fileprivate func measureSaves() {
        var draft = PersonDraft()
        draft.name = "저장시간견본"
        let created = LaunchTiming.measure("저장 · 사람 추가 (\(fetched.count)명 저장소)") {
            try? PersonStore(context: context).create(draft)
        }
        guard let person = created else { return }
        var record = RecordDraft(anchor: person)
        record.title = "저장 시간 견본"
        _ = LaunchTiming.measure("저장 · 기록 추가") {
            try? RecordStore(context: context).create(record)
        }
    }
}

/// 검색 결과 한 줄.
struct SearchRow: Identifiable {
    let person: Person
    let hit: SearchHit
    var id: UUID { hit.personID }
}

struct PersonRow: View {
    let person: Person
    let evidence: String?
    /// 목록에서만 마지막 기록일을 날 수로 (FR-040 · 이슈 7). 선택기 · 검색 결과에서는 끈다.
    var showsLastRecord = false
    /// 사진 썸네일 (FR-012) — 사람 목록 · 검색 결과에서만. 고르기 창은 이름만으로 빠르게.
    var showsPhoto = false

    var body: some View {
        if showsPhoto {
            HStack(spacing: 12) {
                PersonAvatar(person: person, size: 40)
                text
            }
        } else {
            text
        }
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(person.name)
                .font(.scaled(17, weight: .semibold))
                .foregroundStyle(Color.ink)
            // 마지막 기록일은 소속 줄 오른쪽에 — 이름 옆 위쪽에 떠 있으면 어긋나 보였다 (1.1.12 · 이슈 113).
            // 큰 글씨에서는 소속 아래로 (D-33).
            // 소속이 빈 동명이인은 처음 만난 날 · 등록한 날로 가른다 (이슈 164 ③).
            let subtitle = person.subtitle ?? SameNameIndex.fallback(for: person)
            if subtitle != nil || showsLastRecord {
                AdaptiveStack {
                    if let subtitle {
                        Text(subtitle)
                            .font(.scaled(14))
                            .foregroundStyle(Color.muted)
                            .readableLineLimit(1)
                    }
                    if showsLastRecord {
                        Spacer(minLength: 8)
                        Text(lastRecordText)
                            .font(.scaled(12))
                            .foregroundStyle(Color.muted)
                            .readableLineLimit(1)
                            .layoutPriority(1)
                    }
                }
            }
            if let evidence {
                Text(evidence)
                    .font(.scaled(13))
                    .foregroundStyle(Color.accent)
                    .readableLineLimit(1)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    /// 기록 날짜는 그날 정오로 저장하므로 **날 수**로 센다 — 시각으로 세면 오전에 오늘 기록이 `3시간 후` 가 된다 (이슈 7).
    private var lastRecordText: String {
        guard let last = LastRecordIndex.shared.lastRecord(of: person) else { return "기록 없음" }
        return "마지막 기록 " + RelativeDay.phrase(from: last, to: Date(), calendar: .current)
    }
}

/// 공유 초안 버리기 확인 · 앞으로 나올 때 다시 읽기 (1.1.9 · 이슈 101) — 홈의 긴 식에서 떼어 둔다(형식 맞추기 시간).
private struct SharedDraftDialogs: ViewModifier {
    @Binding var discarding: SharedDraft?
    let scenePhase: ScenePhase
    let onChange: () -> Void

    func body(content: Content) -> some View {
        content
            .confirmationDialog("이 초안을 버릴까요?",
                                isPresented: Binding(get: { discarding != nil }, set: { if !$0 { discarding = nil } }),
                                titleVisibility: .visible, presenting: discarding) { draft in
                Button("버리기", role: .destructive) {
                    SharedDraftStore.remove(draft)
                    discarding = nil
                    onChange()
                }
                Button("취소", role: .cancel) { discarding = nil }
            } message: { draft in
                Text(draft.headline)
            }
            // 공유 시트에서 돌아오면 바로 보이게 — 자료가 바뀌지 않아도.
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { onChange() }
            }
    }
}

/// 올해 모두 보기 창에 넘길 값 (이슈 168) — 열 때 읽은 기록을 창과 함께 묶는다.
struct YearRecordsSheet: Identifiable {
    let id = UUID()
    let year: Int
    let records: [Record]
}

/// 사람 추가 창 (이슈 170) — 명함 찍기로 열지.
struct AddPersonSheet: Identifiable {
    let id = UUID()
    let scan: Bool
}

/// 누구와의 기록인지 고르는 창 (이슈 170) — 고를 사람.
struct RecordPickSheet: Identifiable {
    let id = UUID()
    let people: [Person]
}

/// 기록 쓰기 창 (이슈 170) — 함께한 사람 · 공유 초안의 글과 사진 · 저장 뒤 지울 초안.
struct RecordStart: Identifiable {
    let id = UUID()
    let person: Person
    let seed: RecordSeed?
    let share: SharedDraft?
}
