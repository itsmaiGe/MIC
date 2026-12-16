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
    private let bleBridge = RemoteBLEBridge()
    private let voiceAudio = VoiceAudioBridge()
    private let recorder = ShortcutRecorderController()

    private var statusItem: NSStatusItem?
    private var mainWindow: NSWindow?
    private var hostingController: NSHostingController<AnyView>?
    private var hasPositionedWindow = false
    private var savedOverviewOrigin: NSPoint?
    private var transitionGeneration: UInt64 = 0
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
            self.bleBridge.setVoiceEnabled(newConfig.voiceMicEnabled)
            if !newConfig.voiceMicEnabled {
                self.voiceAudio.stopImmediately()
            }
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

        bleBridge.onBatteryUpdate = { [weak self] level in
            self?.model.batteryLevel = level
        }
        bleBridge.onAuthorizationUpdate = { [weak self] auth in
            self?.model.bluetoothAuth = auth
        }
        bleBridge.onVoiceReadyChange = { [weak self] ready in
            self?.model.isVoiceBridgeReady = ready
        }
        bleBridge.onVoiceLevelUpdate = { [weak self] level in
            self?.model.voiceInputLevel = level
        }
        bleBridge.onVoiceStreamStart = { [weak self] sampleRate in
            guard let self else { return }
            self.voiceAudio.streamStarted(sampleRate: sampleRate)
            DispatchQueue.main.async {
                self.model.isVoiceStreaming = true
            }
        }
        bleBridge.onVoicePCM = { [weak self] floats in
            self?.voiceAudio.write(floats)
        }
        bleBridge.onVoiceStreamStop = { [weak self] in
            guard let self else { return }
            self.voiceAudio.streamStopped()
            DispatchQueue.main.async {
                self.model.isVoiceStreaming = false
                self.model.voiceInputLevel = 0
            }
        }

        voiceAudio.onDeviceStateChange = { [weak self] device, isDefault in
            guard let self else { return }
            self.model.virtualMicDeviceName = device?.name
            self.model.isVirtualMicSystemDefault = isDefault
        }
        voiceAudio.refreshDeviceState()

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
        bleBridge.stop(clearValue: false)
        voiceAudio.stopImmediately()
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
            hideMainWindow()
        } else {
            showMainWindow()
        }
    }

    func hideMainWindow() {
        guard let window = mainWindow, window.isVisible else { return }
        window.orderOut(nil)
        clearWindowTransientState()
    }

    func markWindowManuallyDragged() {
        savedOverviewOrigin = nil
        hasPositionedWindow = true
    }

    func showMainWindow() {
        let window = ensureMainWindow()
        resetWindowToOverviewImmediately()
        if !hasPositionedWindow || !isWindowOnAnyVisibleScreen(window) {
            positionWindowNearStatusItem(window)
            hasPositionedWindow = true
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        // 必须在窗口可见之后再刷新并启动权限轮询，确保 window.isVisible 已为 true
        onMenuOrWindowOpened()
    }

    private func isWindowOnAnyVisibleScreen(_ window: NSWindow) -> Bool {
        let frame = window.frame
        return NSScreen.screens.contains { screen in
            let intersection = screen.visibleFrame.intersection(frame)
            return !intersection.isNull && intersection.width >= 120 && intersection.height >= 160
        }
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

        let initialSize = NSSize(width: RemoteLayout.overviewWidth, height: RemoteLayout.overviewHeight)
        let window = FloatingRemoteWindow(
            contentRect: NSRect(origin: .zero, size: initialSize),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = hosting
        window.setContentSize(initialSize)
        window.isOpaque = false
        // 0.001 肉眼完全透明，同时保证 macOS 27 WindowServer 稳定命中本窗口、绝不点击穿透到底层应用
        window.backgroundColor = NSColor.black.withAlphaComponent(0.001)
        window.hasShadow = false
        window.level = .floating
        window.ignoresMouseEvents = false
        window.collectionBehavior = [.moveToActiveSpace, .transient]
        window.isMovable = true
        window.isMovableByWindowBackground = false
        window.isReleasedWhenClosed = false
        window.delegate = self

        hostingController = hosting
        mainWindow = window
        return window
    }

    /// 零卡顿两阶段画布切换：先在单帧内瞬时扩充透明画布（保持遥控器屏幕像素零位移），
    /// 再完全交给 SwiftUI GPU 合成 120Hz 丝滑放大特写与 3D 侧倾动画（绝不调用 window.animator().setFrame）
    private func expandCanvasAndFocus(_ key: RemoteKey) {
        transitionGeneration &+= 1
        let gen = transitionGeneration

        guard let window = mainWindow else {
            ui.isCanvasExpanded = true
            ui.canvasShiftCompensation = .zero
            ui.editingKey = key
            return
        }

        if ui.isCanvasExpanded {
            ui.canvasShiftCompensation = .zero
            ui.editingKey = key
            return
        }

        let oldOrigin = window.frame.origin
        let oldAppKitCenterY = RemoteLayout.overviewHeight - RemoteLayout.remoteOverviewCenter.y
        let newAppKitCenterY = RemoteLayout.focusHeight - RemoteLayout.remoteExpandedNeutralCenter.y
        let desiredX = oldOrigin.x + RemoteLayout.remoteOverviewCenter.x - RemoteLayout.remoteExpandedNeutralCenter.x
        let desiredY = oldOrigin.y + oldAppKitCenterY - newAppKitCenterY

        var clampedX = desiredX
        var clampedY = desiredY
        if let screen = window.screen ?? NSScreen.main {
            let visible = screen.visibleFrame
            clampedX = max(visible.minX + 12, min(desiredX, visible.maxX - 12 - RemoteLayout.focusWidth))
            clampedY = max(visible.minY + 12, min(desiredY, visible.maxY - 12 - RemoteLayout.focusHeight))
        }

        let compensation = CGSize(
            width: desiredX - clampedX,
            height: clampedY - desiredY
        )
        savedOverviewOrigin = oldOrigin

        let focusFrame = NSRect(
            x: clampedX,
            y: clampedY,
            width: RemoteLayout.focusWidth,
            height: RemoteLayout.focusHeight
        )

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ui.isCanvasExpanded = true
        ui.canvasShiftCompensation = compensation
        window.setFrame(focusFrame, display: true)
        window.contentView?.layoutSubtreeIfNeeded()
        CATransaction.commit()

        DispatchQueue.main.async { [weak self] in
            guard let self, self.transitionGeneration == gen else { return }
            self.ui.canvasShiftCompensation = .zero
            self.ui.editingKey = key
        }
    }

    /// 退出特写动画完成后，在单帧内无感收拢透明画布（遥控器屏幕位置保持零像素跳变）
    private func shrinkCanvasToOverviewIfIdle(expectedGeneration gen: UInt64) {
        guard transitionGeneration == gen,
              ui.editingKey == nil,
              ui.isCanvasExpanded,
              let window = mainWindow else {
            return
        }

        let curOrigin = window.frame.origin
        let oldAppKitCenterY = RemoteLayout.focusHeight - RemoteLayout.remoteExpandedNeutralCenter.y
        let newAppKitCenterY = RemoteLayout.overviewHeight - RemoteLayout.remoteOverviewCenter.y
        var ovX = curOrigin.x + RemoteLayout.remoteExpandedNeutralCenter.x - RemoteLayout.remoteOverviewCenter.x
        var ovY = curOrigin.y + oldAppKitCenterY - newAppKitCenterY

        if let screen = window.screen ?? NSScreen.main {
            let visible = screen.visibleFrame
            ovX = max(visible.minX + 12, min(ovX, visible.maxX - 12 - RemoteLayout.overviewWidth))
            ovY = max(visible.minY + 12, min(ovY, visible.maxY - 12 - RemoteLayout.overviewHeight))
        }

        let overviewFrame = NSRect(
            x: ovX,
            y: ovY,
            width: RemoteLayout.overviewWidth,
            height: RemoteLayout.overviewHeight
        )
        savedOverviewOrigin = nil

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ui.isCanvasExpanded = false
        ui.canvasShiftCompensation = .zero
        window.setFrame(overviewFrame, display: true)
        window.contentView?.layoutSubtreeIfNeeded()
        CATransaction.commit()
    }

    private func resetWindowToOverviewImmediately() {
        transitionGeneration &+= 1
        savedOverviewOrigin = nil
        ui.isCanvasExpanded = false
        ui.canvasShiftCompensation = .zero
        guard let window = mainWindow else { return }
        let overviewSize = NSSize(width: RemoteLayout.overviewWidth, height: RemoteLayout.overviewHeight)
        guard abs(window.frame.width - overviewSize.width) > 0.5
            || abs(window.frame.height - overviewSize.height) > 0.5 else {
            return
        }
        let curOrigin = window.frame.origin
        let oldAppKitCenterY = window.frame.height - RemoteLayout.remoteExpandedNeutralCenter.y
        let newAppKitCenterY = RemoteLayout.overviewHeight - RemoteLayout.remoteOverviewCenter.y
        var ovX = curOrigin.x + RemoteLayout.remoteExpandedNeutralCenter.x - RemoteLayout.remoteOverviewCenter.x
        var ovY = curOrigin.y + oldAppKitCenterY - newAppKitCenterY
        if let screen = window.screen ?? NSScreen.main {
            let visible = screen.visibleFrame
            ovX = max(visible.minX + 12, min(ovX, visible.maxX - 12 - RemoteLayout.overviewWidth))
            ovY = max(visible.minY + 12, min(ovY, visible.maxY - 12 - RemoteLayout.overviewHeight))
        }
        window.setFrame(NSRect(origin: NSPoint(x: ovX, y: ovY), size: overviewSize), display: false)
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
        injector.invalidatePending()
        cancelShortcutRecording()

        if model.isPaused {
            model.mappingState = .paused
            model.isVoiceStreaming = false
            model.voiceInputLevel = 0
            bleBridge.stop(clearValue: false)
            voiceAudio.stopImmediately()
            activeMappingGeneration = keyMapper.clearAsync()
        } else {
            if model.isConnected {
                bleBridge.start(deviceUUID: model.deviceUUID, voiceEnabled: model.config.voiceMicEnabled)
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
            expandCanvasAndFocus(key)
        }
    }

    func toggleEditing(for key: RemoteKey) {
        selectKey(key)
    }

    func closeEditor() {
        cancelShortcutRecording()
        ui.closeDropdown()
        guard ui.editingKey != nil || ui.isCanvasExpanded else { return }
        transitionGeneration &+= 1
        let gen = transitionGeneration
        ui.editingKey = nil
        ui.canvasShiftCompensation = .zero

        let delay: TimeInterval = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.16 : 0.34
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            self?.shrinkCanvasToOverviewIfIdle(expectedGeneration: gen)
        }
    }

    func openPermissionSheet() {
        cancelShortcutRecording()
        ui.closeDropdown()
        ui.showResetAllConfirmation = false
        if ui.editingKey != nil || ui.isCanvasExpanded {
            ui.editingKey = nil
            resetWindowToOverviewImmediately()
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
            hideMainWindow()
        }
    }

    func clearWindowTransientState() {
        stopPermissionPolling()
        cancelShortcutRecording()
        ui.resetTransient()
        resetWindowToOverviewImmediately()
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
        applyUpdatedConfig(.defaults, forceOverwrite: true)
    }

    func revealConfigFile() {
        NSWorkspace.shared.activateFileViewerSelecting([configStore.fileURL])
    }

    func toggleVoiceMicEnabled() {
        var config = model.config
        config.voiceMicEnabled.toggle()
        applyUpdatedConfig(config)
    }

    func selectVirtualMicAsSystemDefault() {
        if !voiceAudio.selectVirtualMicAsSystemDefaultInput() {
            model.statusNote = "未检测到虚拟麦克风驱动，请先安装 MICAudio.driver"
        } else {
            model.statusNote = nil
        }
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
        voiceAudio.refreshDeviceState()
        bleBridge.refreshIfStale()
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
        bleBridge.refreshAuthorization()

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

    private func applyUpdatedConfig(_ config: AppConfig, forceOverwrite: Bool = false) {
        let normalized = config.normalized()
        model.config = normalized
        model.configError = configStore.save(normalized, forceOverwrite: forceOverwrite)
        bleBridge.setVoiceEnabled(normalized.voiceMicEnabled)
        if !normalized.voiceMicEnabled {
            voiceAudio.stopImmediately()
            model.isVoiceStreaming = false
            model.voiceInputLevel = 0
        }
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
            model.isVoiceBridgeReady = false
            model.isVoiceStreaming = false
            model.voiceInputLevel = 0
            gesture.cancelAll()
            injector.invalidatePending()
            bleBridge.stop(clearValue: true)
            voiceAudio.stopImmediately()
            return
        }

        if !model.isPaused {
            bleBridge.start(deviceUUID: uuid, voiceEnabled: model.config.voiceMicEnabled)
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
            AppController.shared.hideMainWindow()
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
