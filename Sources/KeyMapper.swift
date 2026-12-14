import Foundation

struct HIDKeyMappingEntry: Equatable, Hashable, Sendable {
    let src: UInt64
    let dst: UInt64
}

final class KeyMapper {
    static let fnDstUsage: UInt64 = 0xFF00000003
    private static let matchingJSON = #"{"VendorID":0x2717,"ProductID":0x32B8}"#

    private let queue = DispatchQueue(label: "com.local.MIC.keymapper", qos: .userInitiated)
    private let stateLock = NSLock()
    private var latestGeneration: UInt64 = 0
    private var preservedExternalEntries: [HIDKeyMappingEntry]?
    private var lastAppliedManagedEntries: Set<HIDKeyMappingEntry> = []

    /// 生成期望写入的 MIC 管理键位映射项
    static func desiredEntries(for config: AppConfig, canInjectEvents: Bool) -> [HIDKeyMappingEntry] {
        var entries: [HIDKeyMappingEntry] = []
        for key in RemoteKey.allCases {
            let binding = config.binding(for: key)
            if binding.single == .fn {
                entries.append(HIDKeyMappingEntry(src: key.hidUsageFull, dst: fnDstUsage))
            } else if canInjectEvents && key.needsHidutilMask {
                entries.append(HIDKeyMappingEntry(src: key.hidUsageFull, dst: 0))
            }
        }
        return entries
    }

    private func nextGeneration() -> UInt64 {
        stateLock.lock()
        defer { stateLock.unlock() }
        latestGeneration &+= 1
        return latestGeneration
    }

