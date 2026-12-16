import Foundation
import AppKit
import CoreBluetooth
import Observation

// MARK: - 13 Keys (Physical Order)

enum RemoteKey: String, CaseIterable, Identifiable, Codable, Hashable {
    case power
    case voice
    case up
    case down
    case left
    case right
    case ok
    case back
    case home
    case menu
    case tv
    case volumeUp
    case volumeDown

    var id: String { rawValue }

    /// HID Usage Page 0x07 键码
    var usage: UInt16 {
        switch self {
        case .power: return 0x66
        case .voice: return 0x3E
        case .up: return 0x52
        case .down: return 0x51
        case .left: return 0x50
        case .right: return 0x4F
        case .ok: return 0x28
        case .back: return 0xF1
        case .home: return 0x4A
        case .menu: return 0x65
        case .tv: return 0x35
        case .volumeUp: return 0x80
        case .volumeDown: return 0x81
        }
    }

    var displayName: String {
        switch self {
        case .power: return "电源"
        case .voice: return "语音"
        case .up: return "上"
        case .down: return "下"
        case .left: return "左"
        case .right: return "右"
        case .ok: return "OK"
        case .back: return "返回"
        case .home: return "主页"
        case .menu: return "菜单"
        case .tv: return "TV"
        case .volumeUp: return "音量+"
        case .volumeDown: return "音量−"
        }
    }

    /// 0xF1 为保留用法，系统不会触发默认键盘事件，无需写入 UserKeyMapping 屏蔽项
    var needsHidutilMask: Bool {
        usage != 0xF1
    }

    var hidUsageFull: UInt64 {
        0x0700000000 | UInt64(usage)
    }

    static let managedHidUsages: Set<UInt64> = {
        Set(RemoteKey.allCases.filter(\.needsHidutilMask).map(\.hidUsageFull))
    }()

    private static let usageLookup: [UInt16: RemoteKey] = {
        Dictionary(uniqueKeysWithValues: RemoteKey.allCases.map { ($0.usage, $0) })
    }()

    static func fromUsage(_ usage: UInt16) -> RemoteKey? {
        usageLookup[usage]
    }
}

// MARK: - Action Models

enum ShortcutModifier: String, Codable, Hashable, CaseIterable {
    case control
    case option
    case shift
    case command

    var symbol: String {
        switch self {
        case .control: return "⌃"
        case .option: return "⌥"
        case .shift: return "⇧"
        case .command: return "⌘"
        }
    }

    var cgFlag: CGEventFlags {
        switch self {
        case .control: return .maskControl
        case .option: return .maskAlternate
        case .shift: return .maskShift
        case .command: return .maskCommand
        }
    }

    var virtualKeyCode: CGKeyCode {
        switch self {
        case .control: return 59
        case .option: return 58
        case .shift: return 56
        case .command: return 55
        }
    }

    static func from(eventFlags: NSEvent.ModifierFlags) -> [ShortcutModifier] {
        var list: [ShortcutModifier] = []
        if eventFlags.contains(.control) { list.append(.control) }
        if eventFlags.contains(.option) { list.append(.option) }
        if eventFlags.contains(.shift) { list.append(.shift) }
        if eventFlags.contains(.command) { list.append(.command) }
        return list
    }
}

struct ShortcutSpec: Codable, Equatable, Hashable {
    var keyCode: UInt16
    var modifiers: [ShortcutModifier]

    init(keyCode: UInt16, modifiers: [ShortcutModifier] = []) {
        self.keyCode = keyCode
        let set = Set(modifiers)
        self.modifiers = ShortcutModifier.allCases.filter { set.contains($0) }
    }

    var cgEventFlags: CGEventFlags {
        modifiers.reduce([]) { acc, mod in acc.union(mod.cgFlag) }
    }

    var displayTitle: String {
        let modStr = modifiers.map(\.symbol).joined()
        return modStr + ShortcutSpec.keyLabel(for: keyCode)
    }

