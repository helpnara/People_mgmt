import Core
import SwiftUI

/// **올해 기록 모두 보기** (1.1.19 · 이슈 156 · 2026-12-07 사용자) — 홈 `최근 기록` 아래 `올해 모두 보기 · n건` 을 누르면.
/// 올해 1월 1일부터 오늘까지의 기록을 **날짜가 늦은 것부터**, 달마다 묶어(최근 달이 위). 줄은 최근 기록과 같은 모양이고
/// 누르면 창을 닫고 그 기록을 연다(`onOpen`). 기록은 부르는 쪽이 열 때 한 번 읽어 넘긴다 — 본문에서 읽지 않는다.
struct ThisYearRecordsView: View {
    let year: Int
    let records: [Record]
    let onOpen: (Record) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if groups.isEmpty {
                    Text("올해 적은 기록이 아직 없습니다.")
                        .font(.scaled(15))
                        .foregroundStyle(Color.muted)
                }
                ForEach(groups, id: \.key) { group in
                    Section {
                        ForEach(group.records) { record in
                            Button {
                                onOpen(record)
                            } label: {
                                HStack {
                                    RecentRecordRow(record: record)
                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.right")
                                        .font(.scaled(13, weight: .semibold))
                                        .foregroundStyle(Color.faint)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    } header: {
                        Text("\(group.month)월 · \(group.records.count)건")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(.custom(24))
            .scrollContentBackground(.hidden)
            .background(Color.ground)
            .navigationTitle("\(String(year))년 기록")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기") { dismiss() }
                }
            }
        }
    }

    private struct MonthGroup {
        let key: Int
        let month: Int
        let records: [Record]
    }

    /// 달마다 — 넘겨받은 차례(날짜가 늦은 것부터) 그대로.
    private var groups: [MonthGroup] {
        let calendar = Calendar.current
        var result: [MonthGroup] = []
        for record in records where !record.isGone {
            let parts = calendar.dateComponents([.year, .month], from: record.occurredAt)
            let month = parts.month ?? 1
            let key = (parts.year ?? 0) * 100 + month
            if let last = result.last, last.key == key {
                result[result.count - 1] = MonthGroup(key: key, month: month, records: last.records + [record])
            } else {
                result.append(MonthGroup(key: key, month: month, records: [record]))
            }
        }
        return result
    }
}
