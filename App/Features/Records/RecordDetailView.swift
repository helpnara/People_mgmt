import Core
import SwiftData
import SwiftUI

/// 기록 상세 (요구사항 4.2.5). 긴 메모를 끊김 없이 읽는 곳.
struct RecordDetailView: View {
    let record: Record

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var appliedArguments = false
    @State private var confirmingDelete = false
    @State private var errorMessage: String?
    @State private var errorTitle = "삭제하지 못했습니다"
    /// 예정이던 만남을 안 만났을 때 — 안 만남으로 남기기 · 다른 날로 다시 잡기 · 기록 지우기 (D-62 · 이슈 117).
    @State private var confirmingNoShow = false
    /// 안 만남으로 남길 때 만나지 못한 이유 한 줄 (이슈 181 · 선택) — 적으면 메모 맨 앞에.
    @State private var askingNoShowReason = false
    @State private var noShowReason = ""
    /// 다른 날로 다시 잡기 시트 (이슈 117).
    @State private var rescheduling = false
    /// 다시 잡은 뒤 한 줄 안내 — `11월 24일에 새 약속을 만들었습니다`.
    @State private var rescheduledText: String?
    /// 크게 볼 사진 (9판 · FR-058).
    @State private var viewingPhoto: RecordPhoto?
    /// 다음에 이야기할 것 (11판 · FR-063) — 만나기 전에 칸에서 뺄 줄 · 저장 실패 문구.
    @State private var removingTalk: TalkItem?
    @State private var saveError: String?
    /// 이어 보기 (1.1.19 · 이슈 161) — 나타날 때 한 번 읽는다 · 모두 보기 창.
    @State private var links = RecordLinks()

    /// 만나기 전에 칸 · 캘린더에 추가를 보일까 — 그날이 오늘이거나 뒤인 기록 (FR-061 · FR-065).
    private var isAhead: Bool { record.countsAsMeeting && DayIndex.of(record.occurredAt) >= DayIndex.of(Date()) }

