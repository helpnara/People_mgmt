import Core
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// 목록 위 설정 단추가 여는 길 (D-34). 목적지는 뿌리(`PeopleListView`) 한 곳에 둔다 (이슈 16).
struct SettingsRoute: Hashable {}

/// **설정** (FR-030 · D-34) — 백업 · 복원, 개인정보 안내, 앱 버전.
///
/// 백업은 파일 하나(.json, 명함 · 사람 사진 포함)를 만들어 파일 앱 · iCloud Drive 에 저장한다. 복원은 **앱이 비어 있을 때만**.
/// 만들기 · 읽기 · 복원은 모두 주 스레드 밖에서 한다 (`Backup`).
struct SettingsView: View {
    @Environment(\.modelContext) private var context

    @State private var working: String?
    @State private var exportDocument: BackupDocument?
    @State private var exportName = Backup.fileName()
    @State private var showingExporter = false
    @State private var showingImporter = false
    /// 파일 내보내기 · 가져오기는 하나씩만 건다 — 같은 화면에 둘을 걸면 SwiftUI 가 하나만 띄운다. 무엇을 하는지는 이것으로.
    @State private var fileKind: FileKind = .backup
    /// vCard 가져오기 미리보기 (D-41).
    @State private var importItems: [VCardTransfer.Item]?
    @State private var pendingRestore: BackupFile?
    @State private var message: (title: String, body: String)?
    /// 전체 데이터 삭제 (할 일 54) — 첫 확인 창에 쓸 수. 있으면 첫 확인 창이 뜬다.
    @State private var wipeCounts: DataWipe.Counts?
    /// 두 번째 확인 — 삭제 를 직접 적는다.
    @State private var confirmingWipeText = false
    @State private var wipeText = ""
    /// 모임 짝짓기 문턱 (D-39). 기본 0.3.
    @AppStorage(GroupMatchSetting.key) private var groupMatch: GroupMatchSetting = .standard
    // 알림 (D-40) — 모두 기본은 꺼짐, 시각은 오전 9시.
    @AppStorage(ReminderSettings.birthdaysKey) private var remindBirthdays = false
    @AppStorage(ReminderSettings.specialDaysKey) private var remindSpecialDays = false
    @AppStorage(ReminderSettings.anniversariesKey) private var remindAnniversaries = false
    @AppStorage(ReminderSettings.cadenceKey) private var remindCadence = false
    @AppStorage(ReminderSettings.followUpKey) private var remindFollowUp = false
    /// 약속 당일 (1.1.8 · 이슈 89 · FR-064).
    @AppStorage(ReminderSettings.plannedDayKey) private var remindPlannedDay = false
    /// 달마다 돌아보기 (1.1.9 · 이슈 99 · FR-074).
    @AppStorage(ReminderSettings.monthlyKey) private var remindMonthly = false
    /// 마지막으로 백업 파일을 저장한 때 (1.1.8 · 이슈 92 · FR-067) — 이 기기에만. 0 이면 아직 없음.
    @AppStorage(BackupReminder.lastSavedKey) private var lastBackupSaved: Double = 0
    @AppStorage(ReminderSettings.hourKey) private var remindHour = ReminderSettings.defaultHour
    @AppStorage(ReminderSettings.minuteKey) private var remindMinute = 0
    /// iCloud 동기화 (D-42 — 기본 켬). 바꾸면 앱을 다시 열 때 적용된다.
    @AppStorage(CloudSync.enabledKey) private var syncWanted = true
    /// 앱 잠금 (FR-029 · D-51 — 기본 꺼짐).
    @AppStorage(AppLock.enabledKey) private var lockEnabled = false
    /// 기록 저장 뒤 아는 사이 묻기 (이슈 162 · D-91) — 기본 켬.
    @AppStorage(TieQuestion.key) private var askTies = true
    /// 이 기기의 확인 방법 이름 — 화면을 열 때 한 번.
    @State private var lockMethod = AppLock.methodName()
    /// CI 스크린샷 — 태그 관리 · 상세 화면 칸 · 관계 유형 선택지를 연다 (`-openTags` · `-openDetailLayout` · `-openChoices`).
    /// 처음부터 켜 두지 않고 설정이 다 밀려 들어온 뒤에 켠다 — 설정을 밀어 넣는 중에 한 칸 더 밀면 가끔 스택이 통째로
    /// 홈으로 되돌아갔다(이슈 125 · CI 46-choices 가 네 번 중 세 번 홈).
    @State private var openTagsOnLaunch = false
    @State private var openDetailLayoutOnLaunch = false
    @State private var openChoicesOnLaunch = false
    @State private var openCardTestOnLaunch = false
    /// 위 셋을 한 번만 — 돌아와서 설정이 다시 나타날 때 또 밀지 않게.
    @State private var openedOnLaunch = false
    private let syncMonitor = CloudSyncMonitor.shared

