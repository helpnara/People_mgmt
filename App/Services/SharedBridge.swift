import Core
import Foundation
import SwiftData
import UIKit
import WidgetKit

/// App Group 그릇 (1.1.9 · 빌드 63 · D-79) — 위젯 요약 · 공유 초안이 사는 곳. 저장소는 여기로 옮기지 않는다.
enum SharedContainer {
    static var url: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedFiles.appGroup)
    }
}

/// **홈 화면 위젯의 요약** (이슈 100 · FR-075) — 자료가 바뀔 때 · 앱이 앞으로 나올 때 · 설정을 바꿀 때 새로 쓰고 위젯을 다시 그리게 한다.
///
/// - 오늘부터 30일 안의 약속 · 생일 · 기념일 (이슈 183 · 전에는 14일 · 7일). 다음 일정이 없을 때 빈자리에 그릴
///   이날의 추억(`OnThisDayFinder` — 홈과 같은 셈)과 오랜만인 사람(`Core.LongTimeNoSee`)도 함께 쓴다. 셈은 앱(`UpcomingDays` · `TimelineSort`)이 하고 위젯은 그리기만.
/// - 제목 · 이름 · 얼굴을 늘 쓴다. 앱 잠금이 켜져 있으면 건수만 쓴다 (D-79). 설정 `위젯에 이름 숨기기` 는 1.1.10 에서 없앴다
///   (이슈 106 · 2026-11-09 사용자 — 종류만 보이는 위젯은 쓸모가 없다). 전에 켜 둔 값(`widget.hideNames`)은 읽지 않는다.
/// - 견본 둘러보기 중에는 쓰지 않는다 — 견본 사람이 내 홈 화면에 나오지 않게 (D-55).
enum WidgetBridge {
    @MainActor
    static func refresh(container: ModelContainer, now: Date = Date()) async {
        if DemoMode.shared.isActive { return }
        guard let folder = SharedContainer.url else { return }
        let mode: WidgetSummary.Mode = UserDefaults.standard.bool(forKey: AppLock.enabledKey) ? .countsOnly : .names
        let summary = await Task.detached(priority: .utility) {
            make(container: container, mode: mode, now: now)
        }.value
        guard let data = try? JSONEncoder().encode(summary) else { return }
        try? data.write(to: folder.appendingPathComponent(SharedFiles.widgetSummary), options: [.atomic])
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// 따로 연 문맥에서 — 주 스레드를 막지 않는다 (이슈 8).
    nonisolated static func make(container: ModelContainer, mode: WidgetSummary.Mode, now: Date) -> WidgetSummary {
        let context = ModelContext(container)
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: WidgetSummary.meetingWindow, to: start) ?? start
        let records = ((try? context.fetch(FetchDescriptor<Record>(predicate: #Predicate<Record> {
            $0.occurredAt >= start && $0.occurredAt < end
        }))) ?? [])
            .filter { !$0.isGone && $0.countsAsMeeting && DatePrecision.of($0.occurredPrecision) == .day }
            .sorted {
                // 가까운 날 · 이른 시각부터 (다가오는 만남과 같은 차례 — 시각 없는 것은 그날 끝).
                if $0.occurredAt != $1.occurredAt { return $0.occurredAt < $1.occurredAt }
                let l = TimeOfDay.sortKey($0.occurredMinute), r = TimeOfDay.sortKey($1.occurredMinute)
                if l != r { return l < r }
                return $0.createdAt < $1.createdAt
            }
        func civilDay(_ date: Date) -> Int {
            let parts = calendar.dateComponents([.year, .month, .day], from: date)
            return CivilDate(year: parts.year ?? 2000, month: parts.month ?? 1, day: parts.day ?? 1).dayNumber
        }
        let showsNames = mode == .names
        // 얼굴 (1.1.9 · 위젯 다듬기 · 2026-11-06 사용자) — 사람 사진을 작게, 없으면 첫 글자. 이름을 숨기면 넣지 않는다.
        // 맨 앞 두 줄만 사진을 싣는다 — 위젯이 그리는 것은 그만큼이고 파일을 가볍게.
        func avatar(_ person: Person, withPhoto: Bool) -> WidgetSummary.Avatar {
            var photo: Data?
            if withPhoto, let data = person.photo,
               let image = CardImaging.thumbnail(data, maxPixel: CGFloat(WidgetSummary.avatarPixel)) {
                photo = UIImage(cgImage: image).jpegData(compressionQuality: 0.8)
            }
            return WidgetSummary.Avatar(initial: String(person.name.prefix(1)), photo: photo)
        }
        let meetings = mode == .countsOnly ? [] : records.prefix(WidgetSummary.itemLimit).enumerated().map { index, record -> WidgetSummary.Item in
            let people = NameSort.sorted((record.participants ?? []).filter { !$0.isGone && !$0.isMe },
                                         name: \.name, createdAt: \.createdAt)
            let names = ShortNames.phrase(people.map(\.name))
            let faces = showsNames ? people.prefix(WidgetSummary.avatarLimit).map { avatar($0, withPhoto: index < 2) } : []
            return WidgetSummary.Item(kind: .meeting, day: civilDay(record.occurredAt), minute: record.occurredMinute,
                                      title: showsNames ? record.displayTitle : nil,
                                      names: showsNames ? names : nil,
                                      avatars: Array(faces), moreCount: max(people.count - faces.count, 0),
                                      personID: people.first?.uuid, recordID: record.uuid)
        }
        let today = UpcomingDays.today(calendar: calendar, now: now)
        let upcoming = UpcomingDays.all(in: context, today: today, within: WidgetSummary.dayWindow - 1)
        let days = mode == .countsOnly ? [] : upcoming.prefix(WidgetSummary.itemLimit).enumerated().map { index, day -> WidgetSummary.Item in
            WidgetSummary.Item(kind: day.kind == .birthday ? .birthday : .special, day: day.date.dayNumber, minute: nil,
                               title: showsNames ? day.title : nil,
                               names: showsNames ? day.person.name : nil,
                               avatars: showsNames ? [avatar(day.person, withPhoto: index < 2)] : [],
                               personID: day.person.uuid)
        }
        guard mode != .countsOnly else {
            return WidgetSummary(mode: mode, madeAt: now, meetings: [], meetingCount: records.count, days: [], dayCount: upcoming.count)
        }
        func faces(_ people: [Person]) -> [WidgetSummary.Avatar] {
            people.prefix(WidgetSummary.avatarLimit).map { avatar($0, withPhoto: true) }
        }
        // 이날의 추억 — 홈 카드와 같은 셈. 하나면 넉넉하다(위젯은 한 줄).
        let memories = OnThisDayFinder.find(in: context, calendar: calendar, now: now).prefix(1).map { found -> WidgetSummary.Memory in
            let record = found.record
            let people = NameSort.sorted((record.participants ?? []).filter { !$0.isGone && !$0.isMe },
                                         name: \.name, createdAt: \.createdAt)
            let shown = faces(people)
            return WidgetSummary.Memory(phrase: found.phrase, item: WidgetSummary.Item(
                kind: .meeting, day: civilDay(record.occurredAt), minute: nil, title: record.displayTitle,
                names: ShortNames.phrase(people.map(\.name)), avatars: shown, moreCount: max(people.count - shown.count, 0),
                personID: people.first?.uuid, recordID: record.uuid))
        }
        // 오랜만인 사람 — 지난 2년의 만남을 사람마다 세고, 다가오는 약속 · 생일 · 기념일이 이미 있는 사람은 뺀다(위젯에 두 번 나오지 않게).
        let todayNumber = today.dayNumber
        let pastStart = calendar.date(byAdding: .day, value: -LongTimeNoSee.maxGap, to: start) ?? start
        let past = ((try? context.fetch(FetchDescriptor<Record>(predicate: #Predicate<Record> {
            $0.occurredAt >= pastStart && $0.occurredAt < start && $0.didNotMeet == false
        }))) ?? []).filter { !$0.isGone }
        let planned = Set(records.flatMap { ($0.participants ?? []).map(\.uuid) }).union(upcoming.map(\.person.uuid))
        var tally: [UUID: (person: Person, meetings: Int, lastDay: Int, last: Record)] = [:]
        for record in past {
            let day = civilDay(record.occurredAt)
            for person in record.participants ?? [] where !person.isGone && !person.isMe && !planned.contains(person.uuid) {
                guard let old = tally[person.uuid] else {
                    tally[person.uuid] = (person, 1, day, record)
                    continue
                }
                let isLater = day > old.lastDay || (day == old.lastDay && record.createdAt > old.last.createdAt)
                tally[person.uuid] = (person, old.meetings + 1, max(old.lastDay, day), isLater ? record : old.last)
            }
        }
        let picked = LongTimeNoSee.pick(tally.map { LongTimeNoSee.Person(id: $0.key.uuidString, meetings: $0.value.meetings, lastDay: $0.value.lastDay) },
                                        today: todayNumber)
        let longTimeNoSee = picked.compactMap { id -> WidgetSummary.Item? in
            guard let uuid = UUID(uuidString: id), let entry = tally[uuid] else { return nil }
            // 제목도 내용도 없는 기록이면 셋째 줄을 비운다.
            let title = entry.last.displayTitle
            return WidgetSummary.Item(kind: .meeting, day: entry.lastDay, minute: nil, title: title == DisplayTitle.fallback ? nil : title, names: entry.person.name,
                                      avatars: [avatar(entry.person, withPhoto: true)], personID: uuid)
        }
        return WidgetSummary(mode: mode, madeAt: now, meetings: Array(meetings), meetingCount: records.count,
                             days: Array(days), dayCount: upcoming.count,
                             memories: memories.isEmpty ? nil : Array(memories),
                             longTimeNoSee: longTimeNoSee.isEmpty ? nil : longTimeNoSee)
    }
}

