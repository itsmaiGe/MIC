import Foundation

final class GestureEngine {
    var onAction: ((KeyAction) -> Void)?

    private struct PendingSingle {
        let work: DispatchWorkItem
        let deadlineNs: UInt64
    }

    private var pendingDoubleClick: [RemoteKey: PendingSingle] = [:]

    deinit {
        cancelAll()
    }

    func handleKeyEvent(key: RemoteKey, isDown: Bool, config: AppConfig, isEnabled: Bool) {
        guard isEnabled, isDown else { return }

        let binding = config.binding(for: key)
        if binding.single == .fn {
            return
        }

        handleKeyDown(key: key, binding: binding, timing: config.timing)
    }

    func cancelAll() {
        for item in pendingDoubleClick.values { item.work.cancel() }
        pendingDoubleClick.removeAll()
    }

    private func handleKeyDown(key: RemoteKey, binding: KeyBinding, timing: TimingConfig) {
        if binding.double == .none {
            fire(binding.single)
            return
        }

        let nowNs = DispatchTime.now().uptimeNanoseconds

        // 按单调时钟截止时间判断是否仍在双击窗口内，避免主线程卡顿时误判
        if let pending = pendingDoubleClick.removeValue(forKey: key) {
            pending.work.cancel()
            if nowNs <= pending.deadlineNs {
                fire(binding.double)
                return
            } else {
                fire(binding.single)
            }
        }

        let waitMs = max(80, timing.doubleClickMs)
        let deadlineNs = nowNs &+ UInt64(waitMs) * 1_000_000

        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            guard let entry = self.pendingDoubleClick[key], entry.deadlineNs == deadlineNs else { return }
            self.pendingDoubleClick.removeValue(forKey: key)
            self.fire(binding.single)
        }
        pendingDoubleClick[key] = PendingSingle(work: work, deadlineNs: deadlineNs)
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(waitMs), execute: work)
    }

    private func fire(_ action: KeyAction) {
        guard action != .none && action != .fn else { return }
        onAction?(action)
    }
}
