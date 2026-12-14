import Foundation

final class GestureEngine {
    var onAction: ((KeyAction) -> Void)?

    private var heldKeys: Set<RemoteKey> = []
    private var pendingDoubleClick: [RemoteKey: DispatchWorkItem] = [:]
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
        // 选 Fn 的键由系统层 UserKeyMapping 直接处理，不走手势状态机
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
        for item in pendingDoubleClick.values { item.cancel() }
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
            // 无双击：按下即发（零延迟）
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

        // 有双击：若处于首击等待窗口内，则直接触发双击
        if let pending = pendingDoubleClick.removeValue(forKey: key) {
            pending.cancel()
            fire(binding.double)
            return
        }

        // 首击按下：从首击按下起等待 doubleClickMs
        let waitMs = max(80, timing.doubleClickMs)
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pendingDoubleClick.removeValue(forKey: key)
            self.fire(binding.single)
            if self.heldKeys.contains(key) && binding.repeatOnHold && binding.single != .none {
                let remainingDelay = max(0, timing.repeatDelayMs - waitMs)
                self.scheduleRepeat(
                    for: key,
                    action: binding.single,
                    initialDelayMs: remainingDelay,
                    intervalMs: timing.repeatIntervalMs
                )
            }
        }
        pendingDoubleClick[key] = work
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(waitMs), execute: work)
    }

    private func handleKeyUp(key: RemoteKey) {
        heldKeys.remove(key)
        cancelRepeat(for: key)
    }

    private func scheduleRepeat(for key: RemoteKey, action: KeyAction, initialDelayMs: Int, intervalMs: Int) {
        cancelRepeat(for: key)
        let delay = max(0, initialDelayMs)
        let interval = max(20, intervalMs)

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
