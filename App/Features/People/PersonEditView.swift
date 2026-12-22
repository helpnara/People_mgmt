import Core
import PhotosUI
import SwiftData
import SwiftUI
import UIKit

/// 사람 추가 · 수정 (요구사항 4.2.2). 모달 시트. 취소 시 변경 사항이 있으면 버릴지 묻는다 (FR-022).
///
/// 채우는 길이 셋이다: 손으로 · **연락처에서 가져오기**(FR-015) · **명함**(FR-050, 촬영 또는 사진첩 → 글자 읽기 → 제안).
/// 추가할 때는 **저장하고 다음 사람**(FR-051)으로 시트를 닫지 않고 이어서 등록한다 — 하루 10명 입력이 전제다.
struct PersonEditView: View {
    enum Mode {
        case create
        /// **나** 를 처음 적는다 (이슈 12). 관계 유형 · 알게 된 경로 · 첫 인연 · 이어서 등록은 없다.
        case createMe
        case edit(Person)
    }

    let mode: Mode
    let onSaved: (Person) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    /// 나는 빠진다 — 기록의 참여자 · 소개자가 되지 않는다 (이슈 12).
    @Query(filter: #Predicate<Person> { $0.isMe == false }) private var everyone: [Person]

    @State private var draft: PersonDraft
    @State private var original: PersonDraft
    @State private var confirmingDiscard = false
    @State private var saveError: String?
    /// 소속 · 직무를 바꿔 저장할 때 예전 소속을 이력으로 남길지 묻는 창 (15판 · 이슈 182).
    @State private var careerPrompt: CareerPromptItem?
    @FocusState private var nameFocused: Bool

    // 명함
    @State private var cardItem: PhotosPickerItem?
    /// 사진첩 고르기 창. **양식(Form) 줄 안에 `PhotosPicker` 뷰를 두지 않는다** — 단추는 이 값만 켜고,
    /// 창은 시트 바깥쪽의 `.photosPicker` 수식어가 띄운다 (느린 여백과 같은 길 · 이슈 10).
    @State private var pickingCardPhoto = false
    @State private var readingCard = false
    @State private var cardReading: CardReadingResult?
    @State private var viewingCard = false

    // 이어서 등록
    @State private var savedInRow: [String] = []
    @State private var appliedArguments = false

    /// 관계 유형 · 알게 된 경로 선택지 — 기본값 + 직접 입력해 쓴 값 (이슈 13).
    /// **본문에서 세지 않는다** — 화면을 열 때와 이어서 등록할 때 한 번 센다 (CLAUDE.md · 이슈 10).
    @State private var relationshipChoices = RelationshipPresets.relationshipTypes
    @State private var metThroughChoices = RelationshipPresets.metThroughOptions

    /// 소개자 · 아는 사람 후보(자기 자신은 뺀다, 이름 순)와 같은 이름 찾기 사전.
    /// **본문에서 사람 전원을 훑지 않는다** (전수조사 이슈 18) — 빌드 11 까지는 글자를 칠 때마다 전원을 거르고
    /// 두 번 정렬하고 이름 열쇠를 다시 셌다. 사람 수가 바뀔 때만 다시 만들고, 같은 이름은 이름이 바뀔 때만 찾는다.
    @State private var candidates: [Person] = []
    @State private var nameIndex: [String: [Person]] = [:]
    @State private var duplicates: [Person] = []
    /// 번호 · 메일이 같은 사람 (이슈 164 ④) — 이름이 달라도 같은 사람일 수 있다. 안내만 한다.
    @State private var contactIndex: [String: [Person]] = [:]
    @State private var contactTwins: [Person] = []
    /// 태그 칸에 치던 글자 — 저장할 때 태그로 넣는다 (이슈 19).
    @State private var pendingTag = ""
    /// 태그 자동완성 (FR-026) — 화면이 열릴 때 주 스레드 밖에서 한 번 만든다.
    @State private var tagCatalog: TagCatalog?
    /// 명함 사진을 읽지 못했다 (이슈 19) — 말없이 넘어가지 않는다.
    @State private var cardFailed = false
    /// 명함 지우기 확인 (CLAUDE.md — 모든 삭제에 확인 · 전수조사 이슈 22).
    @State private var confirmingCardRemoval = false
    // 사람 사진 (FR-012). 사진첩 고르기 창은 명함과 **하나를 함께 쓴다** — 같은 화면에 `.photosPicker` 를 둘 걸면 하나만 뜬다.
    @State private var pickingForPhoto = false
    @State private var processingPhoto = false
    @State private var confirmingPhotoRemoval = false
    @State private var photoFailed = false
    /// 이름을 한 번이라도 쳤는가 — 쳤다가 지웠을 때만 `이름을 입력하세요` 를 보인다 (처음 열 때는 조르지 않는다 · 7.2).
    @State private var nameEverTyped = false
    /// 생일 · 태어난 해 말풍선 (빌드 39 · 이슈 60).
    @State private var pickingBirthday = false
    @State private var pickingBirthYear = false
    /// 빼기를 확인할 기념일 (모든 삭제에 확인 · CLAUDE.md).
    @State private var removingSpecialDay: DraftSpecialDay?

    /// 열자마자 명함 촬영을 띄운다 — 단축어 `명함 찍기` (빌드 16 · 조사 보고서 지금 6).
    private let startsScan: Bool

    init(mode: Mode, startsScan: Bool = false, onSaved: @escaping (Person) -> Void) {
        self.mode = mode
        self.startsScan = startsScan
        self.onSaved = onSaved
        let draft: PersonDraft
        switch mode {
        case .create, .createMe: draft = PersonDraft()
        case .edit(let person): draft = PersonDraft(person: person)
        }
        _draft = State(initialValue: draft)
        _original = State(initialValue: draft)
    }

    private var editingPerson: Person? {
        if case .edit(let person) = mode { return person }
        return nil
    }

    private var isCreate: Bool { editingPerson == nil }
    /// 나를 적는 중인가 — 새로 적든 고치든.
    private var isMe: Bool {
        if case .createMe = mode { return true }
        return editingPerson?.isMe ?? false
    }
    private var title: String {
        if isMe { return isCreate ? "내 정보" : "내 정보 수정" }
        return isCreate ? "사람 추가" : "사람 수정"
    }
    private var hasChanges: Bool { draft != original }
    private var store: PersonStore { PersonStore(context: context) }

    private var acquaintanceSummary: String {
        // 지운 사람은 읽지 않는다 — 다른 기기에서 지웠을 수 있다 (이슈 171).
        let live = draft.acquaintances.filter { !$0.isGone }
        let names = live.prefix(2).map(\.name)
        if live.isEmpty { return "고르지 않음" }
        let rest = live.count - names.count
        return names.joined(separator: ", ") + (rest > 0 ? " 외 \(rest)명" : "")
    }

    var body: some View {
        NavigationStack {
            Form {
                if !savedInRow.isEmpty { savedBanner }
                importSection
                nameSection
                if !isMe { keyNoteSection }
                photoSection
                Section("소속") {
                    TextField("회사 · 조직", text: $draft.organization)
                        .limited($draft.organization, to: Limits.organization)
                    TextField("직무 · 직책", text: $draft.role)
                        .limited($draft.role, to: Limits.role)
                }
                cardSection
                contactSection
                birthdaySection
                specialDaysSection
                if !isMe { relationshipSections }
                Section("태그") {
                    TagEditor(tags: $draft.tags, input: $pendingTag, catalog: tagCatalog)
                        .task {
                            guard tagCatalog == nil else { return }
                            tagCatalog = await TagCatalogBuilder.build(container: context.container)
                        }
                }
                if isCreate && !isMe {
                    Section {
                        Button(action: saveAndContinue) {
                            Label("저장하고 다음 사람 추가", systemImage: "person.badge.plus")
                                .mutedWhenDisabled()
                                .font(.scaled(16, weight: .semibold))
                        }
                        .disabled(!draft.canSave)
                    } footer: {
                        Text("시트를 닫지 않고 바로 다음 사람을 적습니다.")
                    }
                }
            }
            // 키보드가 가린 만큼 끝에 여백 — 키보드가 올라와도 마지막 칸까지 내려간다 (이슈 80).
            .keyboardScrollRoom()
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(savedInRow.isEmpty ? "취소" : "닫기") {
                        if hasChanges { confirmingDiscard = true } else { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장", action: save)
                        .disabled(!draft.canSave)
                }
            }
            .confirmationDialog("변경 사항을 버리시겠습니까?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                Button("버리기", role: .destructive) { dismiss() }
                Button("계속 편집", role: .cancel) {}
            }
            .confirmationDialog("사진을 지울까요?", isPresented: $confirmingPhotoRemoval, titleVisibility: .visible) {
                Button("사진 지우기", role: .destructive) { draft.photo = nil }
                Button("취소", role: .cancel) {}
            } message: {
                Text("저장해야 실제로 지워집니다. 취소하고 버리면 그대로 남습니다.")
            }
            // 기념일 빼기 확인 (10판) — 양식 줄 안이 아니라 화면에 붙인다(양식 줄 안의 메뉴가 뜨지 않던 이슈 72 교훈).
            .modifier(SpecialDayRemoval(removing: $removingSpecialDay, specialDays: $draft.specialDays))
            .confirmationDialog("명함 사진을 지울까요?", isPresented: $confirmingCardRemoval, titleVisibility: .visible) {
                Button("명함 지우기", role: .destructive) { draft.businessCard = nil }
                Button("취소", role: .cancel) {}
            } message: {
                Text("저장해야 실제로 지워집니다. 취소하고 버리면 그대로 남습니다.")
            }
            .alert("사진을 읽지 못했습니다", isPresented: $photoFailed) {
                Button("닫기", role: .cancel) {}
            } message: {
                Text("다른 사진으로 다시 시도해 주세요.")
            }
            .alert("명함 사진을 읽지 못했습니다", isPresented: $cardFailed) {
                Button("닫기", role: .cancel) {}
            } message: {
                Text("다른 사진으로 다시 시도해 주세요.")
            }
            .alert("저장하지 못했습니다", isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
                Button("다시 시도", action: save)
                Button("닫기", role: .cancel) {}
            } message: {
                Text("\(saveError ?? "") 기기 저장 공간이 부족하지 않은지 확인한 뒤 다시 시도해 주세요. 입력한 내용은 그대로 남아 있습니다.")
            }
            .sheet(item: $careerPrompt) { item in
                CareerPromptView(career: item.career, newTitle: item.newTitle) { career in
                    commitSave(career: career)
                }
            }
            .sheet(item: $cardReading) { reading in
                CardSuggestionView(suggestion: reading.suggestion, draft: $draft)
            }
            .fullScreenCover(isPresented: $viewingCard) {
                if let data = draft.businessCard { BusinessCardViewer(data: data) }
            }
            .photosPicker(isPresented: $pickingCardPhoto, selection: $cardItem, matching: .images)
            .onChange(of: cardItem) { _, item in
                guard let item else { return }
                cardItem = nil
                let forPhoto = pickingForPhoto
                pickingForPhoto = false
                Task {
                    guard let data = try? await item.loadTransferable(type: Data.self) else {
                        if forPhoto { photoFailed = true } else { cardFailed = true }
                        return
                    }
                    if forPhoto {
                        await ingestPhoto(data)
                    } else {
                        await ingestCard(data, alreadyStraight: false)
                    }
                }
            }
        }
        .interactiveDismissDisabled(hasChanges)
        .holdsLayout()
        .onAppear(perform: applyArgumentsOnce)
        .onAppear(perform: rebuildPeopleIndex)
        .onChange(of: everyone.count) { _, _ in rebuildPeopleIndex() }
        .onChange(of: draft.name) { _, name in
            if !name.isEmpty { nameEverTyped = true }
            refreshDuplicates()
            refreshContactTwins()
        }
        .onChange(of: "\(draft.mobilePhone)|\(draft.officePhone)|\(draft.email)") { _, _ in refreshContactTwins() }
    }

    // MARK: - 구역

    private var savedBanner: some View {
        Section {
            Label {
                Text("\(savedInRow.last ?? "") 저장됨 · 이번에 \(savedInRow.count)명")
                    .font(.scaled(15, weight: .medium))
                    .foregroundStyle(Color.accent)
            } icon: {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accent)
            }
        }
    }