    /// `매주 금요일 반복` — 다음 회차를 이미 만들었으면 그렇다고.
    private var repeatText: String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: record.occurredAt)
        let day = CivilDate(year: parts.year ?? 2000, month: parts.month ?? 1, day: parts.day ?? 1)
        let rule = RepeatRule.describe(.of(record.repeatRule), on: day, anchorDay: record.repeatAnchorDay)
        return record.repeatSpawned ? "\(rule) 반복 · 다음 회차를 만들어 두었습니다" : "\(rule) 반복"
    }

    /// 만나기 전에 볼 사람 — 나는 빼고 이름순.
    private var briefingPeople: [Person] {
        NameSort.sorted((record.participants ?? []).filter { !$0.isGone && !$0.isMe }, name: \.name, createdAt: \.createdAt)
    }

    var body: some View {
        Group {
            if record.isGone {
                ContentUnavailableView("삭제된 기록입니다", systemImage: "doc.text.magnifyingglass")
            } else {
                content
            }
        }
    }

    private var content: some View {
        List {
            // 예정된 만남 (D-62) — 날이 왔는데 결과를 적지 않았으면 띠, 아직 오지 않았으면 한 줄.
            // 안 만난 약속(이슈 117)은 그렇다는 띠와 되돌리기.
            if record.didNotMeet {
                Section { notMetBanner }
            } else if record.isAwaitingResult {
                Section { awaitingBanner }
            } else if record.isUpcoming {
                Section {
                    Label("예정된 만남 · \(record.upcomingPhrase)", systemImage: "calendar")
                        .font(.scaled(15, weight: .medium))
                        .foregroundStyle(Color.accent)
                }
            }
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    // 한 줄에 안 들어가면 유형 다음에서 꺾어 날짜 · 시각을 한 덩어리로 (이슈 68).
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            typeLabel
                            Text("·").foregroundStyle(Color.faint)
                            Text(record.whenText(style: .long)).foregroundStyle(Color.muted)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            typeLabel
                            Text(record.whenText(style: .long)).foregroundStyle(Color.muted)
                        }
                    }
                    .font(.scaled(14, weight: .medium))
                    Text(record.displayTitle)
                        .font(.scaled(22, weight: .bold))
                        .foregroundStyle(Color.ink)
                    if let location = record.location, !location.isEmpty {
                        Label(location, systemImage: "mappin")
                            .font(.scaled(15))
                            .foregroundStyle(Color.bodyText)
                    }
                    // 반복 (12판 · 이슈 94 · FR-069).
                    if RepeatRule.of(record.repeatRule) != .none {
                        Label(repeatText, systemImage: "repeat")
                            .font(.scaled(15))
                            .foregroundStyle(Color.bodyText)
                            .accessibilityIdentifier("repeatLabel")
                    }
                }
                .padding(.vertical, 6)
            }
            if isAhead {
                // 기기 캘린더에 넣기 (1.1.8 · 이슈 90 · FR-065) — 시스템 일정 창(권한 없음).
                Section {
                    Button {
                        CalendarAdder.shared.add(CalendarDraft(record: record))
                    } label: {
                        Label("캘린더에 추가", systemImage: "calendar.badge.plus")
                            .font(.scaled(16, weight: .medium))
                    }
                    .accessibilityIdentifier("addToCalendar")
                }
                // 만나기 전에 (1.1.8 · 이슈 86 · FR-061) — 사람마다 한 칸 + 다음에 이야기할 것.
                ForEach(briefingPeople) { person in
                    BriefingSection(person: person, record: record)
                    TalkItemsSection(person: person, removing: $removingTalk,
                                     title: "\(person.name) 님과 이야기할 것", onError: { saveError = $0 })
                }
            }
            photoSection
            Section("함께한 사람") {
                // 이름 차례로 — 관계의 차례는 저장소가 보장하지 않아 열 때마다 바뀌었다 (이슈 119 · `NameSort`).
                ForEach(NameSort.sorted((record.participants ?? []).filter { !$0.isGone }, name: \.name, createdAt: \.createdAt)) { person in
                    NavigationLink(value: person) {
                        PersonRow(person: person, evidence: nil)
                    }
                    .accessibilityIdentifier("recordParticipantRow")
                }
            }
            if let note = record.note, !note.isEmpty {
                Section("메모") {
                    // 웹 주소는 누르면 브라우저로 (이슈 179).
                    Text(LinkedText.attributed(note))
                        .font(.scaled(16))
                        .foregroundStyle(Color.bodyText)
                        .textSelection(.enabled)
                        .padding(.vertical, 4)
                }
            }
            if !record.tags.isEmpty {
                Section("태그") {
                    WrapLayout(spacing: 8) {
                        ForEach(record.tags, id: \.self) { Chip(text: "#\($0)") }
                    }
                }
            }
            // 이어 보기 (1.1.19 · 이슈 161) — 같은 장소의 다른 기록 · 이 사람들과의 다른 만남.
            if !links.samePlace.isEmpty {
                RecordLinkSection(records: links.samePlace, title: "같은 장소의 다른 기록", id: "samePlaceSection")
            }
            if !links.withSame.isEmpty {
                RecordLinkSection(records: links.withSame, title: links.withSameTitle, id: "withSameSection")
            }
            // 만든 날 · 고친 날은 내용이 아니라 꼬리말 — 흰 상자 없이 맨 아래에 작게 (1.1.12 · 이슈 113 · 디자인 정리 2).
            Section {
            } footer: {
                Text("만든 날 \(record.createdAt.formatted(date: .abbreviated, time: .shortened)) · 고친 날 \(record.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.scaled(12))
                    .foregroundStyle(Color.muted)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.ground)
        .navigationTitle(record.type.label)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button {
                        editing = true
                    } label: {
                        Label("편집", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        confirmingDelete = true
                    } label: {
                        Label("삭제", systemImage: "trash")
                    }
                } label: {
                    Label("더보기", systemImage: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $editing) {
            RecordEditView(mode: .edit(record)) { _ in }
        }
        .task(id: record.updatedAt) { links = RecordLinks.load(for: record, in: context) }
        .sheet(isPresented: $rescheduling) {
            RescheduleSheet(record: record) { copy in
                rescheduledText = "\(copy.dateText(style: .long))에 새 약속을 만들었습니다. 홈의 다가오는 만남에서 볼 수 있습니다."
            }
        }
        .onAppear {
            // 화면 이동 시험: -editRecord 면 수정 시트를 바로 연다 (한 번만 · 이슈 77).
            if !appliedArguments {
                appliedArguments = true
                if LaunchArguments.current.editRecord { editing = true }
            }
        }
        .modifier(TalkItemAlerts(removing: $removingTalk, error: $saveError, store: PersonStore(context: context)))
        .fullScreenCover(item: $viewingPhoto) { photo in
            RecordPhotoViewer(photos: record.isGone ? [] : record.sortedPhotos, selection: photo.uuid)
        }
        .confirmationDialog("삭제", isPresented: $confirmingDelete, titleVisibility: .hidden) {
            Button("삭제", role: .destructive) { deleteRecord() }
            Button("취소", role: .cancel) {}
        } message: {
            // 문구는 창이 뜰 때 기록에서 바로 만든다 (이슈 19 · 170 — 따로 둔 상태를 읽으면 빈 글이 뜰 수 있었다).
            Text(record.isGone ? "" : record.deletionMessage(viewer: nil))
        }
        .confirmationDialog("안 만난 약속", isPresented: $confirmingNoShow, titleVisibility: .visible) {
            Button("안 만남으로 남기기") {
                // 이유를 한 줄 묻는다 — 이 창이 내려간 뒤에 띄운다(내려가는 중에 띄우면 묻힌다).
                noShowReason = ""
                Task {
                    try? await Task.sleep(for: .milliseconds(500))
                    askingNoShowReason = true
                }
            }
            Button("다른 날로 다시 잡기") { rescheduling = true }
            Button("기록 지우기", role: .destructive) {
                // 이 창이 내려간 뒤에 삭제 확인을 띄운다 — 내려가는 중에 띄우면 묻힌다.
                Task {
                    try? await Task.sleep(for: .milliseconds(500))
                    confirmingDelete = true
                }
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text("남겨 두면 타임라인에 흐리게 보이고, 만남을 세는 곳에서는 빠집니다.")
        }
        .alert("안 만남으로 남기기", isPresented: $askingNoShowReason) {
            TextField("만나지 못한 이유 (선택) — 예: 비가 와서 미룸", text: $noShowReason)
            Button("남기기") { setDidNotMeet(true, reason: noShowReason) }
            Button("취소", role: .cancel) {}
        } message: {
            Text("이유를 적으면 메모 맨 앞에 한 줄로 남습니다. 비워 두어도 됩니다.")
        }
        .alert(errorTitle, isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("닫기", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var typeLabel: some View {
        HStack(spacing: 8) {
            Image(systemName: record.type.symbol).foregroundStyle(Color.accent)
            Text(record.type.label).foregroundStyle(Color.accent)
        }
    }

    /// 기록 사진 (9판 · FR-058) — 두 줄 격자, 누르면 크게. 사진이 없으면 칸이 없다.
    @ViewBuilder
    private var photoSection: some View {
        let photos = record.sortedPhotos
        if !photos.isEmpty {
            Section("사진") {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(photos, id: \.uuid) { photo in
                        Button {
                            viewingPhoto = photo
                        } label: {
                            RecordPhotoTile(draft: DraftPhoto(existing: photo), record: record, fills: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("사진 크게 보기")
                    }
                }
                .padding(.vertical, 6)
            }
        }
    }

    /// 결과를 적을 만남의 띠 (D-62) — 결과 적기(편집) · 그대로 만났어요 · 안 만났어요.
    /// 한 줄에 단추가 여럿이라 저마다 테두리 모양을 준다 — 꾸밈 없는 단추는 줄 전체를 눌러 모두 실행된다.
    private var awaitingBanner: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("예정이던 만남입니다", systemImage: "calendar.badge.clock")
                .font(.scaled(16, weight: .semibold))
                .foregroundStyle(Color.accent)
            Text("만난 결과를 메모 · 함께한 사람 · 장소에 적어 두세요. 고칠 것이 없으면 그대로 만났어요를 누르면 됩니다.")
                .font(.scaled(14))
                .foregroundStyle(Color.bodyText)
            HStack(spacing: 10) {
                Button {
                    editing = true
                } label: {
                    Text("결과 적기").font(.scaled(15, weight: .semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.accent)
                .accessibilityIdentifier("plannedWriteResult")
                Button {
                    confirmMet()
                } label: {
                    Text("그대로 만났어요").font(.scaled(15, weight: .medium))
                }
                .buttonStyle(.bordered)
                .tint(Color.accent)
                .accessibilityIdentifier("plannedMet")
            }
            Button {
                confirmingNoShow = true
            } label: {
                Text("안 만났어요").font(.scaled(14))
            }
            .buttonStyle(.borderless)
            .foregroundStyle(Color.muted)
            .accessibilityIdentifier("plannedNoShow")
        }
        .padding(.vertical, 6)
    }

    /// 안 만난 약속의 띠 (13판 · 이슈 117 · D-81) — 만나지 못한 약속으로 남았다는 것과 되돌리기.
    private var notMetBanner: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("안 만난 약속", systemImage: "calendar.badge.minus")
                .font(.scaled(16, weight: .semibold))
                .foregroundStyle(Color.muted)
            Text(rescheduledText ?? "만나지 못한 약속으로 남겨 두었습니다. 마지막 기록 · 연락 주기 · 돌아보기 · 관계도의 셈에는 들어가지 않습니다.")
                .font(.scaled(14))
                .foregroundStyle(Color.bodyText)
            Button {
                setDidNotMeet(false)
            } label: {
                Text("만난 기록으로 되돌리기").font(.scaled(15, weight: .medium))
            }
            .buttonStyle(.bordered)
            .tint(Color.accent)
            .accessibilityIdentifier("notMetUndo")
        }
        .padding(.vertical, 6)
        .accessibilityIdentifier("notMetBanner")
    }

    private func setDidNotMeet(_ value: Bool, reason: String? = nil) {
        do {
            try RecordStore(context: context).setDidNotMeet(record, value, reason: reason)
            if !value { rescheduledText = nil }
        } catch {
            errorTitle = "저장하지 못했습니다"
            errorMessage = "\(error.localizedDescription) 기기 저장 공간이 부족하지 않은지 확인한 뒤 다시 시도해 주세요."
        }
    }

    private func confirmMet() {
        do {
            try RecordStore(context: context).confirmMet(record)
        } catch {
            errorTitle = "저장하지 못했습니다"
            errorMessage = "\(error.localizedDescription) 기기 저장 공간이 부족하지 않은지 확인한 뒤 다시 시도해 주세요."
        }
    }

    private func deleteRecord() {
        do {
            try DeletionUndo.shared.delete(record, in: context)
            dismiss()
        } catch {
            errorTitle = "삭제하지 못했습니다"
            errorMessage = "\(error.localizedDescription) 기기 저장 공간이 부족하지 않은지 확인한 뒤 다시 시도해 주세요."
        }
    }
}
