import Core
import Foundation
import SwiftData

/// 단축어가 고를 수 있는 사람 한 명 (1.1.18 · 이슈 155) — 이름과 소속만.
struct ShortcutPerson: Codable, Sendable, Equatable {
    let id: UUID
    let name: String
    let detail: String?
}

/// **단축어의 사람 목록** (1.1.18 · 이슈 155) — `사람 열기` · `이 사람과 기록 남기기` 단축어가 사람을 고를 때 읽는다.
///
/// 단축어 앱 · Siri 는 앱 화면 밖에서 사람을 물으므로 저장소를 따로 열지 않고(iCloud 동기화와 겹치지 않게),
/// 앱이 자료를 다시 읽을 때 이름 순 목록을 **앱 안 폴더**(App Group 이 아님)에 적어 둔다. 나 · 지운 사람은 빼고,
/// **앱 잠금을 켰으면 지운다** — 잠근 앱의 이름이 단축어 고르기 창에 보이지 않게(이미 만든 단축어는 그대로 연다).
enum ShortcutPeopleIndex {
    static let fileName = "shortcut-people.json"

    nonisolated static var url: URL? {
        guard let folder = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                        appropriateFor: nil, create: true) else { return nil }
        return folder.appendingPathComponent(fileName)
    }

    @MainActor
    static func refresh(container: ModelContainer) async {
        guard let url else { return }
        if DemoMode.shared.isActive { return }
        if UserDefaults.standard.bool(forKey: AppLock.enabledKey) {
            try? FileManager.default.removeItem(at: url)
            return
        }
        let people = await Task.detached(priority: .utility) {
            make(container: container)
        }.value
        guard let data = try? JSONEncoder().encode(people) else { return }
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// 따로 연 문맥에서 — 주 스레드를 막지 않는다.
    nonisolated static func make(container: ModelContainer) -> [ShortcutPerson] {
        let context = ModelContext(container)
        let people = (try? context.fetch(FetchDescriptor<Person>(predicate: #Predicate<Person> { $0.isMe == false }))) ?? []
        let sorted = NameSort.sorted(people.filter { !$0.isGone }, name: \.name, createdAt: \.createdAt)
        // 소속이 빈 동명이인은 처음 만난 날 · 등록한 날로 가른다 (이슈 164 ③).
        var counts: [String: Int] = [:]
        for person in sorted { counts[PersonStore.sameNameKey(person.name), default: 0] += 1 }
        return sorted.map { person in
            let organization = TextNormalization.nilIfEmpty(person.organization ?? "")
            let twin = (counts[PersonStore.sameNameKey(person.name)] ?? 0) > 1
            return ShortcutPerson(id: person.uuid, name: person.name,
                                  detail: organization ?? (twin ? SameNameIndex.line(firstMet: person.firstMetDate, createdAt: person.createdAt) : nil))
        }
    }

    nonisolated static func load() -> [ShortcutPerson] {
        guard let url, let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([ShortcutPerson].self, from: data)) ?? []
    }
}
