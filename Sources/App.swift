import SwiftUI
import AppKit
import ApplicationServices
import CoreBluetooth
import Darwin
import IOKit.hid
import ServiceManagement

// MARK: - Coordinator Controller

final class AppController {
    static let shared = AppController()
    static let remoteMicBundleID = "com.hd838a.RemoteMic"

    let model = AppModel()

    private let configStore = ConfigStore()
    private let hidRemote = HIDRemote()
    private let keyMapper = KeyMapper()
    private let gesture = GestureEngine()
    private let injector = EventInjector()
    private let battery = BatteryMonitor()
    private let recorder = ShortcutRecorderController()

    private var workspaceObservers: [NSObjectProtocol] = []
    private var appObservers: [NSObjectProtocol] = []
    private var remoteMicExitSources: [pid_t: DispatchSourceProcess] = [:]
    private var quitFallbackWorkItem: DispatchWorkItem?
    private var takeoverWorkItem: DispatchWorkItem?
    private var didStart = false

    func startIfNeeded() {
        guard !didStart else { return }
        didStart = true

        model.config = configStore.loadOrCreate()
        configStore.onExternalReload = { [weak self] newConfig in
            guard let self else { return }
            self.model.config = newConfig
            self.gesture.cancelAll()
            self.syncKeyMappingIfNeeded()
        }
        configStore.startWatching()

        gesture.onAction = { [weak self] action in
            self?.injector.perform(action)
        }

        battery.onBatteryUpdate = { [weak self] level in
            self?.model.batteryLevel = level
        }
        battery.onAuthorizationUpdate = { [weak self] auth in
            self?.model.bluetoothAuth = auth
        }

        hidRemote.onConnectionChange = { [weak self] connected, uuid in
            self?.handleHIDConnection(connected: connected, uuid: uuid)
        }
        hidRemote.onKeyEvent = { [weak self] key, isDown in
            self?.handleHIDKeyEvent(key: key, isDown: isDown)
        }

        refreshPermissions()
        refreshLaunchAtLoginState()
        setupRemoteMicWatcher()
        setupAppActivityObservers()

        hidRemote.start()
    }

    func shutdown() {
        takeoverWorkItem?.cancel()
        takeoverWorkItem = nil
        quitFallbackWorkItem?.cancel()
        quitFallbackWorkItem = nil
        clearRemoteMicExitSources()
        recorder.stop()
        gesture.cancelAll()
        configStore.stopWatching()
        battery.stop(clearValue: false)
        hidRemote.stop()

        // 仅当无线麦未运行时清空本设备映射，避免覆盖无线麦正在使用的映射
        if !isRemoteMicProcessRunning() {
            keyMapper.clearSync()
        }

        let wsnc = NSWorkspace.shared.notificationCenter
        for obs in workspaceObservers { wsnc.removeObserver(obs) }
        workspaceObservers.removeAll()

        let nc = NotificationCenter.default
        for obs in appObservers { nc.removeObserver(obs) }
        appObservers.removeAll()
    }

    // MARK: - User Actions

    func togglePause() {
        model.isPaused.toggle()
        gesture.cancelAll()
        cancelShortcutRecording()

        if model.isPaused {
            battery.stop(clearValue: false)
            if !model.isStandby {
                keyMapper.clearAsync()
            }
        } else {
            if model.isConnected {
                battery.start(deviceUUID: model.deviceUUID)
            }
            syncKeyMappingIfNeeded()
        }
    }

    func updateAction(for key: RemoteKey, slot: BindingSlot, action: KeyAction) {
        var config = model.config
        var binding = config.binding(for: key)
        switch slot {
        case .single:
            binding.single = action
        case .double:
            binding.double = action
        }
        config.setBinding(binding, for: key)
        applyUpdatedConfig(config)
    }

    func updateRepeat(for key: RemoteKey, enabled: Bool) {
        var config = model.config
        var binding = config.binding(for: key)
        binding.repeatOnHold = enabled
        config.setBinding(binding, for: key)
        applyUpdatedConfig(config)
    }

    func resetToDefaults() {
        cancelShortcutRecording()
        applyUpdatedConfig(.defaults)
    }

    func revealConfigFile() {
        NSWorkspace.shared.activateFileViewerSelecting([configStore.fileURL])
    }

    func startShortcutRecording(for key: RemoteKey, slot: BindingSlot) {
        gesture.cancelAll()
        let target = RecorderTarget(key: key, slot: slot)
        model.recorderTarget = target
        recorder.start(
            onCapture: { [weak self] spec in
                guard let self else { return }
                self.model.recorderTarget = nil
                self.updateAction(for: key, slot: slot, action: .shortcut(spec))
            },
            onCancel: { [weak self] in
                self?.model.recorderTarget = nil
            }
        )
    }

