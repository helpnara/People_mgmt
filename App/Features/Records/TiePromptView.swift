import Core
import SwiftData
import SwiftUI

/// 기록 저장 뒤 *서로 아는 사이로 넣을까요?* 를 묻는가 (이슈 162 · D-91). 기본 켬 · 이 기기에만 둔다.
enum TieQuestion {
    static let key = "askTiesOnRecordSave"

    static var isOn: Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? true
    }
}

/// 저장한 기록과 물을 쌍 — 창을 띄우는 값.
struct TiePrompt: Identifiable {
    let id = UUID()
    let record: Record
    let pairs: [(Person, Person)]
}

/// **기록 저장 뒤 아는 사이 묻기** (이슈 162 · D-91 · 2026-12-10 사용자).
///
/// 함께한 사람 가운데 아직 서로 아는 사이로 넣지 않은 쌍을 보여 주고, 고른 쌍만 넣는다. 처음엔 모두 고른 채.
/// 같은 자리에 있었다고 서로 아는 것은 아니라서 **자동으로 넣지 않는다** — 묻기만 한다. `이번엔 안 함` 은 다시 묻지 않는 것이 아니다
/// (다시 묻지 않는 것은 아는 사이 후보의 `아니요`).
struct TiePromptView: View {
    let pairs: [(Person, Person)]
    let onDone: () -> Void

    @Environment(\.modelContext) private var context
    @State private var chosen: Set<Int>
    @State private var errorMessage: String?

    init(pairs: [(Person, Person)], onDone: @escaping () -> Void) {
        self.pairs = pairs
        self.onDone = onDone
        _chosen = State(initialValue: Set(pairs.indices))
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(pairs.indices, id: \.self) { index in
                        Toggle(isOn: binding(index)) {
                            // 지운 사람은 읽지 않는다 (이슈 171) — 잇기(`link(pairs:)`)도 지운 쌍은 건너뛴다.
                            Text(pairs[index].0.isGone || pairs[index].1.isGone ? "지워진 사람" : "\(pairs[index].0.name) · \(pairs[index].1.name)")
                                .font(.scaled(16))
                                .foregroundStyle(Color.ink)
                        }
                        .tint(Color.accent)
                    }
                } header: {
                    if pairs.count > 3 {
                        HStack {
                            Text("\(pairs.count)쌍")
                            Spacer()
                            Button(chosen.count == pairs.count ? "모두 끄기" : "모두 고르기") {
                                chosen = chosen.count == pairs.count ? [] : Set(pairs.indices)
                            }
                            .font(.scaled(14))
                            .tint(Color.accent)
                        }
                    }
                } footer: {
                    FootnoteText("이 기록에 함께한 사람 가운데 아직 서로 아는 사이로 넣지 않은 쌍입니다. 같은 자리에 있었다고 서로 아는 것은 아니라서 자동으로 넣지 않습니다. 넣은 쌍은 사람 화면의 아는 사이와 관계도에 보입니다.")
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color.ground)
            .navigationTitle("서로 아는 사이인가요?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("이번엔 안 함", action: onDone)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(chosen.isEmpty ? "넣기" : "넣기 · \(chosen.count)쌍", action: link)
                        .disabled(chosen.isEmpty)
                }
            }
            .alert("넣지 못했습니다", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("닫기", role: .cancel) { onDone() }
            } message: {
                Text(errorMessage ?? "")
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func binding(_ index: Int) -> Binding<Bool> {
        Binding(get: { chosen.contains(index) }, set: { on in
            if on { chosen.insert(index) } else { chosen.remove(index) }
        })
    }

    private func link() {
        let picked = chosen.sorted().map { pairs[$0] }
        do {
            try PersonStore(context: context).link(pairs: picked)
            onDone()
        } catch {
            errorMessage = "\(error.localizedDescription) 기록은 저장되었습니다. 아는 사이는 사람 화면에서 다시 넣을 수 있습니다."
        }
    }
}
