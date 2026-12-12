import Core
import Foundation

/// 두 사람 쌍의 기억 (`다른 사람임` · 아는 사이 `아니요` · 후보를 본 쌍) — 이 기기의 `UserDefaults` 에 `큰UUID|작은UUID` 꼴로 둔다.
///
/// - 너무 쌓이지 않게 5,000 쌍에서 오래된 것부터 버린다 (이슈 174).
/// - 사람을 합치면 지운 사람의 쌍을 남긴 사람의 쌍으로 바꾼다 — 안 그러면 `아니요` 한 쌍을 다시 묻는다 (이슈 174).
enum PairMemory {
    static let limit = 5_000

    private static var keys: [String] {
        [DistinctPairs.storageKey, DeclinedPairs.storageKey, SeenSuggestionPairs.storageKey]
    }

    static func save(_ pairs: [String], forKey key: String) {
        var list = pairs
        if list.count > limit { list.removeFirst(list.count - limit) }
        UserDefaults.standard.set(list, forKey: key)
    }

    /// 합친 뒤 — `old` 가 든 쌍을 `new` 로. 자기 자신과의 쌍은 버리고, 겹치면 하나만 (차례는 그대로).
    static func replace(_ old: UUID, with new: UUID) {
        let oldText = old.uuidString
        for key in keys {
            guard let stored = UserDefaults.standard.stringArray(forKey: key),
                  stored.contains(where: { $0.contains(oldText) }) else { continue }
            var result: [String] = []
            var seen = Set<String>()
            for pair in stored {
                var next = pair
                if pair.contains(oldText) {
                    let ids = pair.split(separator: "|").compactMap { UUID(uuidString: String($0)) }
                    guard ids.count == 2 else { continue }
                    let a = ids[0] == old ? new : ids[0]
                    let b = ids[1] == old ? new : ids[1]
                    guard a != b else { continue }
                    next = DuplicateFinder.pairKey(a, b)
                }
                if seen.insert(next).inserted { result.append(next) }
            }
            save(result, forKey: key)
        }
    }
}