    static func keyLabel(for keyCode: UInt16) -> String {
        switch keyCode {
        case 0: return "A"
        case 1: return "S"
        case 2: return "D"
        case 3: return "F"
        case 4: return "H"
        case 5: return "G"
        case 6: return "Z"
        case 7: return "X"
        case 8: return "C"
        case 9: return "V"
        case 11: return "B"
        case 12: return "Q"
        case 13: return "W"
        case 14: return "E"
        case 15: return "R"
        case 16: return "Y"
        case 17: return "T"
        case 18: return "1"
        case 19: return "2"
        case 20: return "3"
        case 21: return "4"
        case 22: return "6"
        case 23: return "5"
        case 24: return "="
        case 25: return "9"
        case 26: return "7"
        case 27: return "-"
        case 28: return "8"
        case 29: return "0"
        case 30: return "]"
        case 31: return "O"
        case 32: return "U"
        case 33: return "["
        case 34: return "I"
        case 35: return "P"
        case 36: return "回车"
        case 37: return "L"
        case 38: return "J"
        case 39: return "'"
        case 40: return "K"
        case 41: return ";"
        case 42: return "\\"
        case 43: return ","
        case 44: return "/"
        case 45: return "N"
        case 46: return "M"
        case 47: return "."
        case 48: return "Tab"
        case 49: return "空格"
        case 50: return "`"
        case 51: return "退格"
        case 53: return "Esc"
        case 76: return "Enter"
        case 96: return "F5"
        case 97: return "F6"
        case 98: return "F7"
        case 99: return "F3"
        case 100: return "F8"
        case 101: return "F9"
        case 103: return "F11"
        case 105: return "F13"
        case 107: return "F14"
        case 109: return "F10"
        case 110: return "菜单键"
        case 111: return "F12"
        case 113: return "F15"
        case 115: return "Home"
        case 116: return "PageUp"
        case 117: return "Delete"
        case 118: return "F4"
        case 119: return "End"
        case 120: return "F2"
        case 121: return "PageDown"
        case 122: return "F1"
        case 123: return "←"
        case 124: return "→"
        case 125: return "↓"
        case 126: return "↑"
        default: return "Key(\(keyCode))"
        }
    }
}

enum RightClickMode: String, Codable, Equatable, Hashable, CaseIterable {
    case contextKey
    case mouseCursor

    var displayName: String {
        switch self {
        case .contextKey: return "菜单键"
        case .mouseCursor: return "鼠标位置"
        }
    }
}

enum SystemAction: String, Codable, Equatable, Hashable, CaseIterable {
    case showDesktop
    case missionControl
    case appSwitch

    var displayName: String {
        switch self {
        case .showDesktop: return "显示桌面"
        case .missionControl: return "调度中心"
        case .appSwitch: return "切换应用"
        }
    }
}

enum MediaAction: String, Codable, Equatable, Hashable, CaseIterable {
    case playPause
    case previous
    case next
    case mute
    case volumeUp
    case volumeDown

    var displayName: String {
        switch self {
        case .playPause: return "播放暂停"
        case .previous: return "上一首"
        case .next: return "下一首"
        case .mute: return "静音"
        case .volumeUp: return "音量+"
        case .volumeDown: return "音量−"
        }
    }

    var nxKeyType: Int32 {
        switch self {
        case .playPause: return 16
        case .previous: return 18
        case .next: return 17
        case .mute: return 7
        case .volumeUp: return 0
        case .volumeDown: return 1
        }
    }
}

enum KeyAction: Codable, Equatable, Hashable {
    case shortcut(ShortcutSpec)
    case fn
    case rightClick(RightClickMode)
    case system(SystemAction)
    case media(MediaAction)
    case none

    private enum CodingKeys: String, CodingKey {
        case type
        case keyCode
        case modifiers
        case mode
        case action
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let type = try c.decode(String.self, forKey: .type)
        switch type {
        case "shortcut":
            let code = try c.decode(UInt16.self, forKey: .keyCode)
            let mods = try c.decodeIfPresent([ShortcutModifier].self, forKey: .modifiers) ?? []
            self = .shortcut(ShortcutSpec(keyCode: code, modifiers: mods))
        case "fn":
            self = .fn
        case "rightClick":
            let mode = try c.decode(RightClickMode.self, forKey: .mode)
            self = .rightClick(mode)
        case "system":
            let act = try c.decode(SystemAction.self, forKey: .action)
            self = .system(act)
        case "media":
            let act = try c.decode(MediaAction.self, forKey: .action)
            self = .media(act)
        case "none":
            self = .none
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .type,
                in: c,
                debugDescription: "不支持的动作类型：\(type)"
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .shortcut(let spec):
            try c.encode("shortcut", forKey: .type)
            try c.encode(spec.keyCode, forKey: .keyCode)
            if !spec.modifiers.isEmpty {
                try c.encode(spec.modifiers, forKey: .modifiers)
            }
        case .fn:
            try c.encode("fn", forKey: .type)
        case .rightClick(let mode):
            try c.encode("rightClick", forKey: .type)
            try c.encode(mode, forKey: .mode)
        case .system(let act):
            try c.encode("system", forKey: .type)
            try c.encode(act, forKey: .action)
        case .media(let act):
            try c.encode("media", forKey: .type)
            try c.encode(act, forKey: .action)
        case .none:
            try c.encode("none", forKey: .type)
        }
    }