    var body: some View {
        List {
            syncSection

            Section {
                Button {
                    makeBackup()
                } label: {
                    Label("백업 파일 만들기", systemImage: "square.and.arrow.up")
                        .mutedWhenDisabled()
                }
                .disabled(working != nil)
                // 백업 챙김 (1.1.8 · 이슈 92 · FR-067) — 마지막 백업 때. 동기화를 끈 채 오래되면 한 줄 안내.
                backupStatus
            } header: {
                Text("백업")
            } footer: {
                FootnoteText("사람(기념일 · 기억할 것 · 다음에 이야기할 것 포함) · 기록 · 아는 사이 · 명함 · 사람 사진 · 기록 사진 · 내가 고친 선택지를 파일 하나(.json)로 만듭니다. 파일 앱이나 iCloud Drive 에 저장해 두면 기기를 바꾸거나 앱을 다시 설치해도 되살릴 수 있습니다. 이 파일에는 인연의 기록이 그대로 들어 있으니 믿을 수 있는 곳에만 두세요.")
            }

            Section {
                Button {
                    fileKind = .backup
                    showingImporter = true
                } label: {
                    Label("백업에서 복원", systemImage: "square.and.arrow.down")
                        .mutedWhenDisabled()
                }
                // 동기화 중에는 복원하지 않는다 (D-44).
                .disabled(working != nil || CloudSync.isActive)
            } header: {
                Text("복원")
            } footer: {
                FootnoteText(CloudSync.isActive
                     ? "iCloud 동기화가 켜져 있으면 복원하지 않습니다 — 복원한 사람과 iCloud 의 사람이 둘씩 생길 수 있습니다. 위에서 동기화를 끄고 앱을 다시 연 뒤 복원하세요."
                     : "앱에 사람이나 기록이 하나도 없을 때만 복원합니다 — 지금 자료와 섞이지 않게. 새 기기나 다시 설치한 뒤에 쓰세요.")
            }

            if let working {
                Section {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text(working).font(.scaled(15)).foregroundStyle(Color.muted)
                    }
                }
            }

            Section {
                Button {
                    exportVCard()
                } label: {
                    Label("vCard 파일로 내보내기", systemImage: "person.text.rectangle")
                        .mutedWhenDisabled()
                }
                .disabled(working != nil)
                Button {
                    fileKind = .vcard
                    showingImporter = true
                } label: {
                    Label("vCard 파일 가져오기", systemImage: "person.badge.plus")
                        .mutedWhenDisabled()
                }
                .disabled(working != nil)
            } header: {
                Text("연락처 파일 (vCard)")
            } footer: {
                FootnoteText("내보내기는 나를 뺀 사람의 이름 · 별명 · 소속 · 직무 · 연락 수단 · 생일 · 기념일을 .vcf 파일 하나로 만듭니다. 기록 · 첫 인연 · 태그 · 명함 · 사진은 들어가지 않습니다 — 그것은 백업 파일이 맡습니다. 가져오기는 넣기 전에 새 사람 · 같은 사람 후보 · 이미 있는 사람을 나눠 보여 주고, 고른 사람만 넣습니다.")
            }

            lockSection

            // 관계 유형 · 알게 된 경로 선택지 (FR-035 · 9판 · D-66).
            Section {
                ForEach(ChoiceKind.allCases, id: \.self) { kind in
                    NavigationLink {
                        ChoiceEditorView(kind: kind)
                    } label: {
                        Label("\(kind.title) 선택지", systemImage: kind == .relationshipType ? "person.2" : "signpost.right")
                    }
                }
            } header: {
                Text("선택지")
            } footer: {
                Text("사람 수정 화면의 칩을 더하고, 차례를 바꾸고, 숨깁니다. 내 iCloud 로 아이폰 · 아이패드에 함께 적용됩니다.")
            }

            Section {
                NavigationLink {
                    TagManagerView()
                } label: {
                    Label("태그 관리", systemImage: "number")
                }
            } header: {
                Text("태그")
            } footer: {
                Text("태그 이름을 바꾸거나 두 태그를 하나로 합칩니다. 사람과 기록에 붙은 태그가 함께 바뀝니다.")
            }

            // 기록 저장 뒤 아는 사이 묻기 (이슈 162 · D-91).
            Section {
                Toggle("저장할 때 아는 사이 묻기", isOn: $askTies)
            } header: {
                Text("기록")
            } footer: {
                FootnoteText("함께한 사람 가운데 아직 서로 아는 사이가 아닌 쌍이 있으면 기록을 저장한 뒤 넣을지 묻습니다. 꺼도 아는 사이 후보에서 넣을 수 있습니다.")
            }

            // 사람 상세의 칸 차례 · 보이기 (D-56).
            Section {
                NavigationLink {
                    DetailLayoutView()
                } label: {
                    Label("상세 화면 칸", systemImage: "rectangle.stack")
                }
                // 기록 틀 (12판 · 이슈 95 · FR-070).
                NavigationLink {
                    TemplateManagerView()
                } label: {
                    Label("기록 틀", systemImage: "square.on.square")
                }
            } header: {
                Text("보기")
            } footer: {
                Text("상세 화면 칸은 사람을 누르면 나오는 화면의 칸 차례를 바꾸고 숨깁니다(이 기기에만). 기록 틀은 자주 쓰는 기록 모양의 이름을 바꾸거나 뺍니다.")
            }

            Section {
                Toggle("생일 당일", isOn: $remindBirthdays)
                Toggle("기념일 당일", isOn: $remindSpecialDays)
                Toggle("알게 된 지 n주년", isOn: $remindAnniversaries)
                Toggle("연락 주기 (고른 사람만)", isOn: $remindCadence)
                Toggle("약속 당일", isOn: $remindPlannedDay)
                    .accessibilityIdentifier("plannedDayToggle")
                Toggle("만난 뒤 결과 적기", isOn: $remindFollowUp)
                Toggle("달마다 돌아보기", isOn: $remindMonthly)
                    .accessibilityIdentifier("monthlyToggle")
                if anyReminderOn {
                    DatePicker("알림 시각", selection: reminderTime, displayedComponents: .hourAndMinute)
                }
            } header: {
                Text("알림")
            } footer: {
                FootnoteText("기본은 모두 꺼져 있습니다. 생일은 생일을 적은 사람(사람 수정에서 그 사람만 끌 수 있습니다), 기념일은 사람 수정의 기념일 가운데 알림을 켠 것, n주년은 처음 만난 날을 적은 사람, 연락 주기는 사람 수정에서 주기를 고른 사람만 그날 알립니다. 약속 당일은 미리 적어 둔 약속의 그날 이 시각에(약속 시각이 이보다 이르면 한 시간 전에) 알립니다. 만난 뒤 결과 적기는 미리 적어 둔 예정의 다음 날, 아직 결과를 적지 않았으면 알립니다. 달마다 돌아보기는 매달 1일 이 시각에 지난달 남긴 기록 수와 함께한 사람 수를 알립니다. 밀린 알림을 쌓지 않고 앱 아이콘에 숫자를 달지 않습니다. 알림은 이 기기 안에서만 만들어집니다.")
            }
            .onChange(of: remindBirthdays) { _, on in reminderChanged(turnedOn: on) }
            .onChange(of: remindSpecialDays) { _, on in reminderChanged(turnedOn: on) }
            .onChange(of: remindAnniversaries) { _, on in reminderChanged(turnedOn: on) }
            .onChange(of: remindCadence) { _, on in reminderChanged(turnedOn: on) }
            .onChange(of: remindPlannedDay) { _, on in reminderChanged(turnedOn: on) }
            .onChange(of: remindFollowUp) { _, on in reminderChanged(turnedOn: on) }
            .onChange(of: remindMonthly) { _, on in reminderChanged(turnedOn: on) }
            .onChange(of: remindHour) { _, _ in refreshReminders() }
            .onChange(of: remindMinute) { _, _ in refreshReminders() }

            Section {
                Picker(selection: $groupMatch) {
                    ForEach(GroupMatchSetting.allCases) { option in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(option.title)
                                .font(.scaled(16))
                                .foregroundStyle(Color.ink)
                            Text(option.detail)
                                .font(.scaled(13))
                                .foregroundStyle(Color.muted)
                        }
                        .tag(option)
                    }
                } label: {
                    Text("같은 모임으로 볼 겹침")
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("모임의 변화")
            } footer: {
                FootnoteText("해마다 모임을 다시 찾고, 전 해 모임과 사람이 얼마나 겹치는지로 같은 모임인지 가립니다. 작은 쪽 모임의 절반 이상이 겹치면 이 설정과 상관없이 같은 모임입니다. 같은 모임이면 그대로 · 사람이 늘었습니다 · 사람이 줄었습니다로, 다른 모임이면 새로 생긴 모임과 최근 기록 없음 두 줄로 보입니다. 내 인맥 → 돌아보기 → 모임의 변화와 관계도 시점 막대의 설명에 반영되고, 내 인맥을 다시 열 때 바뀝니다.")
            }

            Section {
                Label(CloudSync.isActive
                      ? "자료는 이 기기와 내 iCloud 의 비공개 영역에 저장됩니다. 앱은 자기 서버로 아무것도 보내지 않고, 개발자는 볼 수 없습니다."
                      : "자료는 이 기기에만 저장됩니다. 앱은 인터넷으로 아무것도 보내지 않습니다.", systemImage: "lock")
                Label("기기의 iCloud 백업을 켜 두었다면 이 앱의 자료도 그 백업에 함께 들어갑니다.", systemImage: "icloud")
                Label("전화 · 메일 단추는 기기의 전화 · 메일 앱으로 넘겨 줄 뿐입니다.", systemImage: "phone")
                // 처리방침 · 도움말 (심사 지침 5.1.1 — 앱 안에도 처리방침 링크). 누르면 기기의 브라우저가 연다 — 앱이 통신하지 않는다.
                Link(destination: Self.privacyURL) {
                    Label("개인정보 처리방침", systemImage: "hand.raised")
                        .foregroundStyle(Color.accent)
                }
                .accessibilityHint("브라우저에서 엽니다")
                Link(destination: Self.supportURL) {
                    Label("도움말 · 문의", systemImage: "questionmark.circle")
                        .foregroundStyle(Color.accent)
                }
                .accessibilityHint("브라우저에서 엽니다")
            } header: {
                Text("개인정보")
            }
            .font(.scaled(14))
            .foregroundStyle(Color.bodyText)

            // 견본 둘러보기(D-55) 중에는 두지 않는다 — 견본은 끝내면 사라진다.
            if !DemoMode.shared.isActive {
                wipeSection
            }

            // **실험** (이슈 127 · D-84) — 명함 읽기 시험. 아무것도 저장하지 않는다(느린 부자의 캡처 읽기 시험과 같은 자리).
            Section {
                NavigationLink {
                    CardReadingTestView()
                } label: {
                    Label("명함 읽기 시험", systemImage: "text.viewfinder")
                }
            } header: {
                Text("실험")
            } footer: {
                Text("명함 사진을 이 기기 안에서 읽어 보기만 합니다. 저장하지 않습니다.")
            }

            Section {
                LabeledContent("버전", value: Self.version)
            } header: {
                Text("앱")
            }
        }
        .listStyle(.insetGrouped)
        // 칸 사이를 넉넉히 — 위 칸의 설명 바로 아래에 다음 머리글이 붙어 보였다 (1.1.12 · 이슈 113).
        .listSectionSpacing(.custom(28))
        .scrollContentBackground(.hidden)
        .background(Color.ground)
        .navigationTitle("설정")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $openTagsOnLaunch) {
            TagManagerView()
        }
        .navigationDestination(isPresented: $openDetailLayoutOnLaunch) {
            DetailLayoutView()
        }
        .navigationDestination(isPresented: $openChoicesOnLaunch) {
            ChoiceEditorView(kind: .relationshipType)
        }
        .navigationDestination(isPresented: $openCardTestOnLaunch) {
            CardReadingTestView()
        }
        .task {
            // CI 스크린샷 — 설정이 자리 잡은 뒤에 한 칸 더 (이슈 125).
            let arguments = LaunchArguments.current
            guard !openedOnLaunch,
                  arguments.openTags || arguments.openDetailLayout || arguments.openChoices || arguments.openCardTest else { return }
            openedOnLaunch = true
            // 미는 움직임(0.35초 안팎)이 끝날 만큼만 — 길면 느린 러너에서 7초 안에 못 연다(CI 186 의 32-tags).
            try? await Task.sleep(for: .milliseconds(500))
            openTagsOnLaunch = arguments.openTags
            openDetailLayoutOnLaunch = arguments.openDetailLayout
            openChoicesOnLaunch = arguments.openChoices
            openCardTestOnLaunch = arguments.openCardTest
        }
        // 모든 자료 지우기의 확인 창 둘은 화면 전체에 단다 (이슈 126) — 맨 아래 줄에 달면, 그 줄이 아직 그려지지 않았을 때
        // (목록은 보이는 줄만 만든다) 창이 뜨지 않았다. CI 스크린샷 `40-wipe-confirm` 이 여섯 판 내내 설정 화면만 찍힌 까닭.
        .confirmationDialog("모든 자료를 지울까요?",
                            isPresented: Binding(get: { wipeCounts != nil }, set: { if !$0 { wipeCounts = nil } }),
                            titleVisibility: .visible, presenting: wipeCounts) { _ in
            Button("먼저 백업 파일 만들기") {
                wipeCounts = nil
                makeBackup()
            }
            Button("백업 없이 다음으로") {
                wipeCounts = nil
                // 첫 창이 내려간 뒤에 둘째 창을 띄운다 — 내려가는 중에 띄우면 묻힌다.
                Task {
                    try? await Task.sleep(for: .milliseconds(500))
                    confirmingWipeText = true
                }
            }
            Button("취소", role: .cancel) { wipeCounts = nil }
        } message: { counts in
            Text(wipeMessage(counts))
        }
        .alert("정말 모두 지울까요?", isPresented: $confirmingWipeText) {
            TextField("삭제", text: $wipeText)
            Button("모두 지우기", role: .destructive) { wipeIfConfirmed() }
            Button("취소", role: .cancel) { wipeText = "" }
        } message: {
            Text("되돌릴 수 없습니다. 확인하려면 칸에 삭제 라고 적으세요.")
        }
        .task {
            // CI 스크린샷 — 모든 자료 지우기의 첫 확인 창 (`-confirmWipe`).
            guard LaunchArguments.current.confirmWipe else { return }
            try? await Task.sleep(for: .milliseconds(600))
            let counts = DataWipe.counts(in: context)
            if !counts.isEmpty { wipeCounts = counts }
        }
        .fileExporter(isPresented: $showingExporter, document: exportDocument,
                      contentType: fileKind == .vcard ? .vCard : .json, defaultFilename: exportName) { result in
            switch result {
            case .failure(let error):
                message = (fileKind == .vcard ? "vCard 파일을 저장하지 못했습니다" : "백업 파일을 저장하지 못했습니다",
                           error.localizedDescription)
            case .success:
                if fileKind == .backup { lastBackupSaved = Date().timeIntervalSince1970 }
            }
            exportDocument = nil
        }
        .fileImporter(isPresented: $showingImporter, allowedContentTypes: fileKind == .vcard ? [.vCard] : [.json]) { result in
            switch result {
            case .success(let url):
                if fileKind == .vcard { readVCard(url) } else { readBackup(url) }
            case .failure(let error): message = ("파일을 열지 못했습니다", error.localizedDescription)
            }
        }
        .sheet(isPresented: Binding(get: { importItems != nil }, set: { if !$0 { importItems = nil } })) {
            VCardImportView(items: importItems ?? []) { added in
                importItems = nil
                // 시트가 내려간 뒤에 알린다 — 내려가는 중에 띄우면 알림이 묻힌다.
                Task {
                    try? await Task.sleep(for: .milliseconds(600))
                    message = ("가져왔습니다", "사람 \(added)명을 넣었습니다.")
                }
            }
        }
        .confirmationDialog("복원", isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }),
                            titleVisibility: .hidden, presenting: pendingRestore) { file in
            Button("복원") { restore(file) }
            Button("취소", role: .cancel) { pendingRestore = nil }
        } message: { file in
            let summary = Backup.summary(of: file)
            Text("\(file.exportedAt.formatted(date: .long, time: .shortened))에 만든 백업입니다. 사람 \(summary.people)명 · 기록 \(summary.records)건 · 아는 사이 \(summary.ties)줄 · 명함 \(summary.cards)장 · 사람 사진 \(summary.photos)장 · 기록 사진 \(summary.recordPhotos)장을 복원할까요?")
        }
        .alert(message?.title ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("닫기", role: .cancel) {}
        } message: {
            Text(message?.body ?? "")
        }
    }

    /// 시 · 분 두 칸을 시각 고르기 하나로.
    private var reminderTime: Binding<Date> {
        Binding(get: {
            Calendar.current.date(bySettingHour: remindHour, minute: remindMinute, second: 0, of: Date()) ?? Date()
        }, set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            remindHour = parts.hour ?? ReminderSettings.defaultHour
            remindMinute = parts.minute ?? 0
        })
    }

    private var anyReminderOn: Bool {
        remindBirthdays || remindSpecialDays || remindAnniversaries || remindCadence || remindPlannedDay || remindFollowUp || remindMonthly
    }

    /// 알림을 켜면 그때 한 번 허락을 묻는다. 거절돼 있으면 되돌리고 설정 앱으로 안내한다.
    private func reminderChanged(turnedOn: Bool) {
        guard turnedOn else {
            refreshReminders()
            return
        }
        Task {
            if await ReminderScheduler.requestPermission() {
                refreshReminders()
            } else {
                remindBirthdays = false
                remindSpecialDays = false
                remindAnniversaries = false
                remindCadence = false
                remindFollowUp = false
                remindPlannedDay = false
                remindMonthly = false
                message = ("알림이 꺼져 있습니다", "기기의 설정 앱 → 알림 → 느린 인연에서 알림을 허용한 뒤 다시 켜 주세요.")
            }
        }
    }

    /// 토글 · 설명에 쓰는 이름 — 확인 방법을 모르면 Face ID 로 적는다(토글은 꺼져 있다).
    private var lockName: String { lockMethod ?? "Face ID" }

    private var lockSection: some View {
        Section {
            Toggle(isOn: Binding(get: { lockEnabled }, set: { setLock($0) })) {
                Text("\(lockName)로 잠그기")
            }
            .disabled(lockMethod == nil && !lockEnabled)
        } header: {
            Text("앱 잠금")
        } footer: {
            Text(lockMethod == nil
                 ? "이 기기에 암호가 설정되어 있지 않아 앱 잠금을 켤 수 없습니다. 기기의 설정 앱에서 암호를 먼저 설정하세요."
                 : "켜 두면 앱을 열 때와 다른 앱에 갔다 돌아올 때 \(lockName)로 확인합니다. 기본은 꺼져 있습니다. 확인은 기기가 하고, 앱은 얼굴 · 지문 정보를 받지 않습니다. 켜 두는 동안 홈 화면 · 잠금 화면 위젯에는 약속 · 생일 · 기념일의 건수만 보입니다.")
        }
        // 위젯은 늘 이름을 보이고, 앱 잠금이면 건수만 (1.1.10 · 이슈 106 · D-79) — 잠금을 바꾸면 위젯도 새로.
        .onChange(of: lockEnabled) { _, _ in refreshWidget() }
    }

    private func refreshWidget() {
        let container = context.container
        Task {
            await WidgetBridge.refresh(container: container)
            // 잠금을 켜면 단축어의 사람 목록도 지운다 (1.1.18 · 이슈 155).
            await ShortcutPeopleIndex.refresh(container: container)
        }
    }

    /// 켤 때는 한 번 확인해 본다 — 확인이 되는 기기에서만 켜진다.
    private func setLock(_ wanted: Bool) {
        guard wanted else {
            lockEnabled = false
            return
        }
        Task {
            if await AppLock.authenticate(reason: "앱 잠금을 켭니다") {
                lockEnabled = true
            }
        }
    }

    private func refreshReminders() {
        let container = context.container
        Task { await ReminderScheduler.refresh(container: container) }
    }

    static let privacyURL = URL(string: "https://helpnara.github.io/People_mgmt/privacy/")!
    static let supportURL = URL(string: "https://helpnara.github.io/People_mgmt/support/")!

    // MARK: - 전체 데이터 삭제 (할 일 54 · 2026-10-30 사용자)

    /// 확인 두 번 — 첫 창은 지울 수와 백업 권하기, 둘째 창은 삭제 를 직접 적기 (요구사항 7절).
    private var wipeSection: some View {
        Section {
            Button {
                let counts = DataWipe.counts(in: context)
                if counts.isEmpty {
                    message = ("지울 자료가 없습니다", "사람 · 기록 · 아는 사이가 하나도 없습니다.")
                } else {
                    wipeCounts = counts
                }
            } label: {
                Label("모든 자료 지우기", systemImage: "trash")
                    .mutedWhenDisabled()
                    .foregroundStyle(Color.danger)
            }
            .disabled(working != nil)
        } header: {
            Text("자료 지우기")
        } footer: {
            Text(CloudSync.isActive
                 ? "사람 · 기록 · 아는 사이 · 명함 · 사람 사진 · 기록 사진을 모두 지웁니다. iCloud 동기화가 켜져 있어 같은 Apple 계정의 다른 기기와 iCloud 에서도 지워집니다. 앱 잠금 · 알림 · 보기 · 선택지 같은 설정은 그대로 둡니다."
                 : "사람 · 기록 · 아는 사이 · 명함 · 사람 사진 · 기록 사진을 모두 지웁니다. 앱 잠금 · 알림 · 보기 · 선택지 같은 설정은 그대로 둡니다.")
        }
    }

    private func wipeMessage(_ counts: DataWipe.Counts) -> String {
        var text = "사람 \(counts.people)명 · 기록 \(counts.records)건 · 아는 사이 \(counts.ties)줄과 명함 · 사람 사진을 모두 지웁니다. 지운 뒤에는 되돌릴 수 없습니다."
        if CloudSync.isActive {
            text += " iCloud 동기화가 켜져 있어 같은 Apple 계정의 다른 기기와 iCloud 에서도 지워집니다."
        }
        return text + " 지우기 전에 백업 파일을 만들어 두기를 권합니다."
    }

    private func wipeIfConfirmed() {
        let typed = wipeText.trimmingCharacters(in: .whitespacesAndNewlines)
        wipeText = ""
        guard typed == "삭제" else {
            Task {
                try? await Task.sleep(for: .milliseconds(500))
                message = ("지우지 않았습니다", "적은 글자가 삭제 와 달라 아무것도 지우지 않았습니다.")
            }
            return
        }
        working = "모든 자료를 지우는 중…"
        // 되돌리기 띠가 지운 객체를 붙잡고 있지 않게 먼저 끝낸다.
        DeletionUndo.shared.finish()
        let container = context.container
        Task {
            do {
                let done = try await BackgroundGrace.run("wipe") { try await DataWipe.wipe(container: container) }
                // 지운 사람의 생일 · n주년 · 연락 주기 알림을 거둔다 — 사람이 없으니 다시 걸면 빈다.
                await ReminderScheduler.refresh(container: container)
                working = nil
                message = ("모두 지웠습니다", "사람 \(done.people)명 · 기록 \(done.records)건 · 아는 사이 \(done.ties)줄을 지웠습니다.")
            } catch {
                working = nil
                message = ("지우지 못했습니다", "아무것도 지우지 않았습니다. \(error.localizedDescription)")
            }
        }
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (빌드 \(build))"
    }

    /// **iCloud 동기화** (D-42). 켜고 끄기와 마지막으로 주고받은 때. 동기화를 쓸 수 없는 판에서는 안내만.
    @ViewBuilder
    private var syncSection: some View {
        Section {
            if CloudSync.mainStoreSyncAvailable {
                Toggle("iCloud 동기화", isOn: $syncWanted)
                if syncWanted != CloudSync.isActive {
                    Label("앱을 완전히 닫았다가 다시 열면 적용됩니다.", systemImage: "arrow.clockwise")
                        .font(.scaled(14))
                        .foregroundStyle(Color.accent)
                }
                if CloudSync.isActive {
                    LabeledContent("마지막 동기화") {
                        Text(syncStatus)
                            .foregroundStyle(syncMonitor.lastError == nil ? Color.muted : Color.danger)
                    }
                    // 방향별 (이슈 43) — 이 기기의 변경이 올라갔는지, 다른 기기의 변경을 받았는지 따로.
                    LabeledContent("올림 (이 기기 → iCloud)") {
                        Text(directionText(syncMonitor.lastUpload, failed: syncMonitor.uploadError != nil))
                            .foregroundStyle(syncMonitor.uploadError == nil ? Color.muted : Color.danger)
                    }
                    LabeledContent("받음 (iCloud → 이 기기)") {
                        Text(directionText(syncMonitor.lastDownload, failed: syncMonitor.downloadError != nil))
                            .foregroundStyle(syncMonitor.downloadError == nil ? Color.muted : Color.danger)
                    }
                    if let failure = syncMonitor.uploadError ?? syncMonitor.downloadError ?? syncMonitor.lastError {
                        Text(failure)
                            .font(.scaled(13))
                            .foregroundStyle(Color.muted)
                    }
                }
            } else {
                Text("다음 판에서 켜집니다.")
                    .foregroundStyle(Color.muted)
            }
        } header: {
            Text("iCloud 동기화")
        } footer: {
            FootnoteText(CloudSync.mainStoreSyncAvailable
                 ? "같은 Apple 계정으로 로그인한 아이폰 · 아이패드가 같은 사람 · 기록을 봅니다. 자료는 내 iCloud 의 비공개 영역에 저장되고 개발자는 볼 수 없습니다. 끄면 이 기기 안에만 둡니다."
                 : "같은 Apple 계정의 아이폰 · 아이패드가 같은 사람 · 기록을 보게 하는 기능입니다. 지금은 이 기기 안에만 저장합니다.")
        }
    }

    private func directionText(_ date: Date?, failed: Bool) -> String {
        if failed { return "실패" }
        return date?.formatted(date: .abbreviated, time: .shortened) ?? "아직 없음"
    }

    private var syncStatus: String {
        if syncMonitor.isWorking { return "주고받는 중…" }
        if syncMonitor.lastError != nil { return "실패" }
        guard let last = syncMonitor.lastSuccess else { return "아직 없음" }
        return last.formatted(date: .abbreviated, time: .shortened)
    }

    enum FileKind {
        case backup, vcard
    }

    private func exportVCard() {
        working = "vCard 파일을 만드는 중…"
        let container = context.container
        Task {
            let made = await VCardTransfer.export(container: container)
            working = nil
            guard made.count > 0 else {
                message = ("내보낼 사람이 없습니다", "사람을 적은 뒤 다시 시도해 주세요.")
                return
            }
            fileKind = .vcard
            exportName = VCardTransfer.fileName()
            exportDocument = BackupDocument(data: made.data)
            showingExporter = true
        }
    }

    private func readVCard(_ url: URL) {
        working = "vCard 파일을 읽는 중…"
        let container = context.container
        Task {
            do {
                let items = try await VCardTransfer.preview(url: url, container: container)
                working = nil
                if items.isEmpty {
                    message = ("가져올 사람이 없습니다", "이 파일에서 이름이 있는 연락처를 찾지 못했습니다.")
                } else {
                    importItems = items
                }
            } catch {
                working = nil
                message = ("파일을 열지 못했습니다", error.localizedDescription)
            }
        }
    }

    /// 마지막 백업 줄 — `마지막 백업 3일 전` · 아직 없음. 동기화를 끈 채 30일 넘었으면 강조 글씨로 권한다.
    @ViewBuilder
    private var backupStatus: some View {
        let status = BackupReminder.status(lastSaved: lastBackupSaved, syncOn: CloudSync.isActive)
        Label(status.text, systemImage: status.urges ? "exclamationmark.circle" : "clock.arrow.circlepath")
            .font(.scaled(14, weight: status.urges ? .semibold : .regular))
            .foregroundStyle(status.urges ? Color.accent : Color.muted)
            .accessibilityIdentifier("backupStatus")
    }

    private func makeBackup() {
        working = "백업 파일을 만드는 중…"
        let container = context.container
        Task {
            do {
                let made = try await Backup.export(container: container)
                fileKind = .backup
                exportName = Backup.fileName()
                exportDocument = BackupDocument(data: made.data)
                working = nil
                showingExporter = true
            } catch {
                working = nil
                message = ("백업 파일을 만들지 못했습니다", error.localizedDescription)
            }
        }
    }

    private func readBackup(_ url: URL) {
        working = "백업 파일을 읽는 중…"
        Task {
            do {
                let file = try await Task.detached(priority: .userInitiated) { () throws -> BackupFile in
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    return try Backup.decode(Data(contentsOf: url))
                }.value
                working = nil
                pendingRestore = file
            } catch {
                working = nil
                message = ("복원하지 못했습니다", error.localizedDescription)
            }
        }
    }

    private func restore(_ file: BackupFile) {
        pendingRestore = nil
        working = "복원하는 중…"
        let container = context.container
        Task {
            do {
                let summary = try await BackgroundGrace.run("restore") { try await Backup.restore(file, container: container) }
                working = nil
                message = ("복원했습니다", "사람 \(summary.people)명 · 기록 \(summary.records)건 · 아는 사이 \(summary.ties)줄 · 명함 \(summary.cards)장 · 사람 사진 \(summary.photos)장 · 기록 사진 \(summary.recordPhotos)장을 되살렸습니다.")
            } catch {
                working = nil
                message = ("복원하지 못했습니다", error.localizedDescription)
            }
        }
    }
}
