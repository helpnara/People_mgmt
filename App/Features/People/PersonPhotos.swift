import Core
import SwiftData
import SwiftUI

/// **사진으로 보기** (1.1.28 · 이슈 184 · FR-088 · 2026-12-27 사용자 — 시안 A + C) — 사람 상세의 타임라인을 사진 격자로 바꿔 본다.
///
/// - 격자에는 **기록마다 첫 사진 한 장**, 여러 장이면 귀퉁이에 장수(사용자 정함). 해마다 묶는다.
/// - 누르면 크게 보기 — 그 사람과의 모든 사진을 옆으로 넘기고, 아래 띠가 어느 기록인지 알려 준다.
/// - 사진이 있는 기록을 찾는 일(관계 읽기)은 본문이 아니라 `.task` 에서 한 번(CLAUDE.md · 이슈 10). 줄에 그릴 글은 그때 값으로 담는다 —
///   지운 기록 · 사진을 본문이 다시 읽지 않게.
struct PersonPhotoEntry: Identifiable {
    let id: UUID
    let record: Record
    let photos: [RecordPhoto]
    let firstPhotoID: UUID
    let count: Int
    let year: Int
    /// 읽어 주는 이름 — `2026년 8월 14일 점심 사진`.
    let label: String
}

/// 크게 보기의 한 장.
struct PersonPhotoPage: Identifiable {
    let id: UUID
    let photo: RecordPhoto
    let record: Record
}

/// 크게 보기를 여는 값 — 창이 읽을 것을 열 때 묶어 넘긴다(이슈 168 · `sheet(item:)`).
struct PersonPhotoStart: Identifiable {
    let id = UUID()
    let pages: [PersonPhotoPage]
    let first: UUID
}

@MainActor
enum PersonPhotos {
    /// 이 사람과 함께한 기록 가운데 사진이 있는 것 — 타임라인 차례(늦은 날 먼저).
    static func entries(of person: Person, calendar: Calendar = .current) -> [PersonPhotoEntry] {
        guard !person.isGone else { return [] }
        return RecordStore.timeline(of: person).compactMap { record in
            let photos = record.sortedPhotos
            guard let first = photos.first else { return nil }
            return PersonPhotoEntry(id: record.uuid, record: record, photos: photos, firstPhotoID: first.uuid,
                                    count: photos.count,
                                    year: calendar.component(.year, from: record.occurredAt),
                                    label: record.dateText(style: .long) + " " + record.displayTitle + " 사진")
        }
    }

    /// 기록이 바뀌었는지 — 건수와 가장 늦게 고친 시각. 사진 파일은 읽지 않는다.
    static func signature(of person: Person) -> String {
        let records = (person.records ?? []).filter { !$0.isGone }
        let latest = records.map(\.updatedAt.timeIntervalSince1970).max() ?? 0
        return String(records.count) + "-" + String(latest)
    }

    /// 크게 보기에 넘길 것 — 지운 것은 빼고, 누른 기록의 첫 사진부터.
    static func start(_ entries: [PersonPhotoEntry], at entry: PersonPhotoEntry) -> PersonPhotoStart? {
        let pages = entries.filter { !$0.record.isGone }.flatMap { item in
            item.photos.filter { !$0.isGone }.map { PersonPhotoPage(id: $0.uuid, photo: $0, record: item.record) }
        }
        guard !pages.isEmpty else { return nil }
        let first = pages.first { $0.id == entry.firstPhotoID } ?? pages[0]
        return PersonPhotoStart(pages: pages, first: first.id)
    }
}

