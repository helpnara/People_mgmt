import Foundation

/// **찾기 결과의 글 조각** (1.1.19 · 이슈 158 · 2026-12-07 사용자) — 결과 줄에서 눌러 들어가지 않고도 무엇이 걸렸는지 보이게.
///
/// - 줄바꿈 · 빈칸을 한 칸으로 모은 글이 `width`(30) 자 안이면 그대로.
/// - 길면 걸린 자리 앞 10자부터 `width` 자를 자르고, 잘린 쪽에 `…`. 끝에 가까우면 끝에서 `width` 자.
/// - 걸린 자리는 접은 글(`TextNormalization.folded`)에서 찾는다 — 접어도 글자 수가 같을 때만. 못 찾으면(초성으로 걸림 · 글자 수가 달라짐) 앞에서부터.
/// - 글자 수는 유니코드 스칼라로 센다 — 파이썬 정답표 `search_snippet` 과 같다.
public enum SearchSnippet {
    public static let width = 30
    public static let lead = 10

    /// `term` 은 접은 검색어(`SearchQuery.Term.text`).
    public static func make(_ raw: String, term: String, width: Int = width) -> String {
        let text = TextNormalization.collapsedSpaces(TextNormalization.normalized(raw))
        let scalars = Array(text.unicodeScalars)
        guard scalars.count > width else { return text }
        let folded = Array(TextNormalization.folded(text).unicodeScalars)
        let wanted = Array(term.unicodeScalars)
        var position = 0
        if folded.count == scalars.count, !wanted.isEmpty, wanted.count <= folded.count {
            for index in 0...(folded.count - wanted.count) where Array(folded[index..<index + wanted.count]) == wanted {
                position = index
                break
            }
        }
        var start = max(0, position - lead)
        if start + width > scalars.count { start = scalars.count - width }
        let end = start + width
        var out = String.UnicodeScalarView()
        out.append(contentsOf: scalars[start..<end])
        return (start > 0 ? "…" : "") + String(out) + (end < scalars.count ? "…" : "")
    }
}
