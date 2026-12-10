import Core
import SwiftData
import SwiftUI

/// `다른 사람임` 한 쌍 (이슈 164 · 165) — 다시 묻지 않는다. 이 기기에만 둔다(사람 · 기록이 아니라 앱의 기억).
enum DistinctPairs {
    private static let key = "distinctSameNamePairs"

    static func load() -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
    }

    /// 묶음의 모든 쌍을 `다른 사람임` 으로 (이슈 165 — `모두 다른 사람`).
    static func add(all ids: [UUID]) {
        var stored = UserDefaults.standard.stringArray(forKey: key) ?? []
        var known = Set(stored)
        for i in ids.indices {
            for j in ids.indices where j > i {
                let pair = DuplicateFinder.pairKey(ids[i], ids[j])
                if known.insert(pair).inserted { stored.append(pair) }
            }
        }
        UserDefaults.standard.set(stored, forKey: key)
    }
}

/// **같은 사람 후보** (이슈 165 · 166 · D-92) — 앱의 사람을 Core 의 `DuplicateFinder` 에 넘겨 묶음으로 받는다.
/// 번호는 **휴대전화만** 견준다 — 사무실 번호는 같은 회사 사람끼리 같다. 사람 값은 주 스레드에서 만들고, 셈은 밖에서.
enum MergeCandidates {
    struct Group: Identifiable {
        let people: [Person]
        let reasons: [String]
        var id: String { people.map(\.uuid.uuidString).joined(separator: "|") }
    }

    /// 견줄 값 — 등록한 차례로.
    @MainActor
    static func inputs(_ people: [Person]) -> [DuplicateFinder.Person] {
        people.filter { !$0.isGone && !$0.isMe }
            .sorted { $0.createdAt != $1.createdAt ? $0.createdAt < $1.createdAt : $0.uuid.uuidString < $1.uuid.uuidString }
            .map { person in
                DuplicateFinder.Person(id: person.uuid, name: person.name, organization: person.organization,
                                       phones: [person.mobilePhone].compactMap { $0 }, emails: [person.email].compactMap { $0 },
                                       englishName: person.englishName)
            }
    }

    /// 주 스레드 밖에서 센다 — 사람이 많으면 로마자 표기 견주기가 무겁다.
    static func groups(_ inputs: [DuplicateFinder.Person], distinct: Set<String>) async -> [DuplicateFinder.Group] {
        await Task.detached(priority: .utility) { DuplicateFinder.groups(inputs, distinct: distinct) }.value
    }

    @MainActor
    static func find(in people: [Person], distinct: Set<String>) async -> [Group] {
        var byID: [UUID: Person] = [:]
        for person in people { byID[person.uuid] = person }
        let found = await groups(inputs(people), distinct: distinct)
        return found.compactMap { group in
            let members = group.ids.compactMap { byID[$0] }.filter { !$0.isGone }
            return members.count > 1 ? Group(people: members, reasons: group.reasons.map(\.label)) : nil
        }
    }

    /// 같은 이름이 둘 이상인 사람 — 목록 · 고르기에서 구분 표시를 붙일 사람 (이슈 164 ③).
    @MainActor
    static func sameNameIDs(in people: [Person]) -> Set<UUID> {
        var counts: [String: [UUID]] = [:]
        for person in people where !person.isGone && !person.isMe {
            counts[PersonStore.sameNameKey(person.name), default: []].append(person.uuid)
        }
        return Set(counts.values.filter { $0.count > 1 }.flatMap { $0 })
    }
}

/// 소속이 빈 동명이인을 가르는 한 줄 (이슈 164 ③) — 처음 만난 날, 없으면 등록한 날. 기록을 훑지 않는다.
enum SameNameIndex {
    /// 같은 이름이 둘 이상인 사람. 목록 화면이 자료가 바뀔 때 고쳐 둔다 — 줄은 여기서 읽기만 한다.
    @MainActor static var ids: Set<UUID> = []

    @MainActor
    static func fallback(for person: Person) -> String? {
        guard ids.contains(person.uuid) else { return nil }
        return line(firstMet: person.firstMetDate, createdAt: person.createdAt)
    }

