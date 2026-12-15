import SwiftUI

/// **여러 줄 메모 칸** (이슈 178 · 2026-12-15 사용자 — *아이패드에서 기록 편집의 내용을 더 입력하려는데 엔터키가 먹히지 않는다*).
///
/// 전에는 `TextField(axis: .vertical)` 였다. 그 칸은 화면 자판에서는 Return 이 줄바꿈이지만, **아이패드에 붙인 자판(하드웨어 키보드)**
/// 에서는 Return 이 줄바꿈이 아니라 "입력 끝" 으로 쓰여 줄이 바뀌지 않았다(Option + Return 이어야 바뀐다). `TextEditor` 는 어느 자판에서든
/// Return 이 줄바꿈이다. 비었을 때 보이는 안내 글은 직접 얹는다. 칸은 글만큼 자란다(목록 줄 안).
struct NoteEditor: View {
    let placeholder: String
    @Binding var text: String
    /// 비어 있어도 보일 높이(줄 수).
    var minLines: Int = 3
    var identifier: String?

    var body: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(placeholder)
                    .foregroundStyle(Color.faint)
                    // `TextEditor` 안쪽 여백만큼 — 안내 글과 커서가 같은 자리에서 시작한다.
                    .padding(.top, 8)
                    .padding(.leading, 5)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            TextEditor(text: $text)
                .scrollContentBackground(.hidden)
                .frame(minHeight: Font.scaledLength(22) * CGFloat(minLines))
                .accessibilityLabel(placeholder)
                .accessibilityIdentifier(identifier ?? placeholder)
        }
        // 목록 줄의 왼쪽 여백과 글 시작을 다른 칸(TextField)에 맞춘다.
        .padding(.leading, -5)
    }
}