    /// 관계 유형 · 알게 된 경로 · 첫 인연 — 나에게는 없다 (이슈 12).
    @ViewBuilder
    private var relationshipSections: some View {
        Section("관계 유형") {
            ChoiceChips(options: relationshipChoices,
                        selection: $draft.relationshipType,
                        maxLength: Limits.relationshipType)
        }
        Section("알게 된 경로") {
            ChoiceChips(options: metThroughChoices,
                        selection: $draft.metThrough,
                        maxLength: Limits.metThrough)
            if draft.metThrough == RelationshipPresets.introducedLabel {
                NavigationLink {
                    PersonPickerView(people: candidates, selection: $draft.introducedBy)
                } label: {
                    LabeledContent("소개한 사람", value: draft.introducedBy?.name ?? "선택 안 함")
                }
            }
        }
        Section {
            NavigationLink {
                PeopleMultiPickerView(people: candidates, selection: $draft.acquaintances, title: "아는 사람")
            } label: {
                LabeledContent("아는 사람", value: acquaintanceSummary)
            }
        } header: {
            Text("아는 사이")
        } footer: {
            Text("서로 아는 사람을 고르면 기록이 없어도 관계도에 선이 생기고, 모임(그룹)을 찾는 바탕이 됩니다.")
        }
        Section {
            Picker("연락 주기", selection: $draft.contactCadenceMonths) {
                Text("없음").tag(Int?.none)
                ForEach(Self.cadenceChoices, id: \.self) { months in
                    Text("\(months)개월").tag(Int?.some(months))
                }
            }
        } header: {
            Text("연락 주기")
        } footer: {
            Text("고른 사람만, 마지막 기록에서 이만큼 지나면 한 번 알립니다. 설정 → 알림에서 연락 주기를 켰을 때만 옵니다.")
        }
        Section("첫 인연") {
            Toggle("처음 만난 날짜", isOn: $draft.hasFirstMetDate)
            if draft.hasFirstMetDate {
                PrecisionPicker(selection: $draft.firstMetPrecision)
                ApproxDateField("날짜", date: $draft.firstMetDate, precision: draft.firstMetPrecision)
            }
            NoteEditor(placeholder: "어떤 계기로 알게 되었나요?", text: $draft.firstNote, minLines: 3)
                .limited($draft.firstNote, to: Limits.firstNote)
        }
    }