    func cancelShortcutRecording() {
        recorder.stop()
        model.recorderTarget = nil
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            model.statusNote = "开机自启设置失败：\(error.localizedDescription)"
        }
        refreshLaunchAtLoginState()
    }

    func quitRemoteMicAndTakeOver() {
        let apps = runningRemoteMicApps()
        guard !apps.isEmpty else {
            scheduleTakeoverAfterRemoteMicExit()
            return
        }

        model.statusNote = "正在退出无线麦…"
        watchRemoteMicExit(for: apps)

        for app in apps {
            let pid = app.processIdentifier
            let accepted = app.terminate()
            // SayAll 为 LSUIElement 应用，NSRunningApplication.terminate() 发送的退出事件
            // 在部分状态下会被忽略；SayAll 自身监听了 SIGTERM 并转为正常的 NSApp.terminate(nil)。
            if !accepted, pid > 0 {
                _ = Darwin.kill(pid, SIGTERM)
            }
        }

        quitFallbackWorkItem?.cancel()
        let fallback = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let remaining = self.runningRemoteMicApps()
            guard !remaining.isEmpty else {
                self.scheduleTakeoverAfterRemoteMicExit()
                return
            }
            for app in remaining where app.processIdentifier > 0 {
                _ = Darwin.kill(app.processIdentifier, SIGTERM)
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                guard let self else { return }
                if self.runningRemoteMicApps().isEmpty {
                    if self.model.isRemoteMicRunning {
                        self.scheduleTakeoverAfterRemoteMicExit()
                    }
                } else {
                    self.model.statusNote = "未能自动退出无线麦，请从菜单栏手动退出无线麦。"
                }
            }
        }
        quitFallbackWorkItem = fallback
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: fallback)
    }

    func onMenuOrWindowOpened() {
        refreshRemoteMicStatus()
        refreshPermissionsAndSync()
        refreshLaunchAtLoginState()
        battery.refreshIfStale()
    }

    func refreshPermissionsAndSync() {
        let prevInputMonitoring = model.hasInputMonitoring
        let prevCanInject = model.canInjectEvents
        refreshPermissions()
        battery.refreshAuthorization()
        if !prevInputMonitoring && model.hasInputMonitoring {
            hidRemote.stop()
            hidRemote.start()
        }
        if prevCanInject != model.canInjectEvents {
            syncKeyMappingIfNeeded()
        }
    }

    func openInputMonitoringSettings() {
        _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
        openSystemSettings("x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")
    }

    func openAccessibilitySettings() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        openSystemSettings("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }

    func openBluetoothSettings() {
        openSystemSettings("x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth")
    }

    // MARK: - Internal Event Handling

    private func applyUpdatedConfig(_ config: AppConfig) {
        let normalized = config.normalized()
        model.config = normalized
        configStore.save(normalized)
        gesture.cancelAll()
        syncKeyMappingIfNeeded()
    }

    private func handleHIDConnection(connected: Bool, uuid: UUID?) {
        model.isConnected = connected
        model.deviceUUID = uuid
        if !connected {
            model.pressedKeys.removeAll()
            gesture.cancelAll()
            battery.stop(clearValue: true)
            return
        }

        if !model.isPaused {
            battery.start(deviceUUID: uuid)
        }
        syncKeyMappingIfNeeded()
    }

    private func handleHIDKeyEvent(key: RemoteKey, isDown: Bool) {
        if isDown {
            model.pressedKeys.insert(key)
        } else {
            model.pressedKeys.remove(key)
        }

        let shouldProcess = !model.isPaused
            && !model.isStandby
            && !model.isRecordingShortcut
            && model.canInjectEvents

        gesture.handleKeyEvent(
            key: key,
            isDown: isDown,
            config: model.config,
            isEnabled: shouldProcess
        )
    }

    private func syncKeyMappingIfNeeded() {
        guard model.isConnected, !model.isPaused, !model.isStandby else { return }
        keyMapper.applyAsync(config: model.config, canInjectEvents: model.canInjectEvents) { [weak self] ok, message in
            guard let self else { return }
            if !ok {
                self.model.statusNote = message
            } else if !self.model.canInjectEvents {
                self.model.statusNote = "仅写入 Fn 映射（缺输入监控或辅助功能权限）"
            } else {
                self.model.statusNote = nil
            }
        }
    }

    // MARK: - RemoteMic Coexistence

    private func runningRemoteMicApps() -> [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: AppController.remoteMicBundleID)
            .filter { !$0.isTerminated && $0.processIdentifier > 0 && Darwin.kill($0.processIdentifier, 0) == 0 }
    }

    private func isRemoteMicProcessRunning() -> Bool {
        !runningRemoteMicApps().isEmpty
    }

    private func clearRemoteMicExitSources() {
        for source in remoteMicExitSources.values {
            source.cancel()
        }
        remoteMicExitSources.removeAll()
    }

    private func watchRemoteMicExit(for apps: [NSRunningApplication]) {
        for app in apps {
            let pid = app.processIdentifier
            guard pid > 0, remoteMicExitSources[pid] == nil else { continue }
            let source = DispatchSource.makeProcessSource(
                identifier: pid,
                eventMask: .exit,
                queue: .main
            )
            source.setEventHandler { [weak self] in
                guard let self else { return }
                self.remoteMicExitSources[pid]?.cancel()
                self.remoteMicExitSources.removeValue(forKey: pid)
                self.scheduleTakeoverAfterRemoteMicExit()
            }
            remoteMicExitSources[pid] = source
            source.resume()
        }
    }

    private func refreshRemoteMicStatus() {
        let apps = runningRemoteMicApps()
        if !apps.isEmpty {
            if !model.isRemoteMicRunning {
                enterStandbyForRemoteMic()
            } else {
                watchRemoteMicExit(for: apps)
            }
        } else if model.isRemoteMicRunning {
            scheduleTakeoverAfterRemoteMicExit()
        }
    }

    private func setupRemoteMicWatcher() {
        let apps = runningRemoteMicApps()
        model.isRemoteMicRunning = !apps.isEmpty
        if !apps.isEmpty {
            watchRemoteMicExit(for: apps)
        }

        let wsnc = NSWorkspace.shared.notificationCenter
        let launchObs = wsnc.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self,
                  let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.bundleIdentifier == AppController.remoteMicBundleID else { return }
            self.enterStandbyForRemoteMic()
        }

        let termObs = wsnc.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self,
                  let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.bundleIdentifier == AppController.remoteMicBundleID else { return }
            self.scheduleTakeoverAfterRemoteMicExit()
        }

        workspaceObservers = [launchObs, termObs]
    }

    private func enterStandbyForRemoteMic() {
        takeoverWorkItem?.cancel()
        takeoverWorkItem = nil
        quitFallbackWorkItem?.cancel()
        quitFallbackWorkItem = nil
        model.isTakeoverPending = false
        model.isRemoteMicRunning = true
        gesture.cancelAll()
        watchRemoteMicExit(for: runningRemoteMicApps())
    }

    private func scheduleTakeoverAfterRemoteMicExit() {
        guard !isRemoteMicProcessRunning() else { return }
        quitFallbackWorkItem?.cancel()
        quitFallbackWorkItem = nil
        clearRemoteMicExitSources()
        model.isRemoteMicRunning = false
        model.isTakeoverPending = true
        takeoverWorkItem?.cancel()

        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.takeoverWorkItem = nil
            if self.isRemoteMicProcessRunning() {
                self.enterStandbyForRemoteMic()
                return
            }
            self.model.isTakeoverPending = false
            self.model.statusNote = nil
            self.refreshPermissions()
            self.syncKeyMappingIfNeeded()
        }
        takeoverWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: work)
    }

    // MARK: - System State Helpers

    private func setupAppActivityObservers() {
        let nc = NotificationCenter.default
        let activeObs = nc.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refreshRemoteMicStatus()
            self?.refreshPermissionsAndSync()
            self?.refreshLaunchAtLoginState()
        }
        appObservers = [activeObs]
    }

    private func refreshPermissions() {
        model.hasAccessibility = AXIsProcessTrusted()
        model.hasInputMonitoring = (IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted)
        model.bluetoothAuth = CBManager.authorization
    }

    private func refreshLaunchAtLoginState() {
        model.launchAtLogin = (SMAppService.mainApp.status == .enabled)
    }

    private func openSystemSettings(_ urlString: String) {
        if let url = URL(string: urlString) {
            NSWorkspace.shared.open(url)
        }
    }
}

