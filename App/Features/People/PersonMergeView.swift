import Core
import SwiftData
import SwiftUI

/// `다른 사람임` 한 같은 이름 쌍 (이슈 164 · D-91) — 다시 묻지 않는다. 이 기기에만 둔다(사람 · 기록이 아니라 앱의 기억).
enum DistinctPairs {
    private static let key = "distinctSameNamePairs"

    static func load() -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
    }

    static func add(_ a: UUID, _ b: UUID) {
        var stored = UserDefaults.standard.stringArray(forKey: key) ?? []
        let pair = AcquaintanceSuggestions.pairKey(a, b)
        guard !stored.contains(pair) else { return }
        stored.append(pair)
        UserDefaults.standard.set(stored, forKey: key)
    }
}

/// **같은 이름인 사람** (이슈 164 · D-91) — 띄어쓰기 · 대소문자만 다른 이름(`PersonStore.sameNameKey`)끼리 짝을 짓는다.
/// `다른 사람임` 한 쌍은 뺀다. 먼저 등록한 사람이 앞.
enum SameNamePairs {
    static func find(in people: [Person], distinct: Set<String>) -> [(Person, Person)] {
        var groups: [String: [Person]] = [:]
        for person in people where !person.isGone && !person.isMe {
            let key = PersonStore.sameNameKey(person.name)
            guard !key.isEmpty else { continue }
            groups[key, default: []].append(person)
        }
        var pairs: [(Person, Person)] = []
        for key in groups.keys.sorted() {
            let members = (groups[key] ?? []).sorted {
                $0.createdAt != $1.createdAt ? $0.createdAt < $1.createdAt : $0.uuid.uuidString < $1.uuid.uuidString
            }
            guard members.count > 1 else { continue }
            for i in members.indices {
                for j in members.indices where j > i {
                    guard !distinct.contains(AcquaintanceSuggestions.pairKey(members[i].uuid, members[j].uuid)) else { continue }
                    pairs.append((members[i], members[j]))
                }
            }
        }
        return pairs
    }