    private func isCurrentGeneration(_ gen: UInt64) -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return gen == latestGeneration
    }

    /// 异步幂等写入并回读校验；快速连改时自动跳过陈旧任务
    func applyAsync(
        config: AppConfig,
        canInjectEvents: Bool,
        completion: @escaping @Sendable (UInt64, Bool, String?) -> Void
    ) -> UInt64 {
        let gen = nextGeneration()
        let desired = KeyMapper.desiredEntries(for: config, canInjectEvents: canInjectEvents)
        queue.async {
            guard self.isCurrentGeneration(gen) else { return }
            let (ok, message) = self.applyEntriesSync(desiredManaged: desired)
            DispatchQueue.main.async {
                completion(gen, ok, message)
            }
        }
        return gen
    }

    /// 异步恢复（仅移除 MIC 管理的项，保留本会话前已有的非 MIC 映射）
    func clearAsync(completion: (@Sendable (UInt64, Bool, String?) -> Void)? = nil) -> UInt64 {
        let gen = nextGeneration()
        queue.async {
            guard self.isCurrentGeneration(gen) else { return }
            let (ok, message) = self.restoreNonManagedSync()
            DispatchQueue.main.async {
                completion?(gen, ok, message)
            }
        }
        return gen
    }

    /// 退出前有限时间同步清理，避免主线程无限阻塞
    func clearSync(timeoutSeconds: TimeInterval = 2.0) {
        _ = nextGeneration()
        let done = DispatchSemaphore(value: 0)
        queue.async {
            _ = self.restoreNonManagedSync()
            done.signal()
        }
        _ = done.wait(timeout: .now() + timeoutSeconds)
    }

    // MARK: - Internal Sync Operations (runs on serial queue)

    private func applyEntriesSync(desiredManaged: [HIDKeyMappingEntry]) -> (Bool, String?) {
        let readResult = readCurrentEntries()
        guard case .success(let current) = readResult else {
            if case .failure(let msg) = readResult {
                return (false, msg)
            }
            return (false, "无法读取设备当前键位映射")
        }

        // 首次接管时记录非 MIC 管理的外部映射，避免后续清空误删
        if preservedExternalEntries == nil {
            preservedExternalEntries = current.filter { !RemoteKey.managedHidUsages.contains($0.src) }
        }
        let external = preservedExternalEntries ?? []
        let combined = external + desiredManaged
        let combinedSet = Set(combined)

        if Set(current) == combinedSet {
            lastAppliedManagedEntries = Set(desiredManaged)
            return (true, nil)
        }

        if let err = writeEntries(combined) {
            return (false, err)
        }

        switch readCurrentEntries() {
        case .success(let readBack):
            if Set(readBack) == combinedSet {
                lastAppliedManagedEntries = Set(desiredManaged)
                return (true, nil)
            }
            return (false, "hidutil 回读校验不一致（期望 \(combinedSet.count) 条，实得 \(readBack.count) 条）")
        case .failure(let msg):
            return (false, msg)
        }
    }

    private func restoreNonManagedSync() -> (Bool, String?) {
        let readResult = readCurrentEntries()
        guard case .success(let current) = readResult else {
            return (false, "无法读取当前映射")
        }

        // 只移除 MIC 管理范围内的映射，保留任何非 MIC 项
        let kept = current.filter { !RemoteKey.managedHidUsages.contains($0.src) }
        if Set(current) == Set(kept) {
            lastAppliedManagedEntries.removeAll()
            preservedExternalEntries = nil
            return (true, nil)
        }

        if let err = writeEntries(kept) {
            return (false, err)
        }
        lastAppliedManagedEntries.removeAll()
        preservedExternalEntries = nil
        return (true, nil)
    }

    private func writeEntries(_ entries: [HIDKeyMappingEntry]) -> String? {
        let payload: [String: Any] = [
            "UserKeyMapping": entries.map {
                [
                    "HIDKeyboardModifierMappingSrc": $0.src,
                    "HIDKeyboardModifierMappingDst": $0.dst,
                ]
            }
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8) else {
            return "hidutil 参数序列化失败"
        }

        let res = runHidutil(["property", "--matching", KeyMapper.matchingJSON, "--set", json])
        if res.timedOut {
            return "hidutil 写入超时"
        }
        if res.status != 0 {
            let detail = res.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            return detail.isEmpty
                ? "hidutil 写入失败（exit \(res.status)）"
                : "hidutil 写入失败：\(detail)"
        }
        return nil
    }

    private enum ReadResult {
        case success([HIDKeyMappingEntry])
        case failure(String)
    }

    private func readCurrentEntries() -> ReadResult {
        let res = runHidutil(["property", "--matching", KeyMapper.matchingJSON, "--get", "UserKeyMapping"])
        if res.timedOut {
            return .failure("hidutil 读取超时")
        }
        guard res.status == 0 else {
            let detail = res.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            return .failure(detail.isEmpty ? "hidutil 读取失败（exit \(res.status)）" : "hidutil 读取失败：\(detail)")
        }
        guard let parsed = KeyMapper.parseHidutilOutput(res.stdout) else {
            return .failure("hidutil 输出格式无法解析")
        }
        return .success(parsed)
    }

    private func runHidutil(
        _ args: [String],
        timeoutSeconds: TimeInterval = 5.0
    ) -> (status: Int32, stdout: String, stderr: String, timedOut: Bool) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/hidutil")
        proc.arguments = args
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        do {
            try proc.run()
        } catch {
            return (-1, "", error.localizedDescription, false)
        }

        // 并发排空 stdout/stderr，避免管道满时阻塞
        var outData = Data()
        var errData = Data()
        let ioGroup = DispatchGroup()

        ioGroup.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            ioGroup.leave()
        }
        ioGroup.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            ioGroup.leave()
        }

        let exited = DispatchSemaphore(value: 0)
        proc.terminationHandler = { _ in exited.signal() }

        let timedOut = (exited.wait(timeout: .now() + timeoutSeconds) == .timedOut)
        if timedOut {
            proc.terminate()
            _ = exited.wait(timeout: .now() + 0.5)
        }
        _ = ioGroup.wait(timeout: .now() + 1.0)

        let outStr = String(data: outData, encoding: .utf8) ?? ""
        let errStr = String(data: errData, encoding: .utf8) ?? ""
        return (proc.terminationStatus, outStr, errStr, timedOut)
    }

    /// 区分合法空表、有效映射表与格式异常（返回 nil 表示解析异常）
    static func parseHidutilOutput(_ output: String) -> [HIDKeyMappingEntry]? {
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return []
        }
        if !trimmed.contains("RegistryID") && !trimmed.contains("UserKeyMapping") && !trimmed.contains("(") {
            return nil
        }

        var result: [HIDKeyMappingEntry] = []
        var src: UInt64?
        var dst: UInt64?
        for rawLine in output.split(separator: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line == "{" {
                src = nil
                dst = nil
            } else if line.hasPrefix("HIDKeyboardModifierMappingSrc") {
                src = parseUInt64Value(line)
            } else if line.hasPrefix("HIDKeyboardModifierMappingDst") {
                dst = parseUInt64Value(line)
            } else if line.hasPrefix("}") {
                if let s = src, let d = dst {
                    result.append(HIDKeyMappingEntry(src: s, dst: d))
                }
                src = nil
                dst = nil
            }
        }
        return result
    }

    private static func parseUInt64Value(_ line: String) -> UInt64? {
        guard let eq = line.firstIndex(of: "=") else { return nil }
        let rhs = line[line.index(after: eq)...]
            .trimmingCharacters(in: CharacterSet(charactersIn: " ;\""))
        if rhs.hasPrefix("0x") || rhs.hasPrefix("0X") {
            return UInt64(rhs.dropFirst(2), radix: 16)
        }
        return UInt64(rhs)
    }
}