// MARK: - App Lifecycle Delegate

final class AppLifecycleDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        AppController.shared.startIfNeeded()
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppController.shared.shutdown()
    }
}

// MARK: - SwiftUI Entry

@main
struct MICApp: App {
    @NSApplicationDelegateAdaptor(AppLifecycleDelegate.self) private var appDelegate
    @Environment(\.openWindow) private var openWindow

    let controller = AppController.shared

    init() {
        controller.startIfNeeded()
    }

    var body: some Scene {
        MenuBarExtra {
            Text(controller.model.menuStatusLine)
            Divider()
            Button(controller.model.isPaused ? "恢复映射" : "暂停映射") {
                controller.togglePause()
            }
            Button("设置…") {
                openWindow(id: "settings")
                DispatchQueue.main.async {
                    NSApp.activate(ignoringOtherApps: true)
                    if let win = NSApp.windows.first(where: { $0.title == "MIC 设置" }) {
                        win.makeKeyAndOrderFront(nil)
                    }
                }
                controller.onMenuOrWindowOpened()
            }
            Divider()
            Button("退出") {
                NSApp.terminate(nil)
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "av.remote")
                    .opacity(controller.model.isDimmed ? 0.45 : 1.0)
                if controller.model.isLowBattery, let level = controller.model.batteryLevel {
                    Text("\(level)%")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                }
            }
        }
        .menuBarExtraStyle(.menu)

        Window("MIC 设置", id: "settings") {
            SettingsView(controller: controller)
        }
        .windowResizability(.contentSize)
    }
}
