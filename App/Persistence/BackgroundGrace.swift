import SwiftData
import UIKit

/// **앱이 뒤로 갈 때 저장 · iCloud 내보내기가 끝날 시간을 시스템에 청한다** (이슈 153 · 빌드 90 실기기 크래시).
///
/// 크래시 로그: `EXC_CRASH (SIGKILL)` · `RUNNINGBOARD` 코드 `0xdead10cc` — 앱이 멈춤(suspend)에 들어가는 순간에도
/// 저장소(SQLite) 잠금을 쥐고 있어 시스템이 앱을 껐다. 그때 저장소 줄에서 돌던 일은 iCloud 동기화의 내보내기
/// (`NSCloudKitMirroringDelegate _performExportWithRequest` → 저장)였다. 자료는 잃지 않는다(SQLite 기록 · 다음에 켜면 다시 내보낸다).
///
/// 뒤로 갈 때 잠깐(최대 20초) 깨어 있을 시간을 받아 두면 내보내기가 잠금을 놓고 끝난다. 앞으로 나오면 바로 돌려준다.
@MainActor
enum BackgroundGrace {
    private static var task: UIBackgroundTaskIdentifier = .invalid
    /// 늦게 깬 대기가 새로 받은 시간을 놓지 않게 하는 번호.
    private static var generation = 0
    /// 저장소를 쓰고 있는 긴 일(`run`) 수 — 20초가 지나도 이것이 남아 있으면 끝날 때 놓는다 (이슈 172).
    private static var activeWork = 0
    private static var endWhenIdle = false

    static func begin(saving context: ModelContext) {
        end()
        generation += 1
        let mine = generation
        task = UIApplication.shared.beginBackgroundTask(withName: "SlowConnection.save") {
            // 시스템이 주는 시간이 다 되면 바로 놓는다 — 놓지 않으면 그것으로도 앱이 꺼진다.
            MainActor.assumeIsolated { end() }
        }
        if context.hasChanges {
            do {
                try context.save()
            } catch {
                print("⚠️ 뒤로 갈 때 저장 실패: \(error)")
            }
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(20))
            guard generation == mine else { return }
            // 아직 저장소를 쓰는 일이 있으면 그 일이 끝날 때 놓는다 — 잠금을 쥔 채 멈추면 0xdead10cc (이슈 172).
            if activeWork > 0 { endWhenIdle = true } else { end() }
        }
    }

    /// 시스템이 시간을 다 쓰라고 할 때 놓을 표 (메인 액터 객체라 닫힘에 넘길 수 있다).
    @MainActor
    private final class Ticket {
        var id: UIBackgroundTaskIdentifier = .invalid
        func finish() {
            guard id != .invalid else { return }
            UIApplication.shared.endBackgroundTask(id)
            id = .invalid
        }
    }

    /// **저장소를 오래 쓰는 일**(되살리기 · 지우기 · 내보내기 · 홈 새로 고침)을 앱이 뒤로 가도 끝낼 시간을 받아 돌린다 (이슈 172).
    static func run<T>(_ name: String, _ work: () async throws -> T) async rethrows -> T {
        let ticket = Ticket()
        ticket.id = UIApplication.shared.beginBackgroundTask(withName: "SlowConnection." + name) {
            MainActor.assumeIsolated { ticket.finish() }
        }
        activeWork += 1
        defer {
            activeWork -= 1
            ticket.finish()
            if activeWork == 0, endWhenIdle {
                endWhenIdle = false
                end()
            }
        }
        return try await work()
    }

    static func end() {
        endWhenIdle = false
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}