    nonisolated static func line(firstMet: Date?, createdAt: Date) -> String {
        if let firstMet { return "처음 만난 날 " + firstMet.formatted(.dateTime.year().month()) }
        return "등록 " + createdAt.formatted(.dateTime.year().month().day())
    }
}

/// 한 사람을 알아볼 정보 — 소속 · 연락 · 처음 만난 날 · 기록 수 · 마지막 기록 · 등록. **고르는 칸이 아니다**(동그라미 없음 · 이슈 165).
struct PersonCompareRow: View {
    let person: Person

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(person.name)
                .font(.scaled(17, weight: .semibold))
                .foregroundStyle(Color.ink)
            Text(person.subtitle ?? "소속 없음")
                .font(.scaled(14))
                .foregroundStyle(Color.muted)
            if let contact {
                Text(contact)
                    .font(.scaled(13))
                    .foregroundStyle(Color.muted)
            }
            Text(details)
                .font(.scaled(13))
                .foregroundStyle(Color.muted)
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var contact: String? {
        let parts = [person.mobilePhone, person.email].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var details: String {
        var parts: [String] = []
        if let first = person.firstMetDate {
            parts.append("처음 만난 날 " + first.formatted(.dateTime.year().month()))
        }
        let count = (person.records ?? []).filter { !$0.isGone }.count
        parts.append("기록 \(count)건")
        if let last = person.lastRecordAt {
            parts.append("마지막 " + last.formatted(.dateTime.year().month().day()))
        }
        parts.append("등록 " + person.createdAt.formatted(.dateTime.year().month().day()))
        return parts.joined(separator: " · ")
    }
}

// MARK: - 합치기 계획 (여러 사람을 한 사람에게)

extension PersonStore {
    /// 합친 뒤 보일 칸 한 줄 — `filled` 면 빈 칸이 다른 사람 값으로 채워진 것.
    struct MergePreviewRow: Identifiable {
        let label: String
        let value: String
        let filled: Bool
        var id: String { label }
    }

    struct MergePlan {
        let records: Int
        let ties: Int
        let rows: [MergePreviewRow]
        let appended: [String]
    }

    /// `others` 를 차례로 `kept` 에 합치면 — `merge` 와 같은 규칙(남길 사람 값이 먼저, 빈 칸은 먼저 합치는 사람 값으로).
    func mergePlan(kept: Person, others: [Person]) -> MergePlan {
        let others = others.filter { $0 !== kept && !$0.isGone }
        let leaving = Set(others.map(\.uuid))
        var recordIDs = Set<UUID>()
        for other in others {
            for record in other.records ?? [] where !record.isGone && !(record.participants ?? []).contains(where: { $0 === kept }) {
                recordIDs.insert(record.uuid)
            }
        }
        let keptKnown = Set(kept.acquaintances.map(\.uuid))
        var newTies = Set<UUID>()
        for other in others {
            for person in other.acquaintances where person !== kept && !person.isMe
                && !leaving.contains(person.uuid) && !keptKnown.contains(person.uuid) {
                newTies.insert(person.uuid)
            }
        }
        func text(_ value: String?) -> String? { TextNormalization.nilIfEmpty(value ?? "") }
        func row(_ label: String, _ get: (Person) -> String?) -> MergePreviewRow? {
            if let mine = get(kept) { return MergePreviewRow(label: label, value: mine, filled: false) }
            for other in others { if let theirs = get(other) { return MergePreviewRow(label: label, value: theirs, filled: true) } }
            return nil
        }
        let month: (Person) -> String? = { $0.firstMetDate.map { $0.formatted(.dateTime.year().month()) } }
        let birthday: (Person) -> String? = { person in
            guard let m = person.birthMonth, let d = person.birthDay else { return nil }
            return "\(m)월 \(d)일"
        }
        let rows = [
            MergePreviewRow(label: "이름", value: kept.name, filled: false),
            row("영문 이름") { text($0.englishName) },
            row("소속") { text($0.organization) }, row("직무") { text($0.role) },
            row("휴대전화") { text($0.mobilePhone) }, row("메일") { text($0.email) },
            row("처음 만난 날", month), row("생일", birthday),
            row("관계 유형") { text($0.relationshipType) },
        ].compactMap { $0 }
        var appended: [String] = []
        for other in others {
            for label in mergeSummary(removing: other, into: kept).appended where !appended.contains(label) {
                appended.append(label)
            }
        }
        return MergePlan(records: recordIDs.count, ties: newTies.count, rows: rows, appended: appended)
    }

