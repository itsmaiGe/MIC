import SwiftUI
import AppKit
import ApplicationServices
import CoreBluetooth
import IOKit.hid
import Observation
import QuartzCore
import ServiceManagement

// MARK: - Borderless Transparent Floating Window (Zero Chrome, Full Keyboard Input)

final class FloatingRemoteWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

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
    private var hostingController: NSHostingController<AnyView>?
    private var hasPositionedWindow = false
    private var lastAutoHideTime: TimeInterval = 0
    private var dragStartMouse: NSPoint?
    private var dragStartWindowOrigin: NSPoint?
    private var preExpandOriginX: CGFloat?
    private var clampedExpandOriginX: CGFloat?
    private var appObservers: [NSObjectProtocol] = []
    private var permissionPollTimer: Timer?
    private var activeMappingGeneration: UInt64 = 0
    private var didStart = false

    func startIfNeeded() {
        guard !didStart else { return }
        didStart = true

        let (loadedConfig, loadErr) = configStore.loadOrCreate()
        model.config = loadedConfig
        model.configError = loadErr

        configStore.onExternalReload = { [weak self] newConfig in
            guard let self else { return }
            self.model.config = newConfig
            self.gesture.cancelAll()
            self.injector.invalidatePending()
            self.syncKeyMappingIfNeeded()
        }
        configStore.onError = { [weak self] err in
            self?.model.configError = err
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

        hidRemote.onOpenStateChange = { [weak self] isOpen, err in
            guard let self else { return }
            self.model.hidReady = isOpen
            self.model.hidError = err
            if !isOpen {
                self.model.mappingState = .permissionMissing
            }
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

        _ = hidRemote.start()
    }

    func shutdown() {
        stopPermissionPolling()
        recorder.stop()
        gesture.cancelAll()
        injector.invalidatePending()
        configStore.stopWatching()
        battery.stop(clearValue: false)
        hidRemote.stop()
        keyMapper.clearSync(timeoutSeconds: 2.0)

        if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }

        mainWindow?.delegate = nil
        mainWindow?.orderOut(nil)
        mainWindow = nil
        hostingController = nil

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
        } onChange: {
            DispatchQueue.main.async {
                let controller = AppController.shared
                controller.updateStatusItemButton()
                controller.observeStatusItemAppearance()
            }
        }
    }

    private func updateStatusItemButton() {
        guard let button = statusItem?.button else { return }
        button.image = StatusBarIcon.image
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
        refreshPermissionsAndSync()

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
        if let window = mainWindow, window.isVisible {
            hideMainWindow(autoHidden: false)
            return
        }
        // 避免点击菜单栏图标瞬间刚触发 windowDidResignKey 自动隐藏后又立刻弹回
        if ProcessInfo.processInfo.systemUptime - lastAutoHideTime < 0.25 {
            return
        }
        showMainWindow()
    }

    func hideMainWindow(autoHidden: Bool) {
        guard let window = mainWindow, window.isVisible else { return }
        endWindowDrag()
        if autoHidden {
            lastAutoHideTime = ProcessInfo.processInfo.systemUptime
        }
        window.orderOut(nil)
        clearWindowTransientState()
    }

    func updateWindowDrag() {
        guard let window = mainWindow else { return }
        let currentMouse = NSEvent.mouseLocation
        if let startMouse = dragStartMouse, let startOrigin = dragStartWindowOrigin {
            window.setFrameOrigin(
                NSPoint(
                    x: startOrigin.x + (currentMouse.x - startMouse.x),
                    y: startOrigin.y + (currentMouse.y - startMouse.y)
                )
            )
            preExpandOriginX = nil
            clampedExpandOriginX = nil
            hasPositionedWindow = true
        } else {
            dragStartMouse = currentMouse
            dragStartWindowOrigin = window.frame.origin
        }
    }

    func endWindowDrag() {
        dragStartMouse = nil
        dragStartWindowOrigin = nil
    }

    func showMainWindow() {
        let window = ensureMainWindow()
        onMenuOrWindowOpened()
        syncWindowSize(animated: false)
        if !hasPositionedWindow {
            positionWindowNearStatusItem(window)
            hasPositionedWindow = true
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func positionWindowNearStatusItem(_ window: NSWindow) {
        let size = window.frame.size
        if let button = statusItem?.button,
           let buttonWindow = button.window {
            let buttonRectInWindow = button.convert(button.bounds, to: nil)
            let buttonScreenRect = buttonWindow.convertToScreen(buttonRectInWindow)
            let screen = buttonWindow.screen ?? NSScreen.main
            let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

            var originX = buttonScreenRect.midX - size.width / 2
            originX = max(visible.minX + 12, min(originX, visible.maxX - 12 - size.width))
            let originY = max(visible.minY + 12, visible.maxY - size.height - 6)
            window.setFrameOrigin(NSPoint(x: originX, y: originY))
            return
        }
        window.center()
    }

    private func ensureMainWindow() -> NSWindow {
        if let existing = mainWindow {
            return existing
        }

        let rootView = AnyView(SettingsView(controller: self))
        let hosting = NSHostingController(rootView: rootView)
        hosting.safeAreaRegions = []
        hosting.sizingOptions = []
        hosting.view.wantsLayer = true
        hosting.view.layer?.backgroundColor = NSColor.clear.cgColor

        let initialSize = NSSize(width: RemoteLayout.overviewWidth, height: RemoteLayout.panelHeight)
        let window = FloatingRemoteWindow(
            contentRect: NSRect(origin: .zero, size: initialSize),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = hosting
        window.setContentSize(initialSize)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .floating
        window.collectionBehavior = [.moveToActiveSpace, .transient]
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.delegate = self

        hostingController = hosting
        mainWindow = window
        return window
    }

    /// 立式总览（276×464）与按键特写（548×464）之间平滑横展/收拢，左上角原生红绿灯保持不动
    func syncWindowSize(animated: Bool = true) {
        guard let window = mainWindow else { return }
        let isFocused = (ui.editingKey != nil)
        let targetContentSize = NSSize(
            width: isFocused ? RemoteLayout.focusWidth : RemoteLayout.overviewWidth,
            height: RemoteLayout.panelHeight
        )
        let targetFrameSize = window.frameRect(forContentRect: NSRect(origin: .zero, size: targetContentSize)).size
        var newFrame = window.frame
        let topY = newFrame.maxY
        newFrame.size = targetFrameSize
        newFrame.origin.y = topY - targetFrameSize.height

        if isFocused {
            let currentOriginX = window.frame.origin.x
            if let screen = window.screen ?? NSScreen.main {
                let visible = screen.visibleFrame
                if newFrame.maxX > visible.maxX - 12 {
                    let clampedX = max(visible.minX + 12, visible.maxX - 12 - newFrame.width)
                    if preExpandOriginX == nil {
                        preExpandOriginX = currentOriginX
                    }
                    clampedExpandOriginX = clampedX
                    newFrame.origin.x = clampedX
                }
            }
        } else {
            if let savedX = preExpandOriginX,
               let clampedX = clampedExpandOriginX,
               abs(window.frame.origin.x - clampedX) < 2 {
                newFrame.origin.x = savedX
            }
            preExpandOriginX = nil
            clampedExpandOriginX = nil
        }

        guard abs(window.frame.width - newFrame.width) > 0.5
            || abs(window.frame.height - newFrame.height) > 0.5
            || abs(window.frame.origin.x - newFrame.origin.x) > 0.5 else {
            return
        }

        if animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.34
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                window.animator().setFrame(newFrame, display: true)
            }
        } else {
            window.setFrame(newFrame, display: true)
        }
    }

    func windowWillClose(_ notification: Notification) {
        clearWindowTransientState()
    }

    func windowDidResignKey(_ notification: Notification) {
        hideMainWindow(autoHidden: true)
    }

    // MARK: - User Actions

    func quitApp() {
        NSApp.terminate(nil)
    }

    func togglePause() {
        model.isPaused.toggle()
        gesture.cancelAll()
        injector.invalidatePending()
        cancelShortcutRecording()

        if model.isPaused {
            model.mappingState = .paused
            battery.stop(clearValue: false)
            activeMappingGeneration = keyMapper.clearAsync()
        } else {
            if model.isConnected {
                battery.start(deviceUUID: model.deviceUUID)
            }
            syncKeyMappingIfNeeded()
        }
    }

    func selectKey(_ key: RemoteKey) {
        ui.closeDropdown()
        if ui.editingKey == key {
            closeEditor()
        } else {
            cancelShortcutRecording()
            ui.showResetAllConfirmation = false
            ui.showPermissionSheet = false
            ui.editingKey = key
            syncWindowSize(animated: true)
        }
    }

    func toggleEditing(for key: RemoteKey) {
        selectKey(key)
    }

    func closeEditor() {
        cancelShortcutRecording()
        ui.closeDropdown()
        guard ui.editingKey != nil else { return }
        ui.editingKey = nil
        syncWindowSize(animated: true)
    }

    func openPermissionSheet() {
        cancelShortcutRecording()
        ui.closeDropdown()
        ui.showResetAllConfirmation = false
        if ui.editingKey != nil {
            ui.editingKey = nil
            syncWindowSize(animated: true)
        }
        ui.showPermissionSheet = true
    }

    func dismissPermissionSheet() {
        ui.showPermissionSheet = false
        ui.hasDismissedPermissionPromptThisSession = true
    }

    func toggleDockMoreMenu() {
        if ui.activeDropdown == .dockMore {
            ui.closeDropdown()
        } else {
            ui.activeSubmenu = nil
            ui.activeDropdown = .dockMore
        }
    }

    func toggleActionDropdown(for key: RemoteKey, slot: BindingSlot) {
        let target: ActiveDropdown = .actionPicker(key: key, slot: slot)
        if ui.activeDropdown == target {
            ui.closeDropdown()
        } else {
            ui.activeSubmenu = nil
            ui.activeDropdown = target
        }
    }

    func handleEscapeKey() {
        if model.isRecordingShortcut {
            cancelShortcutRecording()
        } else if ui.activeDropdown != nil {
            if ui.activeSubmenu != nil {
                ui.activeSubmenu = nil
            } else {
                ui.closeDropdown()
            }
        } else if ui.editingKey != nil {
            closeEditor()
        } else if ui.showResetAllConfirmation {
            ui.showResetAllConfirmation = false
        } else if ui.showPermissionSheet {
            dismissPermissionSheet()
        } else {
            hideMainWindow(autoHidden: false)
        }
    }

    func clearWindowTransientState() {
        stopPermissionPolling()
        cancelShortcutRecording()
        ui.resetTransient()
        syncWindowSize(animated: false)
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
        injector.invalidatePending()
        NSApp.activate(ignoringOtherApps: true)
        mainWindow?.makeKeyAndOrderFront(nil)
        let target = RecorderTarget(key: key, slot: slot)
        model.recorderTarget = target
        recorder.start(
            targetWindow: mainWindow,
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
            model.statusNote = nil
        } catch {
            model.statusNote = "开机自启设置失败：\(error.localizedDescription)"
        }
        refreshLaunchAtLoginState()
    }

    func onMenuOrWindowOpened() {
        refreshPermissionsAndSync()
        refreshLaunchAtLoginState()
        battery.refreshIfStale()
        updatePermissionPollingState()
        if model.shouldShowPermissionBanner
            && !ui.hasDismissedPermissionPromptThisSession
            && ui.editingKey == nil {
            ui.showPermissionSheet = true
        }
    }

    func retryMappingSync() {
        syncKeyMappingIfNeeded()
    }

    func refreshPermissionsAndSync() {
        let prevListen = model.inputMonitoringState
        let prevPost = model.hasPostEventAccess
        let prevAX = model.hasAccessibility
        let prevHIDReady = model.hidReady

        refreshPermissions()
        battery.refreshAuthorization()

        // 若此前 HID 打开失败，或输入监控刚恢复，重新打开 HID 监听
        if model.hasInputMonitoring && (!hidRemote.isOpen || prevListen != .granted) {
            hidRemote.stop()
            _ = hidRemote.start()
        } else if !model.hasInputMonitoring && prevListen == .granted {
            hidRemote.stop()
            model.hidReady = false
            model.mappingState = .permissionMissing
            gesture.cancelAll()
            injector.invalidatePending()
        }

        if prevListen != model.inputMonitoringState
            || prevPost != model.hasPostEventAccess
            || prevAX != model.hasAccessibility
            || prevHIDReady != model.hidReady {
            syncKeyMappingIfNeeded()
        }

        if !model.shouldShowPermissionBanner {
            ui.showPermissionSheet = false
            ui.hasDismissedPermissionPromptThisSession = false
        }
        updatePermissionPollingState()
    }

    func openInputMonitoringSettings() {
        if model.inputMonitoringState == .unknown {
            _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
        }
        openSystemSettings(
            "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent",
            fallbackHint: "请手动打开：系统设置 → 隐私与安全性 → 输入监控"
        )
        startPermissionPolling()
    }

    func openAccessibilitySettings() {
        // 先通过 AXIsProcessTrustedWithOptions(prompt: true) 同步把本 App 注册进「设备控制和数据访问（辅助功能）」列表，
        // 同时请求 CGEvent 发送权限，避免列表里压根看不到 MIC
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        _ = CGRequestPostEventAccess()
        openSystemSettings(
            "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility",
            fallbackHint: "请手动打开：系统设置 → 隐私与安全性 → 设备控制和数据访问（辅助功能）"
        )
        startPermissionPolling()
    }

    func openBluetoothSettings() {
        openSystemSettings(
            "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth",
            fallbackHint: "请手动打开：系统设置 → 隐私与安全性 → 蓝牙"
        )
        startPermissionPolling()
    }

    // MARK: - Internal Event Handling

    private func applyUpdatedConfig(_ config: AppConfig) {
        let normalized = config.normalized()
        model.config = normalized
        model.configError = configStore.save(normalized)
        gesture.cancelAll()
        injector.invalidatePending()
        syncKeyMappingIfNeeded()
    }

    private func handleHIDConnection(connected: Bool, uuid: UUID?) {
        model.isConnected = connected
        model.deviceUUID = uuid
        if !connected {
            model.pressedKeys.removeAll()
            model.mappingState = .disconnected
            gesture.cancelAll()
            injector.invalidatePending()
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

        gesture.handleKeyEvent(
            key: key,
            isDown: isDown,
            config: model.config,
            isEnabled: model.canProcessRegularKeys
        )
    }

    private func syncKeyMappingIfNeeded() {
        guard model.isConnected else {
            model.mappingState = .disconnected
            return
        }
        guard !model.isPaused else {
            model.mappingState = .paused
            return
        }

        let allowMaskAll = model.canInjectEvents && model.hidReady
        model.mappingState = allowMaskAll ? .applying : .permissionMissing
        if !allowMaskAll {
            gesture.cancelAll()
            injector.invalidatePending()
        }

        let gen = keyMapper.applyAsync(config: model.config, canInjectEvents: allowMaskAll) { gen, ok, message in
            let controller = AppController.shared
            guard gen == controller.activeMappingGeneration else { return }
            guard controller.model.isConnected, !controller.model.isPaused else { return }
            if ok {
                controller.model.mappingState = allowMaskAll ? .active : .permissionMissing
                controller.model.statusNote = nil
            } else {
                controller.model.mappingState = .failed(message ?? "按键映射写入失败")
                controller.gesture.cancelAll()
                controller.injector.invalidatePending()
            }
        }
        activeMappingGeneration = gen
    }

    // MARK: - Permission Polling (Only While Window Visible & Missing)

    private func updatePermissionPollingState() {
        let visible = mainWindow?.isVisible ?? false
        if visible && model.shouldShowPermissionBanner {
            startPermissionPolling()
        } else {
            stopPermissionPolling()
        }
    }

    private func startPermissionPolling() {
        guard permissionPollTimer == nil else { return }
        permissionPollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { _ in
            let controller = AppController.shared
            let visible = controller.mainWindow?.isVisible ?? false
            guard visible && controller.model.shouldShowPermissionBanner else {
                controller.stopPermissionPolling()
                return
            }
            controller.refreshPermissionsAndSync()
        }
    }

    private func stopPermissionPolling() {
        permissionPollTimer?.invalidate()
        permissionPollTimer = nil
    }

    // MARK: - System State Helpers

    private func setupAppActivityObservers() {
        let nc = NotificationCenter.default
        let activeObs = nc.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { _ in
            let controller = AppController.shared
            controller.refreshPermissionsAndSync()
            controller.refreshLaunchAtLoginState()
        }
        let resignObs = nc.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { _ in
            AppController.shared.hideMainWindow(autoHidden: true)
        }
        appObservers = [activeObs, resignObs]
    }

    private func refreshPermissions() {
        switch IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) {
        case kIOHIDAccessTypeGranted:
            model.inputMonitoringState = .granted
        case kIOHIDAccessTypeDenied:
            model.inputMonitoringState = .denied
        default:
            model.inputMonitoringState = .unknown
        }
        let axTrusted = AXIsProcessTrusted()
        let postPreflight = CGPreflightPostEventAccess()
        model.hasAccessibility = axTrusted
        // CGPreflightPostEventAccess() 在同一进程内会缓存旧的 false 结果；
        // kTCCServicePostEvent 由父服务 kTCCServiceAccessibility 组合授权，AXIsProcessTrusted() 每次实时查询 tccd
        model.hasPostEventAccess = axTrusted || postPreflight
        model.bluetoothAuth = CBManager.authorization
    }

    private func refreshLaunchAtLoginState() {
        switch SMAppService.mainApp.status {
        case .enabled:
            model.launchAtLoginStatus = .enabled
        case .requiresApproval:
            model.launchAtLoginStatus = .requiresApproval
        default:
            model.launchAtLoginStatus = .disabled
        }
    }

    private func openSystemSettings(_ urlString: String, fallbackHint: String) {
        guard let url = URL(string: urlString), NSWorkspace.shared.open(url) else {
            model.statusNote = fallbackHint
            return
        }
    }
}

// MARK: - App Lifecycle & Main Entry

final class AppLifecycleDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        if let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let iconImage = NSImage(contentsOf: iconURL) {
            NSApp.applicationIconImage = iconImage
        }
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
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}
