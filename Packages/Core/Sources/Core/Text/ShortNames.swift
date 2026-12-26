import Foundation

/// **좁은 칸의 함께할 사람** (1.1.27 · 이슈 183 · 2026-12-26 사용자 — *`…` 이 나오지 않게 000 외 2명*) — 위젯에서만 쓴다.
/// 한 명이면 이름, 둘부터는 `첫 이름 외 n명`. 아무도 없으면 nil. 파이썬 정답표 `short_names` 와 같다.
public enum ShortNames {
    public static func phrase(_ names: [String]) -> String? {
        guard let first = names.first else { return nil }
        return names.count > 1 ? "\(first) 외 \(names.count - 1)명" : first
    }
}
