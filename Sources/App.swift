import SwiftUI
import AppKit
import ApplicationServices
import CoreBluetooth
import IOKit.hid
import ServiceManagement

// MARK: - Coordinator Controller

final class AppController {
    static let shared = AppController()

    let model = AppModel()
    let ui = UIState()

    private let configStore = ConfigStore()
    private let hidRemote = HIDRemote()
    private let keyMapper = KeyMapper()
    private let gesture = GestureEngine()
    private let injector = EventInjector()
    private let battery = BatteryMonitor()
    private let recorder = ShortcutRecorderController()

    private var appObservers: [NSObjectProtocol] = []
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
        setupAppActivityObservers()

        hidRemote.start()
    }

    func shutdown() {
        recorder.stop()
        gesture.cancelAll()
        configStore.stopWatching()
        battery.stop(clearValue: false)
        hidRemote.stop()
        keyMapper.clearSync()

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
            keyMapper.clearAsync()
        } else {
            if model.isConnected {
                battery.start(deviceUUID: model.deviceUUID)
            }
            syncKeyMappingIfNeeded()
        }
    }

    func toggleEditing(for key: RemoteKey) {
        if ui.editingKey == key {
            closeEditor()
        } else {
            cancelShortcutRecording()
            ui.editingKey = key
        }
    }

    func closeEditor() {
        cancelShortcutRecording()
        ui.editingKey = nil
    }

    func clearWindowTransientState() {
        cancelShortcutRecording()
        ui.resetTransient()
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

    func resetKey(_ key: RemoteKey) {
        cancelShortcutRecording()
        var config = model.config
        config.setBinding(AppConfig.defaultBinding(for: key), for: key)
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

    func onMenuOrWindowOpened() {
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
        guard model.isConnected, !model.isPaused else { return }
        keyMapper.applyAsync(config: model.config, canInjectEvents: model.canInjectEvents) { [weak self] ok, message in
            guard let self else { return }
            if !ok {
                self.model.statusNote = message
            } else if !self.model.canInjectEvents {
                self.model.statusNote = "仅保留 Fn 映射（缺输入监控或辅助功能权限）"
            } else {
                self.model.statusNote = nil
            }
        }
    }

    // MARK: - System State Helpers

    private func setupAppActivityObservers() {
        let nc = NotificationCenter.default
        let activeObs = nc.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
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
                    if let win = NSApp.windows.first(where: { $0.identifier?.rawValue == "settings" || $0.title == "MIC" }) {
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

        Window("MIC", id: "settings") {
            SettingsView(controller: controller)
                .containerBackground(.thinMaterial, for: .window)
        }
        .windowResizability(.contentSize)
        .windowBackgroundDragBehavior(.enabled)
    }
}