    func displayTitle(isDoubleSlot: Bool = false) -> String {
        switch self {
        case .shortcut(let spec): return spec.displayTitle
        case .fn: return "Fn"
        case .rightClick(let mode): return mode == .contextKey ? "菜单键" : "右键 · 鼠标"
        case .system(let act): return act.displayName
        case .media(let act): return act.displayName
        case .none: return isDoubleSlot ? "无" : "不做任何事"
        }
    }
}

struct KeyBinding: Codable, Equatable {
    var single: KeyAction
    var double: KeyAction

    var isFn: Bool {
        single == .fn
    }
}

struct TimingConfig: Codable, Equatable {
    var doubleClickMs: Int = 250
}

struct AppConfig: Codable, Equatable {
    static let currentVersion = 1

    var version: Int = AppConfig.currentVersion
    var timing: TimingConfig = TimingConfig()
    var voiceMicEnabled: Bool = true
    var bindings: [String: KeyBinding]

    enum CodingKeys: String, CodingKey {
        case version
        case timing
        case voiceMicEnabled
        case bindings
    }

    init(
        version: Int = AppConfig.currentVersion,
        timing: TimingConfig = TimingConfig(),
        voiceMicEnabled: Bool = true,
        bindings: [String: KeyBinding]
    ) {
        self.version = version
        self.timing = timing
        self.voiceMicEnabled = voiceMicEnabled
        self.bindings = bindings
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? AppConfig.currentVersion
        timing = try c.decodeIfPresent(TimingConfig.self, forKey: .timing) ?? TimingConfig()
        voiceMicEnabled = try c.decodeIfPresent(Bool.self, forKey: .voiceMicEnabled) ?? true
        bindings = try c.decodeIfPresent([String: KeyBinding].self, forKey: .bindings) ?? [:]
    }

    func binding(for key: RemoteKey) -> KeyBinding {
        bindings[key.rawValue] ?? AppConfig.defaultBinding(for: key)
    }

    mutating func setBinding(_ binding: KeyBinding, for key: RemoteKey) {
        var normalized = binding
        if normalized.single == .fn {
            normalized.double = .none
        } else if normalized.double == .fn {
            normalized.double = .none
        }
        bindings[key.rawValue] = normalized
    }

    static func defaultBinding(for key: RemoteKey) -> KeyBinding {
        switch key {
        case .power:
            return KeyBinding(single: .shortcut(ShortcutSpec(keyCode: 53)), double: .none)
        case .voice:
            return KeyBinding(single: .fn, double: .none)
        case .up:
            return KeyBinding(
                single: .shortcut(ShortcutSpec(keyCode: 126)),
                double: .shortcut(ShortcutSpec(keyCode: 0, modifiers: [.command]))
            )
        case .down:
            return KeyBinding(single: .shortcut(ShortcutSpec(keyCode: 125)), double: .none)
        case .left:
            return KeyBinding(single: .shortcut(ShortcutSpec(keyCode: 123)), double: .media(.previous))
        case .right:
            return KeyBinding(single: .shortcut(ShortcutSpec(keyCode: 124)), double: .none)
        case .ok:
            return KeyBinding(single: .shortcut(ShortcutSpec(keyCode: 36)), double: .none)
        case .back:
            return KeyBinding(single: .shortcut(ShortcutSpec(keyCode: 51)), double: .none)
        case .home:
            return KeyBinding(single: .system(.showDesktop), double: .none)
        case .menu:
            return KeyBinding(single: .rightClick(.contextKey), double: .none)
        case .tv:
            return KeyBinding(single: .shortcut(ShortcutSpec(keyCode: 13, modifiers: [.command])), double: .none)
        case .volumeUp:
            return KeyBinding(single: .shortcut(ShortcutSpec(keyCode: 8, modifiers: [.command])), double: .none)
        case .volumeDown:
            return KeyBinding(single: .shortcut(ShortcutSpec(keyCode: 9, modifiers: [.command])), double: .none)
        }
    }

    static let defaults: AppConfig = {
        var map: [String: KeyBinding] = [:]
        for key in RemoteKey.allCases {
            map[key.rawValue] = defaultBinding(for: key)
        }
        return AppConfig(version: AppConfig.currentVersion, timing: TimingConfig(), bindings: map)
    }()

    func normalized() -> AppConfig {
        var copy = self
        copy.timing.doubleClickMs = max(80, min(1000, copy.timing.doubleClickMs))
        for key in RemoteKey.allCases {
            let b = copy.bindings[key.rawValue] ?? AppConfig.defaultBinding(for: key)
            copy.setBinding(b, for: key)
        }
        return copy
    }
}

