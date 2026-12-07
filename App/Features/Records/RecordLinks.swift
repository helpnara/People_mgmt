import Core
import SwiftData
import SwiftUI

/// **기록 목록 창** (1.1.19 · 이슈 161) — `모두 보기` 로 여는 창. 줄은 최근 기록과 같은 모양이고 누르면 이 창 안에서 그 기록으로 넘어간다.
/// 넘겨받은 차례 그대로 그린다 — 본문에서 저장소를 읽지 않는다.
struct RecordListSheet: View {
    let title: String
    let records: [Record]

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(records) { record in
                        if !record.isGone {
                            NavigationLink(value: record) {
                                RecentRecordRow(record: record)
                            }
                        }
                    }
                } header: {
                    Text("\(records.count)건")
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color.ground)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기") { dismiss() }
                }
            }
            .appDestinations()
        }
    }
}

/// **기록에서 이어 보기** (1.1.19 · 이슈 161 · 2026-12-08 사용자) — 기록 상세 아래 두 칸.
/// `같은 장소의 다른 기록`(장소 글자가 같은 기록) · `○○과 다른 만남`(이 기록의 함께한 사람이 모두 든 다른 기록).
/// 각 5건 + `모두 보기 · n건`. 늦은 날짜부터 · 안 만난 약속은 뺀다. 기록 상세가 나타날 때 한 번 읽는다(본문에서 읽지 않는다).
struct RecordLinks {
    var samePlace: [Record] = []
    var withSame: [Record] = []
    var withSameTitle = ""

    static let shown = 5

