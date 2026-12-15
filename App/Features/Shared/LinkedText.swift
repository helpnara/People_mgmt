import Foundation
import SwiftUI

/// **글 속 웹 주소를 누를 수 있게** (이슈 179 · 2026-12-15 사용자) — 기록 메모 · 기억할 것 · 첫 인연 메모의 `https://…` · `www.…` 에
/// 링크를 단다. 누르면 기본 브라우저가 열린다(SwiftUI `Text` 의 링크). 주소는 기기 안의 `NSDataDetector` 가 찾는다 — 통신은 없다.
/// 웹 주소(http · https)만 — 전화 · 메일은 연락 칸이 맡는다.
enum LinkedText {
    static func attributed(_ text: String) -> AttributedString {
        var result = AttributedString(text)
        guard text.contains("."),
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return result }
        let whole = NSRange(text.startIndex..<text.endIndex, in: text)
        for match in detector.matches(in: text, range: whole) {
            guard let url = match.url, let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
                  let range = Range(match.range, in: text),
                  let lower = AttributedString.Index(range.lowerBound, within: result),
                  let upper = AttributedString.Index(range.upperBound, within: result) else { continue }
            result[lower..<upper].link = url
            result[lower..<upper].underlineStyle = .single
        }
        return result
    }
}