/// 해마다 묶은 세 칸 격자 — 목록(`List`)의 줄로 들어간다.
struct PersonPhotoGrid: View {
    let entries: [PersonPhotoEntry]
    @Binding var year: Int?
    let open: (PersonPhotoEntry) -> Void

    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 3), count: 3)

    var body: some View {
        let years = Self.years(of: entries)
        let wanted = year.flatMap { years.contains($0) ? $0 : nil }
        if years.count >= 2 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    chip("전체", selected: wanted == nil) { year = nil }
                    ForEach(years, id: \.self) { value in
                        chip(String(value), selected: wanted == value) { year = wanted == value ? nil : value }
                    }
                }
            }
            .listRowSeparator(.hidden)
            .accessibilityIdentifier("photoYears")
        }
        ForEach(wanted.map { [$0] } ?? years, id: \.self) { value in
            yearBlock(value, entries.filter { $0.year == value })
        }
    }

    private func yearBlock(_ value: Int, _ group: [PersonPhotoEntry]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(String(value) + "년")
                    .font(.scaled(16, weight: .semibold))
                    .foregroundStyle(Color.ink)
                Text(String(group.reduce(0) { $0 + $1.count }) + "장")
                    .font(.scaled(13))
                    .foregroundStyle(Color.muted)
            }
            .accessibilityElement(children: .combine)
            LazyVGrid(columns: Self.columns, spacing: 3) {
                ForEach(group) { entry in
                    Button {
                        open(entry)
                    } label: {
                        PersonPhotoTile(entry: entry)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(entry.label)
                    .accessibilityIdentifier("photoTile")
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(.vertical, 4)
        .listRowSeparator(.hidden)
    }

    private func chip(_ text: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Chip(text: text, selected: selected)
                .tapTarget()
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// 사진이 있는 해 — 늦은 해부터.
    static func years(of entries: [PersonPhotoEntry]) -> [Int] {
        Set(entries.map(\.year)).sorted(by: >)
    }
}

/// 격자 한 칸 — 기록의 첫 사진. 여러 장이면 귀퉁이에 장수.
private struct PersonPhotoTile: View {
    let entry: PersonPhotoEntry
    @State private var image: UIImage?

    var body: some View {
        Color.accentSoft
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "photo")
                        .font(.scaled(22))
                        .foregroundStyle(Color.faint)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .clipped()
            .contentShape(Rectangle())
            .overlay(alignment: .topTrailing) {
                if entry.count > 1 {
                    HStack(spacing: 3) {
                        Image(systemName: "square.on.square")
                        Text(String(entry.count))
                    }
                    .font(.scaled(11, weight: .semibold))
                    .foregroundStyle(Color.ink)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.raised.opacity(0.9), in: Capsule())
                    .padding(6)
                    .accessibilityHidden(true)
                }
            }
            .task(id: entry.firstPhotoID) {
                // 줄이는 일은 주 스레드 밖에서 (이슈 173). 칸은 화면 폭의 삼분의 일 — 넉넉히.
                guard let first = entry.photos.first, !first.isGone else { return }
                let pixel = Font.scaledLength(130) * 3
                let key = "record-photo-\(entry.firstPhotoID.uuidString)-\(Int(pixel))"
                let loaded = await PhotoThumbnails.shared.loadAsync(key, data: first.data, pixel: pixel)
                guard !Task.isCancelled else { return }
                image = loaded
            }
    }
}

/// 사진 크게 보기 — 그 사람과의 사진을 옆으로 넘기고, 아래 띠가 어느 기록인지 알려 준다.
struct PersonPhotoViewer: View {
    let pages: [PersonPhotoPage]
    /// 이 사람의 화면에서 열었다 — 함께한 사람을 적을 때 맨 앞에 둔다.
    let anchor: Person
    @State var selection: UUID
    /// `기록 열기` 는 이 창 안의 스택에 쌓는다 — 사람 상세에 `navigationDestination(item:)` 을 달면
    /// 아이폰에서 타임라인 줄이 안 열렸다 (CI 52042766978 · 52058435797).
    @State private var path = NavigationPath()
    @Environment(\.dismiss) private var dismiss

    private var index: Int { pages.firstIndex { $0.id == selection } ?? 0 }

    var body: some View {
        NavigationStack(path: $path) {
            TabView(selection: $selection) {
                ForEach(pages) { page in
                    Group {
                        if page.photo.isGone {
                            ContentUnavailableView("지워진 사진입니다", systemImage: "photo")
                        } else {
                            LargeRecordPhoto(photo: page.photo)
                        }
                    }
                    .tag(page.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .safeAreaInset(edge: .bottom) {
                if pages.indices.contains(index), !pages[index].record.isGone {
                    caption(pages[index].record)
                }
            }
            .background(Color.ground.ignoresSafeArea())
            .navigationTitle(String(index + 1) + " / " + String(pages.count))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("닫기") { dismiss() }
                }
            }
            .appDestinations()
        }
    }

    private func caption(_ record: Record) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(Self.whenWhere(record))
                .font(.scaled(13))
                .foregroundStyle(Color.muted)
                .lineLimit(1)
            Text(record.displayTitle)
                .font(.scaled(17, weight: .semibold))
                .foregroundStyle(Color.ink)
                .lineLimit(2)
            HStack(alignment: .firstTextBaseline) {
                Text(Self.people(of: record, anchor: anchor) ?? "")
                    .font(.scaled(14))
                    .foregroundStyle(Color.bodyText)
                    .lineLimit(1)
                Spacer(minLength: 12)
                Button {
                    path.append(record)
                } label: {
                    HStack(spacing: 3) {
                        Text("기록 열기")
                        Image(systemName: "chevron.right").font(.scaled(12, weight: .semibold))
                    }
                    .font(.scaled(15, weight: .medium))
                    .foregroundStyle(Color.accent)
                    .tapTarget()
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("openPhotoRecord")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    /// `2026년 8월 14일 · 국숫집` — 장소가 없으면 날짜만.
    static func whenWhere(_ record: Record) -> String {
        let date = record.dateText(style: .long)
        guard let location = record.location, !location.isEmpty else { return date }
        return date + " · " + location
    }

    /// `김하늘 외 2명` — 이 화면의 사람을 맨 앞에(위젯과 같은 규칙 `ShortNames`).
    static func people(of record: Record, anchor: Person) -> String? {
        let others = (record.participants ?? []).filter { !$0.isGone && !$0.isMe && $0 !== anchor }
        let sorted = NameSort.sorted(others, name: \.name, createdAt: \.createdAt).map(\.name)
        let first = anchor.isGone || anchor.isMe ? [] : [anchor.name]
        return ShortNames.phrase(first + sorted)
    }
}