    @MainActor
    static func load(for record: Record, in context: ModelContext) -> RecordLinks {
        var links = RecordLinks()
        guard !record.isGone else { return links }
        let me = record.uuid
        // 같은 장소 — 장소 글자가 그대로 같은 기록.
        let place = (record.location ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !place.isEmpty {
            let wanted: String? = record.location
            let descriptor = FetchDescriptor<Record>(predicate: #Predicate<Record> { $0.location == wanted && $0.didNotMeet == false })
            links.samePlace = newestFirst(((try? context.fetch(descriptor)) ?? []).filter { !$0.isGone && $0.uuid != me })
        }
        // 이 사람들과의 다른 만남 — 함께한 사람(나 빼고)이 모두 든 다른 기록.
        let companions = NameSort.sorted((record.participants ?? []).filter { !$0.isGone && !$0.isMe },
                                         name: \.name, createdAt: \.createdAt)
        if let first = companions.first {
            let ids = Set(companions.map(\.uuid))
            let found = (first.records ?? []).filter { other in
                guard !other.isGone, other.uuid != me, !other.didNotMeet else { return false }
                return ids.isSubset(of: Set((other.participants ?? []).map(\.uuid)))
            }
            links.withSame = newestFirst(found)
            links.withSameTitle = companions.count == 1
                ? "\(first.name)\(Josa.gwaWa(first.name)) 다른 만남"
                : "이 \(companions.count)명과 다른 만남"
        }
        return links
    }

    static func newestFirst(_ records: [Record]) -> [Record] {
        records.sorted {
            TimelineSort.areInIncreasingOrder((occurredAt: $0.occurredAt, minute: $0.occurredMinute, createdAt: $0.createdAt),
                                              (occurredAt: $1.occurredAt, minute: $1.occurredMinute, createdAt: $1.createdAt))
        }
    }
}

/// 이어 보기 한 칸 — 5건 + `모두 보기 · n건`(누르면 `onMore`).
struct RecordLinkSection: View {
    let records: [Record]
    let title: String
    let id: String
    let onMore: () -> Void

    var body: some View {
        Section {
            ForEach(records.prefix(RecordLinks.shown)) { other in
                if !other.isGone {
                    NavigationLink(value: other) {
                        RecentRecordRow(record: other)
                    }
                }
            }
            if records.count > RecordLinks.shown {
                Button(action: onMore) {
                    Label("모두 보기 · \(records.count)건", systemImage: "list.bullet")
                        .font(.scaled(15))
                        .foregroundStyle(Color.accent)
                }
                .accessibilityIdentifier(id + "More")
            }
        } header: {
            Text(title)
                .accessibilityIdentifier(id)
        }
    }
}

/// **함께 자주 있던 사람** (1.1.19 · 이슈 161) — 사람 상세 타임라인 위 칩. 이 사람의 기록에 함께 든 사람(나 빼고)을 많은 차례로 여덟.
/// 누르면 둘이 함께한 기록 창(`SharedRecordsSheet`) — 거기서 사람을 더 고를 수 있다.
struct CompanionItem: Identifiable {
    let person: Person
    let count: Int
    var id: UUID { person.uuid }
}

struct CompanionChips: View {
    let companions: [CompanionItem]
    let onPick: (Person) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Image(systemName: "person.2")
                    .font(.scaled(13))
                    .foregroundStyle(Color.muted)
                    .accessibilityHidden(true)
                ForEach(companions) { item in
                    Button {
                        onPick(item.person)
                    } label: {
                        Chip(text: "\(item.person.name)\(Josa.gwaWa(item.person.name)) 함께 · \(item.count)")
                            .tapTarget()
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
        .accessibilityIdentifier("companionChips")
    }

    static let limit = 8

    /// 이 사람의 기록에 함께 든 사람과 횟수 — 많은 차례 · 같으면 이름 차례. 지운 사람 · 나 · 이 사람은 뺀다.
    static func companions(of person: Person, in records: [Record]) -> [CompanionItem] {
        var counts: [UUID: Int] = [:]
        var people: [UUID: Person] = [:]
        for record in records {
            for other in record.participants ?? [] where !other.isGone && !other.isMe && other.uuid != person.uuid {
                counts[other.uuid, default: 0] += 1
                people[other.uuid] = other
            }
        }
        let byName = NameSort.sorted(Array(people.values), name: \.name, createdAt: \.createdAt)
        let order = Dictionary(byName.enumerated().map { ($0.element.uuid, $0.offset) }, uniquingKeysWith: { a, _ in a })
        return byName
            .sorted {
                let l = counts[$0.uuid] ?? 0, r = counts[$1.uuid] ?? 0
                return l != r ? l > r : (order[$0.uuid] ?? 0) < (order[$1.uuid] ?? 0)
            }
            .prefix(limit)
            .map { CompanionItem(person: $0, count: counts[$0.uuid] ?? 0) }
    }
}

/// **함께한 기록** (1.1.19 · 이슈 161) — 사람 상세에서 `○○과 함께` 를 누르면. 고른 사람이 **모두** 함께한 이 사람의 기록을 늦은 날짜부터.
/// 위 칩으로 사람을 더 고르거나 뺀다(한 사람의 기록만 보므로 본문에서 걸러도 가볍다).
struct SharedRecordsSheet: View {
    let anchor: Person
    let candidates: [Person]

    @State private var selected: Set<UUID>
    @Environment(\.dismiss) private var dismiss

    init(anchor: Person, candidates: [Person], initial: Person) {
        self.anchor = anchor
        self.candidates = candidates
        _selected = State(initialValue: [initial.uuid])
    }

    private var records: [Record] {
        guard !selected.isEmpty, !anchor.isGone else { return [] }
        return RecordStore.timeline(of: anchor).filter { record in
            !record.didNotMeet && selected.isSubset(of: Set((record.participants ?? []).map(\.uuid)))
        }
    }

    private var title: String {
        let names = candidates.filter { selected.contains($0.uuid) }.map(\.name)
        return names.isEmpty ? "함께한 기록" : ([anchor.name] + names).joined(separator: " · ")
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(candidates) { other in
                                let isOn = selected.contains(other.uuid)
                                Button {
                                    if isOn { selected.remove(other.uuid) } else { selected.insert(other.uuid) }
                                } label: {
                                    Chip(text: other.name, selected: isOn)
                                        .tapTarget()
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(isOn ? .isSelected : [])
                            }
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                } footer: {
                    Text("고른 사람이 모두 함께한 기록입니다. 사람을 더 고르거나 뺄 수 있습니다.")
                }
                Section {
                    let found = records
                    if selected.isEmpty {
                        Text("함께한 사람을 하나 이상 고르세요.")
                            .font(.scaled(15))
                            .foregroundStyle(Color.muted)
                    } else if found.isEmpty {
                        Text("모두 함께한 기록이 없습니다.")
                            .font(.scaled(15))
                            .foregroundStyle(Color.muted)
                    }
                    ForEach(found) { record in
                        NavigationLink(value: record) {
                            RecentRecordRow(record: record)
                        }
                    }
                } header: {
                    Text("함께한 기록 \(records.count)건")
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color.ground)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기") { dismiss() }
                }
            }
            .appDestinations()
        }
    }
}