/// **공유 시트로 받은 초안** (이슈 101 · FR-076) — 공유 시트가 App Group 에 남긴 폴더를 읽고 지운다.
enum SharedDraftStore {
    private static var folder: URL? {
        SharedContainer.url?.appendingPathComponent(SharedFiles.shareDrafts, isDirectory: true)
    }

    /// 받은 차례대로(오래된 것부터). 읽지 못하는 폴더는 건너뛴다.
    static func drafts() -> [SharedDraft] {
        guard let folder,
              let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return [] }
        let decoder = JSONDecoder()
        return names.compactMap { name -> SharedDraft? in
            let file = folder.appendingPathComponent(name, isDirectory: true).appendingPathComponent(SharedFiles.draftFile)
            guard let data = try? Data(contentsOf: file) else { return nil }
            return try? decoder.decode(SharedDraft.self, from: data)
        }
        .sorted { $0.createdAt < $1.createdAt }
    }

    /// 초안의 사진 원본(공유 시트가 긴 변 2,048px 로 줄여 둔 JPEG).
    static func photos(of draft: SharedDraft) -> [Data] {
        guard let folder else { return [] }
        let base = folder.appendingPathComponent(draft.id.uuidString, isDirectory: true)
        return draft.photoFiles.compactMap { try? Data(contentsOf: base.appendingPathComponent($0)) }
    }

    /// 기록으로 옮겼거나 버리기를 확인한 뒤에 부른다 (모든 삭제에 확인 · CLAUDE.md).
    static func remove(_ draft: SharedDraft) {
        guard let folder else { return }
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(draft.id.uuidString, isDirectory: true))
    }
}
