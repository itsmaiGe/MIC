import Foundation

struct HIDKeyMappingEntry: Equatable, Hashable {
    let src: UInt64
    let dst: UInt64
}

final class KeyMapper {
    static let fnDstUsage: UInt64 = 0xFF00000003
    private static let matchingJSON = #"{"VendorID":0x2717,"ProductID":0x32B8}"#

    private let queue = DispatchQueue(label: "com.local.MIC.keymapper", qos: .userInitiated)

    /// 生成期望写入的 UserKeyMapping 整表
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

    /// 异步幂等写入并回读校验
    func applyAsync(config: AppConfig, canInjectEvents: Bool, completion: ((Bool, String?) -> Void)? = nil) {
        let desired = KeyMapper.desiredEntries(for: config, canInjectEvents: canInjectEvents)
        queue.async {
            let (ok, message) = self.applyEntriesSync(desired)
            DispatchQueue.main.async {
                completion?(ok, message)
            }
        }
    }

    /// 异步清空本设备 UserKeyMapping
    func clearAsync(completion: ((Bool, String?) -> Void)? = nil) {
        queue.async {
            let (ok, message) = self.applyEntriesSync([])
            DispatchQueue.main.async {
                completion?(ok, message)
            }
        }
    }

    /// 同步清空本设备 UserKeyMapping（供应用退出前调用）
    func clearSync() {
        queue.sync {
            _ = self.applyEntriesSync([])
        }
    }

    private func applyEntriesSync(_ desired: [HIDKeyMappingEntry]) -> (Bool, String?) {
        let desiredSet = Set(desired)
        if let current = readCurrentEntries(), Set(current) == desiredSet {
            return (true, nil)
        }

        let payload: [String: Any] = [
            "UserKeyMapping": desired.map {
                [
                    "HIDKeyboardModifierMappingSrc": $0.src,
                    "HIDKeyboardModifierMappingDst": $0.dst,
                ]
            }
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8) else {
            return (false, "hidutil 参数序列化失败")
        }

        let setRes = runHidutil(["property", "--matching", KeyMapper.matchingJSON, "--set", json])
        guard setRes.status == 0 else {
            return (false, "hidutil 写入失败（exit \(setRes.status)）")
        }

        guard let readBack = readCurrentEntries() else {
            return (false, "hidutil 回读失败")
        }
        if Set(readBack) == desiredSet {
            return (true, nil)
        }
        return (false, "hidutil 回读校验不一致（期望 \(desiredSet.count) 条，实得 \(readBack.count) 条）")
    }

    private func readCurrentEntries() -> [HIDKeyMappingEntry]? {
        let res = runHidutil(["property", "--matching", KeyMapper.matchingJSON, "--get", "UserKeyMapping"])
        guard res.status == 0 else { return nil }
        return KeyMapper.parseHidutilOutput(res.stdout)
    }

    private func runHidutil(_ args: [String]) -> (status: Int32, stdout: String, stderr: String) {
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
            return (-1, "", error.localizedDescription)
        }
        proc.waitUntilExit()
        let outStr = String(data: outPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let errStr = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return (proc.terminationStatus, outStr, errStr)
    }

    static func parseHidutilOutput(_ output: String) -> [HIDKeyMappingEntry] {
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
