import Core
import SwiftData
import SwiftUI

// MARK: - 소속 이력 (15판 · 이슈 182 · D-98 · 2026-12-22 사용자 — 조직개편 · 인사이동 · 이직)
//
// 지금 소속 · 직무는 사람의 칸(`organization` · `role`) 그대로다. 그것을 바꿀 때 **예전 값**을 `CareerEntry` 한 줄로 남긴다.
// 바뀐 날은 처음 만난 날처럼 정밀도를 고른다(날짜 · 월 · 연도). 사유는 칩(이직 · 인사이동 · 조직개편 · 승진 · 기타 · `Core.CareerReason`).
// 만남이 아니라 만남 수 · 마지막 기록 · 관계 지표에는 들지 않는다.

/// 남길 이력 한 줄 — 사람 편집이 저장할 때 묻는 창이 채운다.
struct CareerDraft {
    var organization: String
    var role: String
    var hasDate = true
    var changedAt = Date()
    var precision = DatePrecision.month
    var reason: String?
    var note = ""
}

extension PersonStore {
    /// 사람을 고치면서 지난 소속을 이력으로 남긴다 — **한 번에 저장**. 실패하면 둘 다 남지 않는다(새로 넣은 줄은 `rollback()` 이 거둔다).
    func apply(_ draft: PersonDraft, to person: Person, career: CareerDraft?) throws {
        if let career, !person.isGone {
            let entry = CareerEntry(
                organization: TextNormalization.nilIfEmpty(career.organization).map { String($0.prefix(Limits.organization)) },
                role: TextNormalization.nilIfEmpty(career.role).map { String($0.prefix(Limits.role)) },
                changedAt: career.hasDate ? ApproximateDate.noon(of: career.changedAt, precision: career.precision, calendar: .current) : nil,
                changedPrecision: career.hasDate ? career.precision.rawValue : 0,
                reason: career.reason,
                note: TextNormalization.nilIfEmpty(career.note).map { String($0.prefix(Limits.keyNote)) })
            context.insert(entry)
            entry.person = person
        }
        try apply(draft, to: person)
    }

    /// 이력 한 줄을 지운다 — 부르는 화면이 먼저 확인을 받는다.
    func deleteCareer(_ entry: CareerEntry) throws {
        guard !entry.isGone else { return }
        let person = entry.person
        context.delete(entry)
        person?.updatedAt = Date()
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}

extension SchemaV15.Person {
    /// 소속 이력 — 바뀐 날이 늦은 것부터(날을 모르는 줄은 맨 뒤 · 그다음 남긴 차례).
    var sortedCareerEntries: [CareerEntry] {
        (careerEntries ?? []).filter { !$0.isGone }.sorted { a, b in
            switch (a.changedAt, b.changedAt) {
            case let (x?, y?) where x != y: return x > y
            case (.some, nil): return true
            case (nil, .some): return false
            default: return a.createdAt > b.createdAt
            }
        }
    }

