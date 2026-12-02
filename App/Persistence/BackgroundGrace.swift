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
            if generation == mine { end() }
        }
    }

    static func end() {
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}