    static let cadenceChoices = [1, 3, 6, 12]

    /// 생일 (5판 · D-40) — 월 · 일, 연도는 선택. 그 달에 없는 날은 고를 수 없다(2월은 29일까지).
    @ViewBuilder
    private var birthdaySection: some View {
        Section {
            Toggle("생일", isOn: $draft.hasBirthday)
            if draft.hasBirthday {
                // 날짜 칸과 같은 꼴 (빌드 39 · 이슈 60) — 칩을 누르면 말풍선, 고르는 순간 닫힌다.
                LabeledContent("날짜") {
                    Button {
                        Keyboard.dismiss()
                        pickingBirthday = true
                    } label: {
                        DateChip(text: "\(draft.birthMonth)월 \(draft.birthDay)일")
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("눌러서 고릅니다")
                    .popover(isPresented: $pickingBirthday) {
                        MonthDayGrid(selectedMonth: draft.birthMonth, selectedDay: draft.birthDay,
                                     dayLimit: { birthDayLimit(month: $0) }) { month, day in
                            draft.birthMonth = month
                            draft.birthDay = day
                            pickingBirthday = false
                        }
                        .padding(12)
                        .presentationCompactAdaptation(.popover)
                    }
                }
                LabeledContent("태어난 해") {
                    Button {
                        Keyboard.dismiss()
                        pickingBirthYear = true
                    } label: {
                        DateChip(text: draft.birthYear.map { "\($0)년" } ?? "모름")
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("눌러서 고릅니다")
                    .popover(isPresented: $pickingBirthYear) {
                        YearGrid(selected: draft.birthYear, range: Self.birthYearRange, unknownLabel: "모름") { year in
                            draft.birthYear = year
                            pickingBirthYear = false
                        }
                        .padding(12)
                        .presentationCompactAdaptation(.popover)
                    }
                }
                // 사람마다 생일 알림 (10판 · D-77) — 설정 → 알림의 생일 당일이 켜져 있어야 온다.
                Toggle("이 사람 생일 알림", isOn: $draft.birthdayReminder)
            }
        } header: {
            Text("생일")
        } footer: {
            if draft.hasBirthday {
                FootnoteText("태어난 해는 몰라도 됩니다. 설정 → 알림에서 생일 당일을 켜면 그날 아침에 알려 드립니다. 이 사람만 알리지 않으려면 위를 끄세요.")
            }
        }
        .onChange(of: draft.birthMonth) { _, _ in clampBirthDay() }
        .onChange(of: draft.birthYear) { _, _ in clampBirthDay() }
    }

    /// **기념일** (10판 · 이슈 84 · D-77) — 결혼기념일 · 입사일 · 직접 입력 … 여러 개. 줄마다 날짜 · 해(선택) · 알림.
    @ViewBuilder
    private var specialDaysSection: some View {
        ForEach($draft.specialDays) { $item in
            SpecialDayEditor(item: $item) { removingSpecialDay = item }
        }
        Section {
            Button {
                Keyboard.dismiss()
                draft.specialDays.append(DraftSpecialDay(label: draft.specialDays.isEmpty ? "결혼기념일" : "", month: 1, day: 1))
            } label: {
                Label("기념일 더하기", systemImage: "plus.circle")
            }
            .accessibilityIdentifier("addSpecialDay")
        } header: {
            if draft.specialDays.isEmpty { Text("기념일") }
        } footer: {
            FootnoteText("결혼기념일 · 입사일처럼 여러 개 적을 수 있습니다. 해는 몰라도 되고, 적으면 몇 주년인지 보입니다. 설정 → 알림에서 기념일 당일을 켜면 알림을 켠 기념일만 그날 아침에 알려 드립니다.")
        }
    }

    /// 그 달의 마지막 날 — 연도를 모르면 2월은 29일까지.
    private func birthDayLimit(month: Int) -> Int {
        if let year = draft.birthYear { return CivilDate.daysIn(month: month, year: year) }
        return month == 2 ? 29 : CivilDate.daysIn(month: month, year: 2001)
    }

    private func clampBirthDay() {
        let limit = birthDayLimit(month: draft.birthMonth)
        if draft.birthDay > limit { draft.birthDay = limit }
    }

    /// 1900년부터 올해까지.
    private static let birthYearRange: ClosedRange<Int> = {
        let now = Calendar(identifier: .gregorian).component(.year, from: Date())
        return 1900...now
    }()

    /// 연락 수단 다섯 칸 (FR-032 · 이슈 11). 칸 이름이 왼쪽에 늘 보인다 — 채운 뒤에도 무슨 칸인지 알게.
    private var contactSection: some View {
        Section {
            contactField("휴대전화", text: $draft.mobilePhone, prompt: "010-0000-0000", limit: Limits.phone, keyboard: .phonePad)
            contactField("사무실", text: $draft.officePhone, prompt: "02-000-0000", limit: Limits.phone, keyboard: .phonePad)
            contactField("팩스", text: $draft.faxNumber, prompt: "02-000-0000", limit: Limits.phone, keyboard: .phonePad)
            contactField("이메일", text: $draft.email, prompt: "name@example.com", limit: Limits.email, keyboard: .emailAddress)
            LabeledContent {
                NoteEditor(placeholder: "다른 번호 · 메모", text: $draft.contactNote, minLines: 1)
                    .limited($draft.contactNote, to: Limits.contactNote)
            } label: {
                Text("기타").font(.scaled(15)).foregroundStyle(Color.muted)
            }
        } header: {
            Text("연락 수단")
        } footer: {
            Text("명함이나 연락처에서 가져오면 칸을 나눠 채웁니다. 칸에 들지 않는 번호는 기타로 갑니다.")
        }
    }

    private func contactField(_ label: String, text: Binding<String>, prompt: String, limit: Int, keyboard: UIKeyboardType) -> some View {
        LabeledContent {
            TextField(prompt, text: text)
                .keyboardType(keyboard)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .limited(text, to: limit)
        } label: {
            Text(label).font(.scaled(15)).foregroundStyle(Color.muted)
        }
    }

    /// 내가 정한 선택지(설정 → 선택지 · FR-035) + 직접 입력해 쓴 값(이슈 13). 저장소를 읽으므로 **동작에서만** 부른다.
    private func refreshChoices() {
        let people = (try? store.allPeople()) ?? []
        relationshipChoices = ChoiceStore.choices(.relationshipType, used: people.compactMap(\.relationshipType), in: context)
        metThroughChoices = ChoiceStore.choices(.metThrough, used: people.compactMap(\.metThrough), in: context)
    }

    private var importSection: some View {
        Section {
            Button(action: importContact) {
                Label("연락처에서 가져오기", systemImage: "person.crop.circle.badge.plus")
            }
        } footer: {
            Text("고른 한 사람의 이름 · 소속 · 직무 · 전화 · 메일만 가져옵니다. 연락처 전체를 읽지 않습니다.")
        }
    }

    private var nameSection: some View {
        Section {
            TextField("이름", text: $draft.name)
                .font(.scaled(18, weight: .semibold))
                .focused($nameFocused)
                .submitLabel(.next)
                .limited($draft.name, to: Limits.name)
            if let problem = draft.nameProblem, !TextNormalization.normalized(draft.name).isEmpty {
                Text(problem).font(.scaled(13)).foregroundStyle(Color.danger)
            } else if nameEverTyped && TextNormalization.normalized(draft.name).isEmpty {
                Text("이름을 입력하세요").font(.scaled(13)).foregroundStyle(Color.muted)
            }
            if !isMe && !duplicates.isEmpty {
                Label(duplicateText, systemImage: "person.2")
                    .font(.scaled(13))
                    .foregroundStyle(Color.muted)
            }
            if !isMe && !contactTwins.isEmpty {
                Label(contactTwinText, systemImage: "person.2")
                    .font(.scaled(13))
                    .foregroundStyle(Color.muted)
            }
            // 영문 이름 (14판 · 이슈 167 · D-93) — 명함 · 찾기 · 같은 사람 후보가 함께 본다.
            TextField("영문 이름 (선택)", text: $draft.englishName)
                .limited($draft.englishName, to: Limits.englishName)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
            // 별명 (FR-041) — 모델 · 검색 · 상세는 이미 받는다. 입력 칸만 없었다 (전수조사 이슈 23).
            TextField("별명 (선택)", text: $draft.nickname)
                .limited($draft.nickname, to: Limits.nickname)
        } header: {
            Text("이름")
        } footer: {
            Text("이름만 있으면 저장할 수 있습니다. 나머지는 나중에 채워도 됩니다.")
        }
    }

    /// **기억할 것** (11판 · 이슈 87 · FR-062) — 만나기 전에 꼭 볼 짧은 글. 사람 상세 맨 위 · 만나기 전에 칸에 보인다.
    private var keyNoteSection: some View {
        Section {
            NoteEditor(placeholder: "좋아하는 것 · 가족 이름 · 피하는 음식처럼", text: $draft.keyNote, minLines: 2, identifier: "keyNoteField")
                .limited($draft.keyNote, to: Limits.keyNote)
        } header: {
            Text("기억할 것")
        } footer: {
            Text("만나기 전에 꼭 볼 것을 짧게 적어 두세요. 사람 화면 맨 위와 다가오는 만남에 보입니다.")
        }
    }

    /// 사람 사진 (FR-012 · 7판) — 찍거나 사진첩에서 고른다. 긴 변 1,024px 로 줄여 저장한다.
    ///
    /// 단추는 **한 줄에 하나씩** — 줄 전체가 누르는 자리다 (빌드 29 실기기: 한 줄 안에 둘을 붙여 두니 누르기 어려웠다).
    /// 사진 동그라미를 눌러도 사진첩이 열린다.
    private var photoSection: some View {
        Section {
            Button {
                pickPhoto()
            } label: {
                DraftPhotoPreview(data: draft.photo, initial: String(draft.name.prefix(1)), size: 96)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(processingPhoto)
            .accessibilityLabel(draft.photo == nil ? "사진 넣기" : "사진 바꾸기")
            // 가운데 둔 사진의 왼쪽 끝에서 줄이 시작하지 않게 — 줄의 왼쪽 끝에 맞춘다 (이슈 44).
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            if PhotoCamera.isAvailable {
                Button {
                    PhotoCamera.shared.start { data in
                        guard let data else { return }
                        Task { await ingestPhoto(data) }
                    }
                } label: {
                    Label(draft.photo == nil ? "사진 찍기" : "다시 찍기", systemImage: "camera")
                        .mutedWhenDisabled()
                }
                .disabled(processingPhoto)
            }
            Button {
                pickPhoto()
            } label: {
                Label("사진첩에서 고르기", systemImage: "photo.on.rectangle")
                    .mutedWhenDisabled()
            }
            .disabled(processingPhoto)
            if draft.photo != nil {
                // 역할 없는 단추 + 확인 창 — 확인 전에 지우지 않는다 (CLAUDE.md).
                Button {
                    confirmingPhotoRemoval = true
                } label: {
                    Label("사진 지우기", systemImage: "trash")
                        .mutedWhenDisabled()
                }
                .tint(Color.danger)
                .disabled(processingPhoto)
            }
            if processingPhoto {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("사진을 줄이는 중…").font(.scaled(14)).foregroundStyle(Color.muted)
                }
            }
        } header: {
            Text("사진")
        } footer: {
            Text("목록과 상세에 둥글게 보입니다. 긴 변 1,024px 로 줄여 이 기기(동기화를 켜면 내 iCloud)에만 저장합니다.")
        }
    }

    private var cardSection: some View {
        Section {
            if let data = draft.businessCard {
                Button {
                    viewingCard = true
                } label: {
                    BusinessCardThumbnail(data: data)
                }
                .buttonStyle(.plain)
            }
            if DocumentScanner.isAvailable {
                Button {
                    scanCard()
                } label: {
                    Label(draft.businessCard == nil ? "명함 촬영" : "명함 다시 촬영", systemImage: "camera.viewfinder")
                }
            }
            Button {
                pickingForPhoto = false
                pickingCardPhoto = true
            } label: {
                Label("사진첩에서 명함 고르기", systemImage: "photo.on.rectangle")
                    .mutedWhenDisabled()
            }
            .disabled(readingCard)
            if draft.businessCard != nil {
                Button {
                    Task { await readCard() }
                } label: {
                    Label("명함 글자 읽기", systemImage: "text.viewfinder")
                        .mutedWhenDisabled()
                }
                .disabled(readingCard)
                // 역할 없는 단추 + 확인 창 — 확인 전에 지우지 않는다 (CLAUDE.md).
                Button {
                    confirmingCardRemoval = true
                } label: {
                    Label("명함 지우기", systemImage: "trash")
                }
                .tint(Color.danger)
            }
            if readingCard {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("명함을 펴고 글자를 읽는 중…").font(.scaled(14)).foregroundStyle(Color.muted)
                }
            }
        } header: {
            Text("명함")
        } footer: {
            FootnoteText("촬영하면 명함 테두리를 자동으로 찾아 반듯하게 폅니다. 사진첩 사진도 테두리를 찾아 폅니다. 글자는 기기 안에서만 읽고 어디로도 보내지 않습니다.")
        }
    }

    private var contactTwinText: String {
        let shown = contactTwins.prefix(2).map { person -> String in
            if let subtitle = person.subtitle { return "\(person.name) (\(subtitle))" }
            return person.name
        }
        var text = "번호나 메일이 같은 사람이 있습니다: \(shown.joined(separator: ", "))"
        if contactTwins.count > 2 { text += " 외" }
        return text + ". 같은 사람일 수 있습니다."
    }

    private var duplicateText: String {
        let shown = duplicates.prefix(2).map { person -> String in
            if let subtitle = person.subtitle { return "\(person.name) (\(subtitle))" }
            return person.name
        }
        var text = "같은 이름이 \(duplicates.count)명 있습니다: \(shown.joined(separator: ", "))"
        if duplicates.count > 2 { text += " 외" }
        return text + ". 동명이인이면 그대로 저장해도 됩니다."
    }

    // MARK: - 동작

    private func pickPhoto() {
        pickingForPhoto = true
        pickingCardPhoto = true
    }

    /// 사람 사진을 받아 줄여 담는다 (FR-012). 원본을 그대로 담지 않는다.
    private func ingestPhoto(_ data: Data) async {
        processingPhoto = true
        defer { processingPhoto = false }
        guard let photo = await PersonPhoto.normalized(from: data) else {
            photoFailed = true
            return
        }
        draft.photo = photo
    }

    /// 명함 사진을 받아 저장하고 바로 글자를 읽는다.
    private func ingestCard(_ data: Data, alreadyStraight: Bool) async {
        readingCard = true
        var processed = alreadyStraight
            ? await CardImaging.normalizedCard(from: data)
            : await CardImaging.straightenedCard(from: data)
        // 펴지 못했으면 줄이기만 한다. **원본을 그대로 담지 않는다** — 휴대폰 사진은 수 MB 이고 화면마다 다시 풀린다 (이슈 10).
        if processed == nil, !alreadyStraight {
            processed = await CardImaging.normalizedCard(from: data)
        }
        guard let card = processed else {
            readingCard = false
            cardFailed = true
            return
        }
        draft.businessCard = card
        await readCard()
    }

    private func readCard() async {
        guard let data = draft.businessCard else { return }
        readingCard = true
        let suggestion = await CardReading.read(data)
        readingCard = false
        cardReading = CardReadingResult(suggestion: suggestion)
    }

    private func importContact() {
        ContactPicker.shared.start { picked in
            guard let picked else { return }
            let name = ContactName.compose(given: picked.given, family: picked.family)
            if !name.isEmpty { draft.name = String(name.prefix(Limits.name)) }
            if !picked.organization.isEmpty { draft.organization = String(picked.organization.prefix(Limits.organization)) }
            let role = [picked.department, picked.jobTitle]
                .map { TextNormalization.normalized($0) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            if !role.isEmpty { draft.role = String(role.prefix(Limits.role)) }
            // 번호마다 붙은 이름표(휴대전화 · 직장 · 직장 팩스 …)로 칸을 나눈다 (이슈 11).
            draft.fill(ContactSorter.fromContact(phones: picked.phones, emails: picked.emails))
        }
    }

    /// 사람 수가 바뀔 때만 — 후보 목록과 같은 이름 사전을 다시 만든다 (이슈 18).
    private func rebuildPeopleIndex() {
        let others = everyone.filter { $0 !== editingPerson && !$0.isGone }
        candidates = PersonStore.sorted(others, by: .name)
        var index: [String: [Person]] = [:]
        for person in others { index[PersonStore.sameNameKey(person.name), default: []].append(person) }
        nameIndex = index
        var contacts: [String: [Person]] = [:]
        for person in others {
            for key in Self.contactKeys(mobile: person.mobilePhone, office: person.officePhone, email: person.email) {
                contacts[key, default: []].append(person)
            }
        }
        contactIndex = contacts
        refreshDuplicates()
        refreshContactTwins()
    }

    /// 번호는 숫자만(8자리 넘게 — 지역번호 없는 짧은 번호로 엮지 않게), 메일은 소문자로.
    static func contactKeys(mobile: String?, office: String?, email: String?) -> [String] {
        var keys: [String] = []
        for phone in [mobile, office] {
            let digits = (phone ?? "").filter(\.isNumber)
            if digits.count >= 8 { keys.append("p:" + digits) }
        }
        let mail = (email ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        if mail.contains("@") { keys.append("e:" + mail) }
        return keys
    }

    /// 번호 · 메일이 같은 사람 (이슈 164 ④). 같은 이름 안내에 이미 나온 사람은 뺀다.
    private func refreshContactTwins() {
        guard !isMe else { contactTwins = []; return }
        var seen = Set(duplicates.map(\.uuid))
        var found: [Person] = []
        for key in Self.contactKeys(mobile: draft.mobilePhone, office: draft.officePhone, email: draft.email) {
            for person in contactIndex[key] ?? [] where !person.isGone && seen.insert(person.uuid).inserted {
                found.append(person)
            }
        }
        contactTwins = found
    }

    /// 동명이인 (FR-021). 안내만 하고 막지 않는다. 이름이 바뀔 때만 사전에서 찾는다.
    private func refreshDuplicates() {
        let key = PersonStore.sameNameKey(draft.name)
        duplicates = key.isEmpty ? [] : (nameIndex[key] ?? []).filter { !$0.isGone }
    }

    /// 태그 칸에 치다 만 글자를 태그로 넣는다 — 저장할 때 버려지지 않게 (이슈 19).
    private func flushPendingTag() {
        draft.tags = TagEditor.merged(draft.tags, pending: pendingTag)
        pendingTag = ""
    }

    private func save() {
        flushPendingTag()
        // 소속 · 직무를 바꿨으면 예전 것을 이력으로 남길지 먼저 묻는다 (이슈 182) — 예전 값이 비었으면 묻지 않는다(처음 적는 것).
        if case .edit(let existing) = mode, !existing.isGone {
            let oldOrg = TextNormalization.normalized(existing.organization ?? ""), oldRole = TextNormalization.normalized(existing.role ?? "")
            let newOrg = TextNormalization.normalized(draft.organization), newRole = TextNormalization.normalized(draft.role)
            if !(oldOrg.isEmpty && oldRole.isEmpty), oldOrg != newOrg || oldRole != newRole {
                let shown = [newOrg, newRole].filter { !$0.isEmpty }.joined(separator: " · ")
                careerPrompt = CareerPromptItem(career: CareerDraft(organization: oldOrg, role: oldRole),
                                                newTitle: shown.isEmpty ? "소속 없음" : shown)
                return
            }
        }
        commitSave(career: nil)
    }

    private func commitSave(career: CareerDraft?) {
        do {
            let person: Person
            switch mode {
            case .create:
                person = try store.create(draft)
            case .createMe:
                person = try store.create(draft, isMe: true)
            case .edit(let existing):
                try store.apply(draft, to: existing, career: career)
                person = existing
            }
            dismiss()
            onSaved(person)
        } catch {
            saveError = error.localizedDescription
        }
    }

    /// 저장하고 시트를 비운 채로 다음 사람을 받는다 (FR-051).
    private func saveAndContinue() {
        flushPendingTag()
        do {
            let person = try store.create(draft)
            savedInRow.append(person.name)
            draft = PersonDraft()
            original = draft
            nameEverTyped = false
            nameFocused = true
            // 방금 직접 입력한 유형 · 경로가 다음 사람의 선택지에 바로 붙는다 (이슈 13).
            refreshChoices()
        } catch {
            saveError = error.localizedDescription
        }
    }

    /// 한 사람에는 첫 장만 쓴다 — 여러 장은 홈 `+` → `명함 여러 장 등록` (이슈 103).
    private func scanCard() {
        DocumentScanner.shared.start { pages in
            guard let first = pages.first else { return }
            Task { await ingestCard(first, alreadyStraight: true) }
        }
    }

    private func applyArgumentsOnce() {
        guard !appliedArguments else { return }
        appliedArguments = true
        refreshChoices()
        let arguments = LaunchArguments.current
        // 단축어 `명함 찍기` — 시트가 다 올라온 뒤 촬영을 띄운다. 카메라가 없으면(시뮬레이터) 이름 칸부터.
        if startsScan && DocumentScanner.isAvailable {
            Task {
                try? await Task.sleep(for: .milliseconds(600))
                scanCard()
            }
            return
        }
        // CI 스크린샷(-addPerson)에서는 포커스를 주지 않는다 — 시뮬레이터가 키보드 안내 팝업을 띄워 화면을 가린다.
        if isCreate && !arguments.addPerson { nameFocused = true }
        // CI 스크린샷: 견본 명함의 글자를 바로 읽어 제안 화면을 띄운다.
        if arguments.readCard, draft.businessCard != nil {
            Task { await readCard() }
        }
        // CI: 시트가 다 올라온 뒤 사진첩 고르기 창을 띄운다.
        if arguments.pickCardPhoto {
            Task {
                try? await Task.sleep(for: .milliseconds(800))
                pickingCardPhoto = true
            }
        }
    }
}

/// 기념일 한 줄 편집 (10판 · 이슈 84 · D-77) — 칸 하나(Section)에 종류 · 날짜 · 해 · 알림 · 빼기.
/// 날짜 · 해 고르개는 생일과 같은 꼴(`MonthDayGrid` · `YearGrid`) — 날 · 해를 누르면 닫힌다.
private struct SpecialDayEditor: View {
    @Binding var item: DraftSpecialDay
    let onRemove: () -> Void
    @State private var pickingDate = false
    @State private var pickingYear = false

    /// 자주 쓰는 종류 — 누르면 종류 칸에 들어간다. 그 밖은 직접 적는다.
    static let presets = ["결혼기념일", "입사일", "기일", "자녀 생일", "개업일"]

    var body: some View {
        Section {
            TextField("종류 (예: 결혼기념일)", text: $item.label)
                .limited($item.label, to: Limits.specialDayLabel)
            WrapLayout(spacing: 8) {
                ForEach(Self.presets, id: \.self) { preset in
                    Button {
                        item.label = preset
                    } label: {
                        Chip(text: preset, selected: item.label == preset)
                    }
                    .buttonStyle(.borderless)
                }
            }
            LabeledContent("날짜") {
                Button {
                    Keyboard.dismiss()
                    pickingDate = true
                } label: {
                    DateChip(text: "\(item.month)월 \(item.day)일")
                }
                .buttonStyle(.plain)
                .accessibilityHint("눌러서 고릅니다")
                .popover(isPresented: $pickingDate) {
                    MonthDayGrid(selectedMonth: item.month, selectedDay: item.day, dayLimit: dayLimit) { month, day in
                        item.month = month
                        item.day = day
                        pickingDate = false
                    }
                    .padding(12)
                    .presentationCompactAdaptation(.popover)
                }
            }
            LabeledContent("해") {
                Button {
                    Keyboard.dismiss()
                    pickingYear = true
                } label: {
                    DateChip(text: item.year.map { "\($0)년" } ?? "모름")
                }
                .buttonStyle(.plain)
                .accessibilityHint("눌러서 고릅니다")
                .popover(isPresented: $pickingYear) {
                    YearGrid(selected: item.year, range: Self.yearRange, unknownLabel: "모름") { year in
                        item.year = year
                        if let year, item.day > CivilDate.daysIn(month: item.month, year: year) {
                            item.day = CivilDate.daysIn(month: item.month, year: year)
                        }
                        pickingYear = false
                    }
                    .padding(12)
                    .presentationCompactAdaptation(.popover)
                }
            }
            Toggle("알림", isOn: $item.remind)
            Button(action: onRemove) {
                Label("이 기념일 빼기", systemImage: "minus.circle")
                    .foregroundStyle(Color.danger)
            }
        } header: {
            Text(item.shownLabel)
        }
    }

    /// 그 달의 마지막 날 — 해를 모르면 2월은 29일까지.
    private func dayLimit(_ month: Int) -> Int {
        if let year = item.year { return CivilDate.daysIn(month: month, year: year) }
        return month == 2 ? 29 : CivilDate.daysIn(month: month, year: 2001)
    }

    /// 1900년부터 올해까지.
    static let yearRange: ClosedRange<Int> = {
        let now = Calendar(identifier: .gregorian).component(.year, from: Date())
        return 1900...now
    }()
}

/// 기념일 빼기 확인 창 (10판 · 모든 삭제에 확인 · CLAUDE.md) — 본문 한 식이 길어지지 않게 따로 둔다(빌드 45 교훈).
private struct SpecialDayRemoval: ViewModifier {
    @Binding var removing: DraftSpecialDay?
    @Binding var specialDays: [DraftSpecialDay]

    func body(content: Content) -> some View {
        content.confirmationDialog("이 기념일을 뺄까요?",
                                   isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                                   titleVisibility: .visible, presenting: removing) { item in
            Button("빼기", role: .destructive) {
                specialDays.removeAll { $0.id == item.id }
                removing = nil
            }
            Button("취소", role: .cancel) { removing = nil }
        } message: { item in
            Text("\(item.shownLabel) \(item.month)월 \(item.day)일 — 저장해야 실제로 지워집니다. 취소하고 버리면 그대로 남습니다.")
        }
    }
}

/// 예전 소속을 묻는 창에 넘길 값 (이슈 182 · 창의 값으로 — D-94).
struct CareerPromptItem: Identifiable {
    let id = UUID()
    let career: CareerDraft
    let newTitle: String
}
