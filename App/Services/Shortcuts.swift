import AppIntents
import Core
import SwiftUI

/// **단축어** (빌드 16 · 조사 보고서 지금 6) — 사람 추가 · 기록 추가 · 명함 찍기를 앱을 열자마자.
///
/// 앱을 여는 인텐트만 둔다: 인텐트는 요청을 여기에 적고, 사람 목록(`PeopleListView`)이 읽어 시트를 띄운다.
/// 권한이 필요 없고 네트워크를 쓰지 않는다. 단축어 앱 · Siri · Spotlight 에 앱 이름과 함께 나온다.
@MainActor
final class ShortcutRequests: ObservableObject {
    enum Request: Equatable {
        case addPerson
        case addRecord
        case scanCard
        /// 위젯 · URL 로 사람 · 기록 열기 (1.1.9 · FR-075 · `Core.AppLink`).
        case open(AppLink.Target)
        /// 그 사람이 함께한 사람으로 들어간 기록 추가 (1.1.18 · 이슈 155 · `이 사람과 기록 남기기` 단축어).
        case addRecordWith(UUID)
    }

    static let shared = ShortcutRequests()

    @Published var pending: Request?

    func ask(_ request: Request) {
        pending = request
    }
}

struct AddPersonIntent: AppIntent {
    static let title: LocalizedStringResource = "사람 추가"
    static let openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        await ShortcutRequests.shared.ask(.addPerson)
        return .result()
    }
}

struct AddRecordIntent: AppIntent {
    static let title: LocalizedStringResource = "기록 추가"
    static let openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        await ShortcutRequests.shared.ask(.addRecord)
        return .result()
    }
}

struct ScanCardIntent: AppIntent {
    static let title: LocalizedStringResource = "명함 찍기"
    static let openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        await ShortcutRequests.shared.ask(.scanCard)
        return .result()
    }
}

/// 단축어 · Siri 가 고르는 사람 (1.1.18 · 이슈 155) — 목록은 앱이 적어 둔 `ShortcutPeopleIndex` 에서.
struct PersonEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "사람"
    static let defaultQuery = PersonEntityQuery()

    let id: UUID
    let name: String
    let detail: String?

    var displayRepresentation: DisplayRepresentation {
        if let detail, !detail.isEmpty {
            return DisplayRepresentation(title: "\(name)", subtitle: "\(detail)")
        }
        return DisplayRepresentation(title: "\(name)")
    }
}

extension PersonEntity {
    init(_ person: ShortcutPerson) {
        self.init(id: person.id, name: person.name, detail: person.detail)
    }
}

struct PersonEntityQuery: EntityStringQuery {
    func entities(for identifiers: [UUID]) async throws -> [PersonEntity] {
        let people = ShortcutPeopleIndex.load()
        // 목록에 없어도(앱 잠금 · 아직 안 적음) 이미 만든 단축어는 연다 — 지운 사람이면 앱이 아무것도 열지 않는다.
        return identifiers.map { id in
            if let person = people.first(where: { $0.id == id }) { return PersonEntity(person) }
            return PersonEntity(id: id, name: "사람", detail: nil)
        }
    }

    func suggestedEntities() async throws -> [PersonEntity] {
        ShortcutPeopleIndex.load().map { PersonEntity($0) }
    }

    func entities(matching string: String) async throws -> [PersonEntity] {
        let query = string.trimmingCharacters(in: .whitespaces)
        let people = ShortcutPeopleIndex.load()
        guard !query.isEmpty else { return people.map { PersonEntity($0) } }
        return people.filter { $0.name.localizedCaseInsensitiveContains(query) }.map { PersonEntity($0) }
    }
}

struct OpenPersonIntent: AppIntent {
    static let title: LocalizedStringResource = "사람 열기"
    static let openAppWhenRun: Bool = true

    @Parameter(title: "사람")
    var person: PersonEntity

    func perform() async throws -> some IntentResult {
        await ShortcutRequests.shared.ask(.open(.person(person.id)))
        return .result()
    }
}

struct AddRecordWithPersonIntent: AppIntent {
    static let title: LocalizedStringResource = "이 사람과 기록 남기기"
    static let openAppWhenRun: Bool = true

    @Parameter(title: "사람")
    var person: PersonEntity

    func perform() async throws -> some IntentResult {
        await ShortcutRequests.shared.ask(.addRecordWith(person.id))
        return .result()
    }
}

struct SlowConnectionShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AddPersonIntent(),
                    phrases: ["\(.applicationName)에 사람 추가", "\(.applicationName) 사람 추가"],
                    shortTitle: "사람 추가", systemImageName: "person.badge.plus")
        AppShortcut(intent: AddRecordIntent(),
                    phrases: ["\(.applicationName)에 기록 추가", "\(.applicationName) 기록 추가"],
                    shortTitle: "기록 추가", systemImageName: "square.and.pencil")
        AppShortcut(intent: ScanCardIntent(),
                    phrases: ["\(.applicationName)로 명함 찍기", "\(.applicationName) 명함 찍기"],
                    shortTitle: "명함 찍기", systemImageName: "camera.viewfinder")
        AppShortcut(intent: OpenPersonIntent(),
                    phrases: ["\(.applicationName)에서 사람 열기", "\(.applicationName) 사람 열기"],
                    shortTitle: "사람 열기", systemImageName: "person.crop.circle")
        AppShortcut(intent: AddRecordWithPersonIntent(),
                    phrases: ["\(.applicationName)에 이 사람과 기록 남기기", "\(.applicationName) 이 사람과 기록"],
                    shortTitle: "이 사람과 기록", systemImageName: "person.2")
    }
}