// MARK: - Runtime State Enums

enum BindingSlot: Equatable, Hashable {
    case single
    case double
}

struct RecorderTarget: Equatable, Hashable {
    let key: RemoteKey
    let slot: BindingSlot
}

enum InputMonitoringState: Equatable {
    case granted
    case denied
    case unknown
}

enum MappingState: Equatable {
    case disconnected
    case paused
    case permissionMissing
    case applying
    case active
    case failed(String)
}

enum LaunchAtLoginStatus: Equatable {
    case enabled
    case requiresApproval
    case disabled
}

// MARK: - Observable UI & App State

enum ActiveDropdown: Equatable {
    case dockMore
    case actionPicker(key: RemoteKey, slot: BindingSlot)
}

enum ActionMenuSubmenu: Equatable {
    case rightClick
    case system
    case media

    var title: String {
        switch self {
        case .rightClick: return "右键"
        case .system: return "系统"
        case .media: return "媒体"
        }
    }
}

@Observable
final class UIState {
    var hoveredKey: RemoteKey?
    var editingKey: RemoteKey?
    var isCanvasExpanded: Bool = false
    var canvasShiftCompensation: CGSize = .zero
    var showResetAllConfirmation: Bool = false
    var showPermissionSheet: Bool = false
    var hasDismissedPermissionPromptThisSession: Bool = false
    var activeDropdown: ActiveDropdown?
    var activeSubmenu: ActionMenuSubmenu?

    func closeDropdown() {
        activeDropdown = nil
        activeSubmenu = nil
    }

    func resetTransient() {
        hoveredKey = nil
        editingKey = nil
        isCanvasExpanded = false
        canvasShiftCompensation = .zero
        showResetAllConfirmation = false
        showPermissionSheet = false
        activeDropdown = nil
        activeSubmenu = nil
    }
}

@Observable
final class AppModel {
    var config: AppConfig = .defaults
    var isConnected: Bool = false
    var hidReady: Bool = false
    var deviceUUID: UUID?
    var pressedKeys: Set<RemoteKey> = []
    var batteryLevel: Int?
    var isPaused: Bool = false

    // Independent capability states
    var inputMonitoringState: InputMonitoringState = .unknown
    var hasPostEventAccess: Bool = false
    var hasAccessibility: Bool = false
    var bluetoothAuth: CBManagerAuthorization = .notDetermined

    var mappingState: MappingState = .disconnected
    var launchAtLoginStatus: LaunchAtLoginStatus = .disabled
    var recorderTarget: RecorderTarget?

    // Remote BLE voice microphone & virtual audio driver state
    var isVoiceBridgeReady: Bool = false
    var isVoiceStreaming: Bool = false
    var voiceInputLevel: Float = 0
    var virtualMicDeviceName: String? = nil
    var isVirtualMicSystemDefault: Bool = false

    var hasVirtualMicDriver: Bool {
        virtualMicDeviceName != nil
    }

    // Separate error slots so permission hints never hide mapping/HID/config errors
    var hidError: String?
    var configError: String?
    var statusNote: String?

    var hasInputMonitoring: Bool {
        inputMonitoringState == .granted
    }

    var launchAtLogin: Bool {
        launchAtLoginStatus == .enabled || launchAtLoginStatus == .requiresApproval
    }

    /// 实际发送按键事件需要：读取 HID（输入监控）+ 发送 CGEvent（设备控制/辅助功能）
    var canInjectEvents: Bool {
        hasInputMonitoring && hasPostEventAccess
    }

    var canProcessRegularKeys: Bool {
        !isPaused
            && !isRecordingShortcut
            && canInjectEvents
            && hidReady
            && mappingState == .active
    }

    var isDimmed: Bool {
        !isConnected || isPaused
    }

    var isRecordingShortcut: Bool {
        recorderTarget != nil
    }

    var isLowBattery: Bool {
        if let level = batteryLevel {
            return level <= 15
        }
        return false
    }

    var batteryText: String {
        batteryLevel.map { "\($0)%" } ?? "--"
    }

    var batterySymbolName: String {
        guard let level = batteryLevel else { return "battery.0percent" }
        switch level {
        case 88...100: return "battery.100percent"
        case 63..<88: return "battery.75percent"
        case 38..<63: return "battery.50percent"
        case 13..<38: return "battery.25percent"
        default: return "battery.0percent"
        }
    }

    var connectionSummary: String {
        if isPaused {
            return isConnected ? "已暂停" : "已暂停（未连接）"
        }
        if !isConnected {
            return "未连接"
        }
        switch mappingState {
        case .applying: return "正在同步"
        case .failed: return "映射异常"
        default: return "已连接"
        }
    }