    /// 같은 이름이 둘 이상인 사람 (`다른 사람임` 과 상관없이) — 목록 · 고르기에서 구분 표시를 붙일 사람.
    static func ids(in people: [Person]) -> Set<UUID> {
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

/// 두 사람을 견주는 줄 — 소속 · 처음 만난 날 · 기록 수 · 마지막 기록.
struct PersonCompareRow: View {
    let person: Person
    var selected = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                .font(.scaled(20))
                .foregroundStyle(selected ? Color.accent : Color.muted)
            VStack(alignment: .leading, spacing: 4) {
                Text(person.name)
                    .font(.scaled(17, weight: .semibold))
                    .foregroundStyle(Color.ink)
                Text(person.subtitle ?? "소속 없음")
                    .font(.scaled(14))
                    .foregroundStyle(Color.muted)
                Text(details)
                    .font(.scaled(13))
                    .foregroundStyle(Color.muted)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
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

/// **사람 합치기** (이슈 164 · D-91 · 2026-12-10 사용자).
///
/// 남길 사람을 고르면 다른 사람의 기록 · 아는 사이 · 소개 · 기념일 · 다음에 이야기할 것이 옮겨 가고 그 사람은 지워진다.
/// 칸은 남길 사람 값이 먼저이고 빈 칸만 채운다. **되돌릴 수 없어** 확인 창을 한 번 더 띄운다.
/// `second` 가 없으면(사람 상세 메뉴에서 열 때) 먼저 합칠 사람을 고른다. 끝나면 스스로 닫고 남긴 사람을 알린다.
struct MergePeopleView: View {
    let first: Person
    @State var second: Person?
    var onDone: (Person) -> Void = { _ in }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var keepFirst = true
    @State private var summary: PersonStore.MergeSummary?
    @State private var candidates: [Person] = []
    @State private var confirming = false
    @State private var errorMessage: String?

    private var store: PersonStore { PersonStore(context: context) }

    var body: some View {
        // 지워진 객체를 다시 그리지 않는다 (CLAUDE.md · 느린 부자 189번).
        if first.isGone || (second?.isGone ?? false) {
            ContentUnavailableView("합친 사람입니다", systemImage: "person.2.slash")
        } else {
            content
        }
    }

    private var content: some View {
        List {
            Section {
                choice(first, keep: true)
                if let second {
                    choice(second, keep: false)
                }
                NavigationLink {
                    PersonPickerView(people: candidates, selection: $second, title: "합칠 사람")
                } label: {
                    Label(second == nil ? "합칠 사람 고르기" : "다른 사람으로 바꾸기", systemImage: "person.crop.circle.badge.questionmark")
                        .font(.scaled(15))
                }
            } header: {
                Text("남길 사람을 고르세요")
            } footer: {
                FootnoteText("남길 사람의 칸 값은 그대로 두고, 빈 칸만 다른 사람의 값으로 채웁니다. 다른 사람은 합친 뒤 지워집니다.")
            }
            if let summary, second != nil {
                Section {
                    LabeledContent("옮겨 갈 기록") { Text("\(summary.records)건").monospacedDigit() }
                    LabeledContent("옮겨 갈 아는 사이") { Text("\(summary.ties)명").monospacedDigit() }
                    if !summary.filled.isEmpty {
                        LabeledContent("채울 빈 칸") { Text(summary.filled.joined(separator: " · ")).multilineTextAlignment(.trailing) }
                    }
                    if !summary.appended.isEmpty {
                        LabeledContent("이어 붙일 칸") { Text(summary.appended.joined(separator: " · ")).multilineTextAlignment(.trailing) }
                    }
                } header: {
                    Text("합치면")
                } footer: {
                    FootnoteText("태그는 합치고, 남길 사람에게 이미 다른 번호 · 메일이 있으면 기타 연락에 한 줄로 남깁니다.")
                }
                .font(.scaled(15))
                Section {
                    Button {
                        confirming = true
                    } label: {
                        Text("합치기")
                            .font(.scaled(16, weight: .semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .tint(Color.accent)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.ground)
        .navigationTitle("사람 합치기")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            candidates = PersonStore.sorted(((try? store.allPeople()) ?? []).filter { $0 !== first && !$0.isGone }, by: .name)
        }
        .task(id: SummaryKey(keepFirst: keepFirst, second: second?.uuid)) {
            guard let pair = pair else { summary = nil; return }
            summary = store.mergeSummary(removing: pair.removed, into: pair.kept)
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

    private struct SummaryKey: Hashable {
        let keepFirst: Bool
        let second: UUID?
    }

    private var pair: (kept: Person, removed: Person)? {
        guard let second else { return nil }
        return keepFirst ? (first, second) : (second, first)
    }

    private func choice(_ person: Person, keep: Bool) -> some View {
        Button {
            keepFirst = keep
        } label: {
            PersonCompareRow(person: person, selected: keepFirst == keep)
        }
        .buttonStyle(.plain)
    }

    private var confirmText: String {
        guard let pair else { return "" }
        let kept = pair.kept.name, removed = pair.removed.name
        return "'\(removed)'\(Josa.eulReul(removed)) '\(kept)'에 합치고 지웁니다. 기록 \(summary?.records ?? 0)건 · 아는 사이 \(summary?.ties ?? 0)명이 옮겨 갑니다. 되돌릴 수 없습니다."
    }

    private func merge() {
        guard let pair else { return }
        let kept = pair.kept
        do {
            try store.merge(pair.removed, into: kept)
            dismiss()
            onDone(kept)
        } catch {
            errorMessage = "\(error.localizedDescription) 기기 저장 공간이 부족하지 않은지 확인한 뒤 다시 시도해 주세요."
        }
    }
}

/// **같은 이름인 사람 확인** (이슈 164 · D-91) — 홈 `확인할 것` 에서 들어온다. 쌍마다 둘을 나란히 보고
/// `합치기` 또는 `다른 사람임`(다시 묻지 않음). 목록은 들어올 때와 합친 뒤 다시 센다 — 본문에서 세지 않는다.
struct SameNameReviewView: View {
    @Environment(\.modelContext) private var context
    @State private var pairs: [(Person, Person)] = []
    @State private var loaded = false
    @State private var reload = 0

    var body: some View {
        List {
            if loaded && pairs.isEmpty {
                ContentUnavailableView("같은 이름인 사람이 없습니다", systemImage: "checkmark.circle")
                    .listRowBackground(Color.clear)
            }
            ForEach(pairs.indices, id: \.self) { index in
                let pair = pairs[index]
                if !pair.0.isGone && !pair.1.isGone {
                    Section {
                        PersonCompareRow(person: pair.0)
                        PersonCompareRow(person: pair.1)
                        HStack(spacing: 12) {
                            NavigationLink {
                                MergePeopleView(first: pair.0, second: pair.1) { _ in reload += 1 }
                            } label: {
                                Text("합치기").font(.scaled(15, weight: .semibold))
                            }
                            .buttonStyle(.bordered)
                            .tint(Color.accent)
                            Button {
                                DistinctPairs.add(pair.0.uuid, pair.1.uuid)
                                reload += 1
                            } label: {
                                Text("다른 사람임").font(.scaled(15))
                            }
                            .buttonStyle(.bordered)
                            .tint(Color.muted)
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
            if !pairs.isEmpty {
                Section {
                } footer: {
                    FootnoteText("띄어쓰기 · 대소문자만 다른 같은 이름끼리 모았습니다. 같은 사람이면 합치고, 동명이인이면 다른 사람임을 누르세요. 다른 사람임은 다시 묻지 않습니다.")
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.ground)
        .navigationTitle("같은 이름인 사람")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: reload) {
            let people = (try? PersonStore(context: context).allPeople()) ?? []
            pairs = SameNamePairs.find(in: people, distinct: DistinctPairs.load())
            loaded = true
        }
    }
}
