import SwiftUI
import AppKit
import ApplicationServices
import CoreBluetooth
import IOKit.hid
import Observation
import ServiceManagement

// MARK: - Coordinator Controller

final class AppController: NSObject, NSWindowDelegate {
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

    private var statusItem: NSStatusItem?
    private var mainWindow: NSWindow?
    private var hasPositionedWindow = false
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
        setupStatusItem()
        observeStatusItemAppearance()

        hidRemote.start()
    }

    func shutdown() {
        recorder.stop()
        gesture.cancelAll()
        configStore.stopWatching()
        battery.stop(clearValue: false)
        hidRemote.stop()
        keyMapper.clearSync()

        if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }

        let nc = NotificationCenter.default
        for obs in appObservers { nc.removeObserver(obs) }
        appObservers.removeAll()
    }

    // MARK: - Status Bar & Independent Window

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.target = self
            button.action = #selector(handleStatusItemClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.toolTip = "MIC"
        }
        statusItem = item
        updateStatusItemButton()
    }

    private func observeStatusItemAppearance() {
        withObservationTracking {
            _ = model.isDimmed
            _ = model.isLowBattery
            _ = model.batteryLevel
            _ = model.menuStatusLine
        } onChange: { [weak self] in
            DispatchQueue.main.async {
                guard let self else { return }
                self.updateStatusItemButton()
                self.observeStatusItemAppearance()
            }
        }
    }

    private func updateStatusItemButton() {
        guard let button = statusItem?.button else { return }
        let image = NSImage(systemSymbolName: "av.remote", accessibilityDescription: "MIC")
        image?.isTemplate = true
        button.image = image
        button.alphaValue = model.isDimmed ? 0.45 : 1.0
        button.toolTip = "MIC · \(model.menuStatusLine)"

        if model.isLowBattery, let level = model.batteryLevel {
            button.title = " \(level)%"
            button.imagePosition = .imageLeading
        } else {
            button.title = ""
            button.imagePosition = .imageOnly
        }
    }

    @objc private func handleStatusItemClick(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || (event?.modifierFlags.contains(.control) == true) {
            showStatusContextMenu(from: sender)
        } else {
            toggleMainWindow()
        }
    }

    private func showStatusContextMenu(from button: NSStatusBarButton) {
        let menu = NSMenu()
        let statusEntry = NSMenuItem(title: model.menuStatusLine, action: nil, keyEquivalent: "")
        statusEntry.isEnabled = false
        menu.addItem(statusEntry)
        menu.addItem(.separator())

        let openItem = NSMenuItem(title: "打开 MIC", action: #selector(menuOpenWindow), keyEquivalent: "")
        openItem.target = self
        menu.addItem(openItem)

        let pauseTitle = model.isPaused ? "恢复映射" : "暂停映射"
        let pauseItem = NSMenuItem(title: pauseTitle, action: #selector(menuTogglePause), keyEquivalent: "")
        pauseItem.target = self
        menu.addItem(pauseItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 MIC", action: #selector(menuQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem?.menu = menu
        button.performClick(nil)
        statusItem?.menu = nil
    }

    @objc private func menuOpenWindow() {
        showMainWindow()
    }

    @objc private func menuTogglePause() {
        togglePause()
    }

    @objc private func menuQuit() {
        quitApp()
    }

    func toggleMainWindow() {
        if let window = mainWindow, window.isVisible, NSApp.isActive, window.isKeyWindow {
            window.orderOut(nil)
            clearWindowTransientState()
        } else {
            showMainWindow()
        }
    }

    func showMainWindow() {
        let window = ensureMainWindow()
        onMenuOrWindowOpened()
        if !hasPositionedWindow {
            window.center()
            hasPositionedWindow = true
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func ensureMainWindow() -> NSWindow {
        if let existing = mainWindow {
            return existing
        }

        let rootView = SettingsView(controller: self)
            .background(.thinMaterial)
            .ignoresSafeArea(.container, edges: .top)

        let hosting = NSHostingController(rootView: rootView)
        hosting.sizingOptions = [.preferredContentSize]

        let window = NSWindow(contentViewController: hosting)
        window.title = "MIC"
        window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.backgroundColor = .clear
        window.isOpaque = false
        window.standardWindowButton(.zoomButton)?.isEnabled = false
        window.delegate = self

        mainWindow = window
        return window
    }

    func windowWillClose(_ notification: Notification) {
        clearWindowTransientState()
    }

    // MARK: - User Actions

    func quitApp() {
        NSApp.terminate(nil)
    }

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
            ui.showResetAllConfirmation = false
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
        ui.showResetAllConfirmation = false
        applyUpdatedConfig(.defaults)
    }

    func revealConfigFile() {
        NSWorkspace.shared.activateFileViewerSelecting([configStore.fileURL])
    }

    func startShortcutRecording(for key: RemoteKey, slot: BindingSlot) {
        gesture.cancelAll()
        NSApp.activate(ignoringOtherApps: true)
        mainWindow?.makeKeyAndOrderFront(nil)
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

// MARK: - App Lifecycle & Main Entry

final class AppLifecycleDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        AppController.shared.startIfNeeded()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppController.shared.shutdown()
    }
}

@main
enum MICMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppLifecycleDelegate()
        app.delegate = delegate
        app.run()
    }
}