    var menuStatusLine: String {
        "\(connectionSummary) · 电量 \(batteryText)"
    }

    var needsBluetoothPermissionBanner: Bool {
        bluetoothAuth == .denied || bluetoothAuth == .restricted
    }

    var missingPermissions: [String] {
        var list: [String] = []
        if !hasInputMonitoring { list.append("输入监控") }
        if !hasPostEventAccess { list.append("设备控制和数据访问（辅助功能）") }
        if needsBluetoothPermissionBanner { list.append("蓝牙") }
        return list
    }

    var shouldShowPermissionBanner: Bool {
        !missingPermissions.isEmpty
    }

    var activeErrorMessage: String? {
        if let configError { return configError }
        if let hidError { return hidError }
        if case .failed(let msg) = mappingState { return msg }
        return statusNote
    }
}

// MARK: - Config Persistence & Safe External Hot Reload

final class ConfigStore {
    let directoryURL: URL
    let fileURL: URL

    var onExternalReload: ((AppConfig) -> Void)?
    var onError: ((String?) -> Void)?

    private var dirSource: DispatchSourceFileSystemObject?
    private var reloadWorkItem: DispatchWorkItem?
    private var lastWrittenData: Data?
    private(set) var isWriteProtected: Bool = false

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        self.directoryURL = appSupport.appendingPathComponent("MIC", isDirectory: true)
        self.fileURL = directoryURL.appendingPathComponent("config.json", isDirectory: false)
    }

    deinit {
        stopWatching()
    }

    func loadOrCreate() -> (config: AppConfig, error: String?) {
        ensureDirectory()
        if !FileManager.default.fileExists(atPath: fileURL.path) {
            isWriteProtected = false
            let defaults = AppConfig.defaults
            let err = save(defaults, forceOverwrite: true)
            return (defaults, err)
        }

        do {
            let data = try Data(contentsOf: fileURL)
            let decoded = try JSONDecoder().decode(AppConfig.self, from: data)
            if decoded.version > AppConfig.currentVersion {
                isWriteProtected = true
                return (
                    .defaults,
                    "配置文件版本（v\(decoded.version)）高于当前应用，已保留原文件并暂用默认映射。"
                )
            }
            isWriteProtected = false
            lastWrittenData = data
            return (decoded.normalized(), nil)
        } catch {
            isWriteProtected = true
            return (
                .defaults,
                "配置文件读取失败，已保留原文件并暂用默认映射：\(error.localizedDescription)"
            )
        }
    }

    @discardableResult
    func save(_ config: AppConfig, forceOverwrite: Bool = false) -> String? {
        if isWriteProtected && !forceOverwrite {
            return "原配置文件受损或版本过高，未覆盖磁盘文件；可修复该文件或点击「恢复全部默认」重建。"
        }
        ensureDirectory()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            let data = try encoder.encode(config.normalized())
            try data.write(to: fileURL, options: .atomic)
            isWriteProtected = false
            lastWrittenData = data
            return nil
        } catch {
            return "配置保存失败：\(error.localizedDescription)"
        }
    }

    func startWatching() {
        stopWatching()
        ensureDirectory()
        let fd = open(directoryURL.path, O_EVTONLY)
        guard fd >= 0 else { return }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .delete, .attrib],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            self?.scheduleReload()
        }
        // 捕获局部 fd，避免异步 cancel 误关新描述符或泄漏
        source.setCancelHandler {
            close(fd)
        }
        dirSource = source
        source.resume()
    }

    func stopWatching() {
        reloadWorkItem?.cancel()
        reloadWorkItem = nil
        dirSource?.cancel()
        dirSource = nil
    }

    private func ensureDirectory() {
        try? FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
    }

    private func scheduleReload() {
        reloadWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            guard FileManager.default.fileExists(atPath: self.fileURL.path) else { return }
            do {
                let data = try Data(contentsOf: self.fileURL)
                if data == self.lastWrittenData {
                    return
                }
                let decoded = try JSONDecoder().decode(AppConfig.self, from: data)
                if decoded.version > AppConfig.currentVersion {
                    self.isWriteProtected = true
                    self.onError?("外部配置文件版本过高（v\(decoded.version)），未加载。")
                    return
                }
                self.isWriteProtected = false
                self.lastWrittenData = data
                self.onError?(nil)
                self.onExternalReload?(decoded.normalized())
            } catch {
                self.isWriteProtected = true
                self.onError?("外部配置文件解析失败，已保留原文件。")
            }
        }
        reloadWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: item)
    }
}
