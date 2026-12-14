import Foundation

final class GestureEngine {
    var onAction: ((KeyAction) -> Void)?

    private struct PendingSingle {
        let work: DispatchWorkItem
        let deadlineNs: UInt64
    }

    private var heldKeys: Set<RemoteKey> = []
    private var pendingDoubleClick: [RemoteKey: PendingSingle] = [:]
    private var repeatDelayItems: [RemoteKey: DispatchWorkItem] = [:]
    private var repeatTimers: [RemoteKey: DispatchSourceTimer] = [:]

    deinit {
        cancelAll()
    }

    func handleKeyEvent(key: RemoteKey, isDown: Bool, config: AppConfig, isEnabled: Bool) {
        if !isEnabled {
            if !isDown {
                heldKeys.remove(key)
                cancelRepeat(for: key)
            }
            return
        }

        let binding = config.binding(for: key)
        if binding.single == .fn {
            return
        }

        if isDown {
            handleKeyDown(key: key, binding: binding, timing: config.timing)
        } else {
            handleKeyUp(key: key)
        }
    }

    func cancelAll() {
        for item in pendingDoubleClick.values { item.work.cancel() }
        pendingDoubleClick.removeAll()
        for item in repeatDelayItems.values { item.cancel() }
        repeatDelayItems.removeAll()
        for timer in repeatTimers.values { timer.cancel() }
        repeatTimers.removeAll()
        heldKeys.removeAll()
    }

    private func handleKeyDown(key: RemoteKey, binding: KeyBinding, timing: TimingConfig) {
        heldKeys.insert(key)
        cancelRepeat(for: key)

        if binding.double == .none {
            fire(binding.single)
            if binding.repeatOnHold && binding.single != .none {
                scheduleRepeat(
                    for: key,
                    action: binding.single,
                    initialDelayMs: timing.repeatDelayMs,
                    intervalMs: timing.repeatIntervalMs
                )
            }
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
                // 已超窗口，先补发上次单按再开启本次首击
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

            if self.heldKeys.contains(key) && binding.repeatOnHold && binding.single != .none {
                // 确保首次连发晚于双击结算至少一个 interval，不会在同一时刻连发两次
                let firstRepeatAtMs = max(timing.repeatDelayMs, waitMs + timing.repeatIntervalMs)
                let remainingDelay = max(timing.repeatIntervalMs, firstRepeatAtMs - waitMs)
                self.scheduleRepeat(
                    for: key,
                    action: binding.single,
                    initialDelayMs: remainingDelay,
                    intervalMs: timing.repeatIntervalMs
                )
            }
        }
        pendingDoubleClick[key] = PendingSingle(work: work, deadlineNs: deadlineNs)
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(waitMs), execute: work)
    }

    private func handleKeyUp(key: RemoteKey) {
        heldKeys.remove(key)
        cancelRepeat(for: key)
    }

    private func scheduleRepeat(for key: RemoteKey, action: KeyAction, initialDelayMs: Int, intervalMs: Int) {
        cancelRepeat(for: key)
        let delay = max(40, initialDelayMs)
        let interval = max(40, intervalMs)

        let startRepeat = DispatchWorkItem { [weak self] in
            guard let self, self.heldKeys.contains(key) else { return }
            self.repeatDelayItems.removeValue(forKey: key)
            self.fire(action)

            let timer = DispatchSource.makeTimerSource(queue: .main)
            timer.schedule(deadline: .now() + .milliseconds(interval), repeating: .milliseconds(interval))
            timer.setEventHandler { [weak self] in
                guard let self, self.heldKeys.contains(key) else {
                    self?.cancelRepeat(for: key)
                    return
                }
                self.fire(action)
            }
            self.repeatTimers[key] = timer
            timer.resume()
        }
        repeatDelayItems[key] = startRepeat
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(delay), execute: startRepeat)
    }

    private func cancelRepeat(for key: RemoteKey) {
        if let delayItem = repeatDelayItems.removeValue(forKey: key) {
            delayItem.cancel()
        }
        if let timer = repeatTimers.removeValue(forKey: key) {
            timer.cancel()
        }
    }

    private func fire(_ action: KeyAction) {
        guard action != .none && action != .fn else { return }
        onAction?(action)
    }
}