    /// 여러 사람을 차례로 합친다. 하나가 실패하면 거기서 멈춘다(앞의 것은 합쳐진 채) — 화면이 알린다.
    func merge(_ others: [Person], into kept: Person) throws {
        for other in others where other !== kept && !other.isGone {
            try merge(other, into: kept)
        }
    }
}

// MARK: - 1단계 · 남길 사람 고르기

/// **사람 합치기 1단계** (이슈 165 · D-92) — 사람마다 카드, 카드 아래 `이 사람으로 남기기` 하나. 동그라미 고르기 칸은 두지 않는다.
/// 사람 상세 메뉴에서 열면 한 사람만 들고 와서, 먼저 `합칠 사람 더하기` 로 고른다. 끝나면 스스로 닫고 남긴 사람을 알린다.
struct MergeChooseView: View {
    @State var people: [Person]
    var reasons: [String] = []
    var onDone: (Person) -> Void = { _ in }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var candidates: [Person] = []
    @State private var adding: Person?
    @State private var kept: Person?

    var body: some View {
        List {
            if !reasons.isEmpty {
                Section {
                    Text(reasons.joined(separator: " · "))
                        .font(.scaled(14, weight: .medium))
                        .foregroundStyle(Color.accent)
                } header: {
                    Text("같은 사람일 수 있는 근거")
                }
            }
            ForEach(people.filter { !$0.isGone }, id: \.uuid) { person in
                Section {
                    PersonCompareRow(person: person)
                    if people.filter({ !$0.isGone }).count > 1 {
                        Button {
                            kept = person
                        } label: {
                            Text("이 사람으로 남기기")
                                .font(.scaled(15, weight: .semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .tint(Color.accent)
                    }
                }
            }
            Section {
                NavigationLink {
                    PersonPickerView(people: candidates, selection: $adding, title: "합칠 사람")
                } label: {
                    Label("합칠 사람 더하기", systemImage: "plus.circle")
                        .font(.scaled(15))
                }
            } footer: {
                FootnoteText("남길 사람의 이름 · 소속 같은 칸은 그대로 두고, 다른 사람의 기록 · 아는 사이를 옮겨 옵니다. 다음 화면에서 합친 뒤 모습을 먼저 봅니다.")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.ground)
        .navigationTitle("남길 사람 고르기")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $kept) { person in
            MergeConfirmView(kept: person, others: people.filter { $0 !== person && !$0.isGone }) { merged in
                dismiss()
                onDone(merged)
            }
        }
        .task(id: people.count) {
            let inGroup = Set(people.map(\.uuid))
            candidates = PersonStore.sorted(((try? PersonStore(context: context).allPeople()) ?? [])
                .filter { !inGroup.contains($0.uuid) && !$0.isGone }, by: .name)
        }
        .onChange(of: adding) { _, person in
            guard let person, !people.contains(where: { $0 === person }) else { return }
            people.append(person)
            adding = nil
        }
    }
}

// MARK: - 2단계 · 합칠 사람 · 합친 뒤 모습

/// **사람 합치기 2단계** (이슈 165 · D-92) — 합칠 사람(처음엔 모두)과 합친 뒤 모습을 보고 `합치기 · n명` → 확인 창.
/// **되돌릴 수 없다.** 끝나면 `onDone(남긴 사람)` — 1단계가 창을 닫는다.
struct MergeConfirmView: View {
    let kept: Person
    let others: [Person]
    var onDone: (Person) -> Void = { _ in }

    @Environment(\.modelContext) private var context
    @State private var chosen: Set<UUID> = []
    @State private var plan: PersonStore.MergePlan?
    @State private var confirming = false
    @State private var errorMessage: String?
    @State private var started = false

    private var store: PersonStore { PersonStore(context: context) }
    private var picked: [Person] { others.filter { chosen.contains($0.uuid) && !$0.isGone } }

    var body: some View {
        // 지워진 객체를 다시 그리지 않는다 (CLAUDE.md · 느린 부자 189번).
        if kept.isGone {
            ContentUnavailableView("합친 사람입니다", systemImage: "person.2.slash")
        } else {
            content
        }
    }

    private var content: some View {
        List {
            Section {
                PersonCompareRow(person: kept)
            } header: {
                Text("남길 사람")
            }
            Section {
                ForEach(others.filter { !$0.isGone }, id: \.uuid) { person in
                    Toggle(isOn: Binding(get: { chosen.contains(person.uuid) }, set: { on in
                        if on { chosen.insert(person.uuid) } else { chosen.remove(person.uuid) }
                    })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(person.name).font(.scaled(16)).foregroundStyle(Color.ink)
                            Text(person.subtitle ?? SameNameIndex.line(firstMet: person.firstMetDate, createdAt: person.createdAt))
                                .font(.scaled(13)).foregroundStyle(Color.muted)
                        }
                    }
                    .tint(Color.accent)
                }
            } header: {
                Text("합칠 사람")
            } footer: {
                FootnoteText("끈 사람은 그대로 둡니다. 합친 사람은 지워집니다.")
            }
            if let plan, !picked.isEmpty {
                Section {
                    ForEach(plan.rows) { row in
                        LabeledContent(row.label) {
                            HStack(spacing: 6) {
                                Text(row.value).multilineTextAlignment(.trailing)
                                if row.filled {
                                    Text("채움").font(.scaled(12, weight: .semibold)).foregroundStyle(Color.accent)
                                }
                            }
                        }
                    }
                    LabeledContent("옮겨 올 기록") { Text("\(plan.records)건").monospacedDigit() }
                    LabeledContent("옮겨 올 아는 사이") { Text("\(plan.ties)명").monospacedDigit() }
                    if !plan.appended.isEmpty {
                        LabeledContent("이어 붙일 칸") { Text(plan.appended.joined(separator: " · ")).multilineTextAlignment(.trailing) }
                    }
                } header: {
                    Text("합친 뒤")
                } footer: {
                    FootnoteText("채움은 남길 사람에게 비어 있던 칸입니다. 태그는 합치고, 다른 번호 · 메일은 기타 연락에 한 줄로 남깁니다.")
                }
                .font(.scaled(15))
            }
            Section {
                Button {
                    confirming = true
                } label: {
                    Text(picked.isEmpty ? "합칠 사람을 고르세요" : "합치기 · \(picked.count)명")
                        .font(.scaled(16, weight: .semibold))
                        .frame(maxWidth: .infinity)
                }
                .tint(Color.accent)
                .disabled(picked.isEmpty)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.ground)
        .navigationTitle("합치기")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard !started else { return }
            started = true
            chosen = Set(others.map(\.uuid))
        }
        .task(id: chosen) {
            plan = store.mergePlan(kept: kept, others: picked)
        }
        .confirmationDialog("사람 합치기", isPresented: $confirming, titleVisibility: .hidden) {
            Button("합치기", role: .destructive, action: merge)
            Button("취소", role: .cancel) {}
        } message: {
            Text(confirmText)
        }
        .alert("합치지 못했습니다", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("닫기", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var confirmText: String {
        let names = picked.map(\.name).joined(separator: ", ")
        return "\(names) — \(picked.count)명을 '\(kept.name)'에 합치고 지웁니다. 기록 \(plan?.records ?? 0)건 · 아는 사이 \(plan?.ties ?? 0)명이 옮겨 옵니다. 되돌릴 수 없습니다."
    }

    private func merge() {
        do {
            try store.merge(picked, into: kept)
            onDone(kept)
        } catch {
            errorMessage = "\(error.localizedDescription) 기기 저장 공간이 부족하지 않은지 확인한 뒤 다시 시도해 주세요."
        }
    }
}

// MARK: - 후보 목록

/// **같은 사람 후보** (이슈 165 · 166 · D-92) — 홈 `확인할 것` 에서 들어온다. 같은 사람일 수 있는 사람들을 **묶음 카드 한 장**으로
/// (3명이면 카드 하나). 카드에는 근거와 사람들의 짧은 정보만 두고 고르는 칸은 두지 않는다. `합치기` 는 1단계로, `모두 다른 사람` 은
/// 묶음의 모든 쌍을 다시 묻지 않게. 목록은 들어올 때와 합친 뒤 다시 센다 — 본문에서 세지 않는다.
struct MergeCandidatesView: View {
    @Environment(\.modelContext) private var context
    @State private var groups: [MergeCandidates.Group] = []
    @State private var loaded = false
    @State private var reload = 0

    var body: some View {
        List {
            if loaded && groups.isEmpty {
                ContentUnavailableView("같은 사람 후보가 없습니다", systemImage: "checkmark.circle")
                    .listRowBackground(Color.clear)
            }
            ForEach(groups) { group in
                if group.people.allSatisfy({ !$0.isGone }) {
                    Section {
                        card(group)
                    }
                }
            }
            if !groups.isEmpty {
                Section {
                } footer: {
                    FootnoteText("같은 이름 · 한글과 영문 이름 · 같은 휴대전화나 메일 · 성을 뺀 같은 소속의 이름으로 찾았습니다. 같은 사람이면 합치고, 아니면 모두 다른 사람을 누르세요. 다시 묻지 않습니다.")
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.ground)
        .navigationTitle("같은 사람 후보")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: reload) {
            let people = (try? PersonStore(context: context).allPeople()) ?? []
            groups = await MergeCandidates.find(in: people, distinct: DistinctPairs.load())
            loaded = true
        }
    }

    private func card(_ group: MergeCandidates.Group) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(group.people.count > 2 ? "\(group.people[0].name) 외 \(group.people.count - 1)명" : group.people.map(\.name).joined(separator: " · "))
                    .font(.scaled(17, weight: .semibold))
                    .foregroundStyle(Color.ink)
                Spacer(minLength: 8)
                Text("\(group.people.count)명").font(.scaled(14)).monospacedDigit().foregroundStyle(Color.muted)
            }
            Text(group.reasons.joined(separator: " · "))
                .font(.scaled(13, weight: .medium))
                .foregroundStyle(Color.accent)
            VStack(alignment: .leading, spacing: 6) {
                ForEach(group.people, id: \.uuid) { person in
                    Text(line(person))
                        .font(.scaled(14))
                        .foregroundStyle(Color.bodyText)
                        .readableLineLimit(1)
                }
            }
            AdaptiveStack(spacing: 12) {
                NavigationLink {
                    MergeChooseView(people: group.people, reasons: group.reasons) { _ in reload += 1 }
                } label: {
                    Text("합치기").font(.scaled(15, weight: .semibold)).tapTarget()
                }
                .buttonStyle(.bordered)
                .tint(Color.accent)
                Button {
                    DistinctPairs.add(all: group.people.map(\.uuid))
                    reload += 1
                } label: {
                    Text("모두 다른 사람").font(.scaled(15)).tapTarget()
                }
                .buttonStyle(.bordered)
                .tint(Color.muted)
                Spacer(minLength: 0)
            }
        }
        .padding(.vertical, 6)
    }

    /// 사람 한 줄 — 이름 · 소속(없으면 처음 만난 날 · 등록) · 기록 수.
    private func line(_ person: Person) -> String {
        let detail = person.subtitle ?? SameNameIndex.line(firstMet: person.firstMetDate, createdAt: person.createdAt)
        let count = (person.records ?? []).filter { !$0.isGone }.count
        return "\(person.name) · \(detail) · 기록 \(count)건"
    }
}