    /// 찾기가 볼 지난 소속 · 직무 — ` · ` 로 이은 글. 없으면 nil.
    var pastOrganizationsText: String? {
        let parts = sortedCareerEntries.compactMap { entry -> String? in
            let line = [entry.organization, entry.role].compactMap { TextNormalization.nilIfEmpty($0 ?? "") }.joined(separator: " ")
            return line.isEmpty ? nil : line
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

extension SchemaV15.CareerEntry {
    /// `느린상회 · 팀장` — 둘 다 비면 `소속 없음`.
    var title: String {
        let parts = [organization, role].compactMap { TextNormalization.nilIfEmpty($0 ?? "") }
        return parts.isEmpty ? "소속 없음" : parts.joined(separator: " · ")
    }

    /// `2026년 12월 · 이직` — 바뀐 날 · 사유 중 있는 것만. 타임라인의 `소속 바뀜` 줄이 쓴다.
    /// 날짜까지 고른 날도 보인다(이슈 185 — 전에는 월 · 연도만 보였다).
    var detail: String? {
        let date = changedAt.map { $0.shown(precision: changedPrecision, style: .long) }
        let parts = [date, CareerReason.label(for: reason)].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// 바뀐 날의 **바로 앞** — 예전 소속이 이어진 마지막 때. 월까지면 앞 달, 연도만이면 앞 해, 날짜까지면 앞 날.
    var lastDayText: String? {
        guard let changedAt else { return nil }
        let precision = DatePrecision.of(changedPrecision)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let before: Date?
        switch precision {
        case .day: before = Calendar.current.date(byAdding: .day, value: -1, to: changedAt)
        case .month: before = utc.date(byAdding: .month, value: -1, to: changedAt)
        case .year: before = utc.date(byAdding: .year, value: -1, to: changedAt)
        }
        return before.map { $0.shown(precision: changedPrecision, style: .long) }
    }
}

/// **소속 이력 칸의 한 줄** (이슈 185 · 2026-12-27 사용자 — *12월까지는 예전 자리, 1월부터 새 자리인데 날짜가 예전 소속 아래에 붙어 잘못 읽힌다*).
///
/// 이력 한 줄(`CareerEntry`)은 **예전 소속**과 **그것이 바뀐 날 · 사유 · 메모**를 든다. 바뀐 날은 새 소속이 시작된 날이므로
/// 날 · 사유 · 메모는 **새 소속 줄**에 `…부터` 로, 예전 소속 줄에는 그 앞 때를 `…까지` 로 적는다.
/// 바뀐 날이 아직 오지 않았으면 새 소속은 `예정`, 예전 소속이 `지금` 이다 — 이름 아래 한 줄(`Person.subtitle`)도 그날까지 예전 소속.
struct CareerRow: Identifiable {
    let id: String
    let title: String
    /// `지금` · `예정` — 없으면 nil.
    let badge: String?
    /// `2024년 3월 ~ 2026년 12월 · 승진` · `2026년 12월까지` · `2027년 1월부터 · 조직개편`.
    let detail: String?
    let note: String?
    /// 밀어서 지울 이력 — 맨 위(사람의 소속 칸) 줄은 nil.
    let entry: CareerEntry?

    static func rows(of person: Person, now: Date = Date()) -> [CareerRow] {
        let entries = person.sortedCareerEntries
        guard !entries.isEmpty else { return [] }
        // 바뀌는 날이 아직 오지 않은 이력(늦은 것부터라 앞쪽에 모인다) — 그 가운데 가장 이른 것의 예전 소속이 지금이고, 그 위는 예정.
        let pending = entries.prefix { ($0.changedAt ?? .distantPast) > now }.count
        func line(start: CareerEntry?, end: CareerEntry?) -> String? {
            let from = start?.changedAt.map { $0.shown(precision: start?.changedPrecision ?? 0, style: .long) }
            let until = end?.lastDayText
            let period: String?
            switch (from, until) {
            case let (from?, until?): period = from + " ~ " + until
            case let (from?, nil): period = from + "부터"
            case let (nil, until?): period = until + "까지"
            default: period = nil
            }
            let parts = [period, CareerReason.label(for: start?.reason)].compactMap { $0 }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        }
        var rows = [CareerRow(id: "now", title: person.fieldSubtitle ?? "소속 없음", badge: pending > 0 ? "예정" : "지금",
                              detail: line(start: entries[0], end: nil),
                              note: TextNormalization.nilIfEmpty(entries[0].note ?? ""), entry: nil)]
        for (index, entry) in entries.enumerated() {
            let older = index + 1 < entries.count ? entries[index + 1] : nil
            rows.append(CareerRow(id: entry.uuid.uuidString, title: entry.title,
                                  badge: index + 1 < pending ? "예정" : (index + 1 == pending ? "지금" : nil),
                                  detail: line(start: older, end: entry),
                                  note: TextNormalization.nilIfEmpty(older?.note ?? ""), entry: entry))
        }
        return rows
    }
}

// MARK: - 저장할 때 묻는 창

/// **예전 소속을 이력으로 남길까요?** — 사람 편집에서 소속 · 직무를 바꾸고 저장하면 뜬다. `남기기` 면 이력과 함께,
/// `이력 없이 저장` 이면 칸만 고친다(오타 고침 같은 때). 바뀐 날 · 사유 · 한 줄 메모는 모두 고르지 않아도 된다.
struct CareerPromptView: View {
    @State var career: CareerDraft
    let newTitle: String
    let onSave: (CareerDraft?) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("예전") {
                        Text([career.organization, career.role].filter { !$0.isEmpty }.joined(separator: " · "))
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("지금") {
                        Text(newTitle).multilineTextAlignment(.trailing)
                    }
                } footer: {
                    FootnoteText("남기면 사람 화면의 소속 이력과 타임라인에 보이고, 지난 소속으로도 찾을 수 있습니다.")
                }
                Section {
                    Toggle("날짜 넣기", isOn: $career.hasDate)
                    if career.hasDate {
                        PrecisionPicker(selection: $career.precision)
                        ApproxDateField("날짜", date: $career.changedAt, precision: career.precision)
                    }
                } header: {
                    Text("바뀐 날")
                } footer: {
                    FootnoteText("새 소속이 시작되는 날입니다. 앞날이면 그날까지 예전 소속으로 보입니다.")
                }
                Section("사유") {
                    WrapLayout(spacing: 8) {
                        ForEach(CareerReason.all) { reason in
                            Button {
                                career.reason = career.reason == reason.key ? nil : reason.key
                            } label: {
                                Chip(text: reason.label, selected: career.reason == reason.key)
                                    .tapTarget()
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    TextField("한 줄 메모 (선택)", text: $career.note)
                        .limited($career.note, to: Limits.keyNote)
                }
                Section {
                    Button {
                        onSave(career)
                        dismiss()
                    } label: {
                        Text("이력으로 남기고 저장")
                            .font(.scaled(16, weight: .semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .tint(Color.accent)
                    Button {
                        onSave(nil)
                        dismiss()
                    } label: {
                        Text("이력 없이 저장")
                            .font(.scaled(15))
                            .frame(maxWidth: .infinity)
                    }
                    .tint(Color.muted)
                }
            }
            .navigationTitle("예전 소속을 남길까요?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { dismiss() }
                }
            }
        }
    }
}

// MARK: - 사람 상세의 칸

/// 사람 상세 `소속 이력` 칸 — 지금 소속이 맨 위, 지난 소속이 그 아래 최근부터. 이력이 없으면 칸이 없다.
/// 줄을 왼쪽으로 밀어 지운다(확인 창을 먼저 · CLAUDE.md 삭제 규칙).
struct CareerHistorySection: View {
    let person: Person

    @Environment(\.modelContext) private var context
    @State private var removing: CareerEntry?
    @State private var errorMessage: String?

    var body: some View {
        let rows = CareerRow.rows(of: person)
        if !rows.isEmpty {
            Section {
                ForEach(rows) { row in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(row.title)
                            .font(.scaled(16, weight: row.entry == nil ? .medium : .regular))
                            .foregroundStyle(row.entry == nil ? Color.ink : Color.bodyText)
                        if row.badge != nil || row.detail != nil {
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                if let badge = row.badge {
                                    Text(badge).foregroundStyle(Color.accent)
                                }
                                if row.badge != nil, row.detail != nil {
                                    Text("·").foregroundStyle(Color.faint).accessibilityHidden(true)
                                }
                                if let detail = row.detail {
                                    Text(detail).foregroundStyle(Color.muted)
                                }
                            }
                            .font(.scaled(13))
                        }
                        if let note = row.note {
                            Text(note)
                                .font(.scaled(13))
                                .foregroundStyle(Color.muted)
                        }
                    }
                    .padding(.vertical, 2)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if let entry = row.entry {
                            Button {
                                removing = entry
                            } label: {
                                Label("삭제", systemImage: "trash")
                            }
                            .tint(Color.danger)
                        }
                    }
                }
            } header: {
                Text("소속 이력")
            }
            .confirmationDialog("이력 한 줄 지우기", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                                titleVisibility: .hidden, presenting: removing) { entry in
                Button("삭제", role: .destructive) {
                    do {
                        try PersonStore(context: context).deleteCareer(entry)
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
                Button("취소", role: .cancel) {}
            } message: { entry in
                Text("\(entry.title) 이력을 지웁니다. 사람의 소속 칸은 그대로입니다.")
            }
            .alert("지우지 못했습니다", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("닫기", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }
}

// MARK: - 타임라인에 끼우기

/// 타임라인 한 줄 — 기록이거나, 소속이 바뀐 때(이슈 182).
enum TimelineItem: Identifiable {
    case record(Record)
    case career(CareerEntry)

    var id: String {
        switch self {
        case .record(let record): return "r-" + record.uuid.uuidString
        case .career(let entry): return "c-" + entry.uuid.uuidString
        }
    }

    /// 기록(이미 늦은 것부터)의 차례를 그대로 두고, 바뀐 날이 있는 이력을 그 날짜 자리에 끼운다. 같은 날이면 기록이 먼저.
    static func merge(_ records: [Record], careers: [CareerEntry]) -> [TimelineItem] {
        let dated = careers.filter { $0.changedAt != nil }.sorted { ($0.changedAt ?? .distantPast) > ($1.changedAt ?? .distantPast) }
        guard !dated.isEmpty else { return records.map { .record($0) } }
        var result: [TimelineItem] = []
        var index = 0
        for record in records {
            while index < dated.count, let at = dated[index].changedAt, at > record.occurredAt {
                result.append(.career(dated[index]))
                index += 1
            }
            result.append(.record(record))
        }
        while index < dated.count {
            result.append(.career(dated[index]))
            index += 1
        }
        return result
    }
}

/// 타임라인의 `소속 바뀜` 줄 — 누르지 않는 표시. 그림은 타임라인과 같은 SF Symbols 계열.
struct CareerMarkerRow: View {
    let entry: CareerEntry

    var body: some View {
        if entry.isGone {
            EmptyView()
        } else {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "arrow.triangle.swap")
                    .font(.scaled(15))
                    .foregroundStyle(Color.muted)
                    .frame(width: Font.scaledLength(22))
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 3) {
                    if let detail = entry.detail {
                        Text(detail)
                            .font(.scaled(13))
                            .foregroundStyle(Color.muted)
                    }
                    Text("소속 바뀜 — 예전 \(entry.title)")
                        .font(.scaled(15))
                        .foregroundStyle(Color.bodyText)
                }
            }
            .padding(.vertical, 2)
            .accessibilityElement(children: .combine)
        }
    }
}
