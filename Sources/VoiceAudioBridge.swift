import Foundation
import CoreAudio
import AudioToolbox
import os

// MARK: - Virtual Microphone Device Discovery & CoreAudio Helpers

struct VirtualMicDevice: Equatable {
    let id: AudioObjectID
    let uid: String
    let name: String
}

enum CoreAudioDeviceHelper {
    static let preferredUIDs: [String] = [
        "MICAudio2ch_UID",
        "MiRemoteV2ch_UID",
        "BlackHole2ch_UID",
    ]

    static func allDeviceIDs() -> [AudioObjectID] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size
        ) == noErr, size > 0 else {
            return []
        }
        let count = Int(size) / MemoryLayout<AudioObjectID>.size
        var ids = [AudioObjectID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &ids
        ) == noErr else {
            return []
        }
        return ids
    }

    static func hasStreams(_ deviceID: AudioObjectID, scope: AudioObjectPropertyScope) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &size) == noErr,
              size > 0 else {
            return false
        }
        let rawPtr = UnsafeMutableRawPointer.allocate(
            byteCount: Int(size),
            alignment: MemoryLayout<AudioBufferList>.alignment
        )
        defer { rawPtr.deallocate() }
        let listPtr = rawPtr.assumingMemoryBound(to: AudioBufferList.self)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, listPtr) == noErr else {
            return false
        }
        let buffers = UnsafeMutableAudioBufferListPointer(listPtr)
        return buffers.contains { $0.mNumberChannels > 0 }
    }

    static func stringProperty(_ deviceID: AudioObjectID, selector: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var ref: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = withUnsafeMutablePointer(to: &ref) { ptr in
            AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, ptr)
        }
        guard status == noErr, let cf = ref?.takeRetainedValue() else { return nil }
        return cf as String
    }

    /// 查找可用的虚拟麦克风回环设备（优先 MIC 自带 MICAudio 驱动，兼容 SayAll / BlackHole）
    static func findVirtualMicDevice() -> VirtualMicDevice? {
        var candidates: [VirtualMicDevice] = []
        for id in allDeviceIDs() {
            guard hasStreams(id, scope: kAudioDevicePropertyScopeOutput),
                  hasStreams(id, scope: kAudioDevicePropertyScopeInput),
                  let uid = stringProperty(id, selector: kAudioDevicePropertyDeviceUID),
                  let name = stringProperty(id, selector: kAudioObjectPropertyName) else {
                continue
            }
            candidates.append(VirtualMicDevice(id: id, uid: uid, name: name))
        }

        for preferred in preferredUIDs {
            if let hit = candidates.first(where: { $0.uid == preferred }) {
                return hit
            }
        }
        return candidates.first(where: {
            $0.name == "MIC 遥控器" || $0.name.hasPrefix("BlackHole") || $0.name == "SayAll" || $0.name == "MiRemoteV 2ch"
        })
    }

    static func defaultInputDeviceID() -> AudioObjectID? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id
        ) == noErr, id != kAudioObjectUnknown else {
            return nil
        }
        return id
    }

    @discardableResult
    static func setDefaultInputDevice(_ deviceID: AudioObjectID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var target = deviceID
        let size = UInt32(MemoryLayout<AudioObjectID>.size)
        return AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, size, &target
        ) == noErr
    }

    /// 自动修复虚拟回环设备的静音或 0 音量，避免系统默认静音导致无声
    static func ensureDeviceAudible(_ deviceID: AudioObjectID) {
        let scopes: [AudioObjectPropertyScope] = [
            kAudioDevicePropertyScopeOutput,
            kAudioDevicePropertyScopeInput,
        ]
        let elements: [AudioObjectPropertyElement] = [kAudioObjectPropertyElementMain, 1, 2]

        for scope in scopes {
            for element in elements {
                var muteAddr = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyMute,
                    mScope: scope,
                    mElement: element
                )
                if AudioObjectHasProperty(deviceID, &muteAddr) {
                    var settable: DarwinBoolean = false
                    if AudioObjectIsPropertySettable(deviceID, &muteAddr, &settable) == noErr, settable.boolValue {
                        var unmuted: UInt32 = 0
                        _ = AudioObjectSetPropertyData(
                            deviceID, &muteAddr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &unmuted
                        )
                    }
                }

                var volAddr = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyVolumeScalar,
                    mScope: scope,
                    mElement: element
                )
                if AudioObjectHasProperty(deviceID, &volAddr) {
                    var settable: DarwinBoolean = false
                    if AudioObjectIsPropertySettable(deviceID, &volAddr, &settable) == noErr, settable.boolValue {
                        var vol: Float32 = 1.0
                        _ = AudioObjectSetPropertyData(
                            deviceID, &volAddr, 0, nil, UInt32(MemoryLayout<Float32>.size), &vol
                        )
                    }
                }
            }
        }
    }
}

// MARK: - Lock-Protected Real-Time Float Ring Buffer

private final class VoiceRingBuffer {
    private var storage: [Float]
    private var readIndex = 0
    private var writeIndex = 0
    private var fillCount = 0
    private var hadAudio = false
    private var rendering = false
    private var submissionsInProgress = 0
    private let lock = NSLock()

    init(capacity: Int) {
        self.storage = [Float](repeating: 0, count: max(1, capacity))
    }

    func write(_ samples: [Float]) {
        guard !samples.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        hadAudio = true
        let cap = storage.count
        for s in samples {
            storage[writeIndex] = s
            writeIndex = (writeIndex + 1) % cap
            if fillCount == cap {
                readIndex = (readIndex + 1) % cap
            } else {
                fillCount += 1
            }
        }
    }

    func beginRendering() {
        lock.lock()
        rendering = true
        lock.unlock()
    }

    func submit(into destination: UnsafeMutablePointer<Float>, count: Int, enqueue: () -> Void) {
        lock.lock()
        let shouldEnqueue: Bool
        if rendering {
            let available = min(count, fillCount)
            let cap = storage.count
            for i in 0..<available {
                destination[i] = storage[readIndex]
                readIndex = (readIndex + 1) % cap
            }
            fillCount -= available
            if available < count {
                for i in available..<count {
                    destination[i] = 0
                }
            }
            submissionsInProgress += 1
            shouldEnqueue = true
        } else {
            shouldEnqueue = false
        }
        lock.unlock()

        guard shouldEnqueue else { return }
        defer {
            lock.lock()
            submissionsInProgress -= 1
            lock.unlock()
        }
        enqueue()
    }

    enum StopState {
        case noAudio
        case waiting
        case ready
    }

    func prepareToStop() -> StopState {
        lock.lock()
        defer { lock.unlock() }
        guard hadAudio else {
            rendering = false
            return .noAudio
        }
        guard fillCount == 0, submissionsInProgress == 0 else {
            return .waiting
        }
        rendering = false
        hadAudio = false
        return .ready
    }

    var hasSamples: Bool {
        lock.lock()
        defer { lock.unlock() }
        return fillCount > 0
    }

    func clear(capacity: Int? = nil) {
        lock.lock()
        defer { lock.unlock() }
        rendering = false
        readIndex = 0
        writeIndex = 0
        fillCount = 0
        hadAudio = false
        if let capacity, capacity > 0, capacity != storage.count {
            storage = [Float](repeating: 0, count: capacity)
        }
    }
}

// MARK: - Explicit-Device CoreAudio AudioQueue Playback

private final class VirtualMicAudioQueue {
    private static let bufferCount = 3
    private static let bufferDurationSeconds = 0.02
    private let queue: AudioQueueRef

    init(device: VirtualMicDevice, sampleRate: Double, ring: VoiceRingBuffer) throws {
        CoreAudioDeviceHelper.ensureDeviceAudible(device.id)

        var format = AudioStreamBasicDescription(
            mSampleRate: sampleRate,
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 4,
            mFramesPerPacket: 1,
            mBytesPerFrame: 4,
            mChannelsPerFrame: 1,
            mBitsPerChannel: 32,
            mReserved: 0
        )

        var created: AudioQueueRef?
        let createStatus = AudioQueueNewOutput(
            &format,
            { context, aq, buffer in
                guard let context else { return }
                let ring = Unmanaged<VoiceRingBuffer>.fromOpaque(context).takeUnretainedValue()
                let count = Int(buffer.pointee.mAudioDataBytesCapacity) / MemoryLayout<Float>.size
                ring.submit(
                    into: buffer.pointee.mAudioData.assumingMemoryBound(to: Float.self),
                    count: count
                ) {
                    buffer.pointee.mAudioDataByteSize = buffer.pointee.mAudioDataBytesCapacity
                    AudioQueueEnqueueBuffer(aq, buffer, 0, nil)
                }
            },
            Unmanaged.passUnretained(ring).toOpaque(),
            nil,
            nil,
            0,
            &created
        )
        guard createStatus == noErr, let aq = created else {
            throw NSError(domain: "VoiceAudioBridge", code: Int(createStatus), userInfo: [
                NSLocalizedDescriptionKey: "创建音频队列失败 (\(createStatus))"
            ])
        }

        do {
            let cfUID = device.uid as CFString
            var unmanagedUID: Unmanaged<CFString>? = Unmanaged.passUnretained(cfUID)
            let bindStatus: OSStatus = withExtendedLifetime(cfUID) {
                withUnsafePointer(to: &unmanagedUID) { ptr in
                    AudioQueueSetProperty(
                        aq,
                        kAudioQueueProperty_CurrentDevice,
                        ptr,
                        UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
                    )
                }
            }
            guard bindStatus == noErr else {
                throw NSError(domain: "VoiceAudioBridge", code: Int(bindStatus), userInfo: [
                    NSLocalizedDescriptionKey: "绑定虚拟麦克风设备失败 (\(bindStatus))"
                ])
            }

            let byteCount = UInt32(max(256, Int((sampleRate * Self.bufferDurationSeconds).rounded()))) * UInt32(MemoryLayout<Float>.size)
            for _ in 0..<Self.bufferCount {
                var buf: AudioQueueBufferRef?
                let allocStatus = AudioQueueAllocateBuffer(aq, byteCount, &buf)
                guard allocStatus == noErr, let allocated = buf else {
                    throw NSError(domain: "VoiceAudioBridge", code: Int(allocStatus), userInfo: [
                        NSLocalizedDescriptionKey: "分配音频缓冲失败 (\(allocStatus))"
                    ])
                }
                memset(allocated.pointee.mAudioData, 0, Int(byteCount))
                allocated.pointee.mAudioDataByteSize = byteCount
                let enqStatus = AudioQueueEnqueueBuffer(aq, allocated, 0, nil)
                guard enqStatus == noErr else {
                    throw NSError(domain: "VoiceAudioBridge", code: Int(enqStatus), userInfo: [
                        NSLocalizedDescriptionKey: "提交音频缓冲失败 (\(enqStatus))"
                    ])
                }
            }

            let startStatus = AudioQueueStart(aq, nil)
            guard startStatus == noErr else {
                throw NSError(domain: "VoiceAudioBridge", code: Int(startStatus), userInfo: [
                    NSLocalizedDescriptionKey: "启动音频输出失败 (\(startStatus))"
                ])
            }

            self.queue = aq
        } catch {
            AudioQueueDispose(aq, true)
            throw error
        }
    }

    func stopAfterPlayback() -> OSStatus {
        AudioQueueStop(queue, false)
    }

    func isRunning() -> Bool {
        var running: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioQueueGetProperty(queue, kAudioQueueProperty_IsRunning, &running, &size) == noErr else {
            return false
        }
        return running != 0
    }

    func dispose() {
        AudioQueueDispose(queue, true)
    }
}

// MARK: - VoiceAudioBridge (Virtual Mic Loopback + Live System Device Observer)

final class VoiceAudioBridge {
    var onDeviceStateChange: ((VirtualMicDevice?, Bool) -> Void)?

    private let logger = Logger(subsystem: "com.local.MIC", category: "VoiceAudioBridge")
    private let stateQueue = DispatchQueue(label: "com.local.MIC.voice-audio", qos: .userInitiated)
    private let ring = VoiceRingBuffer(capacity: 16_000 * 4)

    private var activeQueue: VirtualMicAudioQueue?
    private var currentSampleRate: Double = 16_000
    private var sessionActive = false
    private var stopRequested = false
    private var drainGeneration: UInt64 = 0

    private var devicesListenerBlock: AudioObjectPropertyListenerBlock?
    private var defaultInputListenerBlock: AudioObjectPropertyListenerBlock?

    init() {
        installDeviceListeners()
    }

    deinit {
        removeDeviceListeners()
        stateQueue.sync {
            activeQueue?.dispose()
            activeQueue = nil
        }
    }

    func refreshDeviceState() {
        let device = CoreAudioDeviceHelper.findVirtualMicDevice()
        let isDefault: Bool
        if let device, let defID = CoreAudioDeviceHelper.defaultInputDeviceID() {
            isDefault = (defID == device.id)
        } else {
            isDefault = false
        }
        DispatchQueue.main.async { [weak self] in
            self?.onDeviceStateChange?(device, isDefault)
        }
    }

    @discardableResult
    func selectVirtualMicAsSystemDefaultInput() -> Bool {
        guard let device = CoreAudioDeviceHelper.findVirtualMicDevice() else { return false }
        CoreAudioDeviceHelper.ensureDeviceAudible(device.id)
        let ok = CoreAudioDeviceHelper.setDefaultInputDevice(device.id)
        refreshDeviceState()
        return ok
    }

    func streamStarted(sampleRate: Double) {
        stateQueue.async { [weak self] in
            guard let self else { return }
            let rate = (sampleRate.isFinite && sampleRate >= 8_000 && sampleRate <= 48_000) ? sampleRate : 16_000
            self.sessionActive = true
            self.drainGeneration &+= 1
            if abs(self.currentSampleRate - rate) > 1 {
                if !self.stopRequested {
                    self.disposeQueue()
                }
                self.ring.clear(capacity: Int(rate * 4))
                self.currentSampleRate = rate
            }
            if self.activeQueue == nil {
                self.startQueueLocked()
            }
        }
    }

    func write(_ floats: [Float]) {
        guard !floats.isEmpty else { return }
        stateQueue.async { [weak self] in
            guard let self, self.sessionActive, self.activeQueue != nil else { return }
            self.ring.write(floats)
        }
    }

    func streamStopped() {
        stateQueue.async { [weak self] in
            guard let self, self.sessionActive else { return }
            self.sessionActive = false
            if !self.stopRequested {
                self.beginDrainLocked()
            }
        }
    }

    func stopImmediately() {
        stateQueue.async { [weak self] in
            guard let self else { return }
            self.sessionActive = false
            self.stopRequested = false
            self.drainGeneration &+= 1
            self.disposeQueue()
            self.ring.clear()
        }
    }

    // MARK: - Internal Queue Lifecycle

    private func startQueueLocked() {
        guard let device = CoreAudioDeviceHelper.findVirtualMicDevice() else {
            logger.warning("No compatible virtual microphone HAL driver found")
            return
        }
        ring.beginRendering()
        do {
            activeQueue = try VirtualMicAudioQueue(device: device, sampleRate: currentSampleRate, ring: ring)
        } catch {
            logger.error("VirtualMicAudioQueue start failed: \(error.localizedDescription)")
            ring.clear()
            activeQueue = nil
        }
    }

    private func beginDrainLocked() {
        guard activeQueue != nil else { return }
        drainGeneration &+= 1
        let gen = drainGeneration
        let deadline = DispatchTime.now() + .milliseconds(2500)
        pollRingDrainLocked(generation: gen, deadline: deadline)
    }

    private func pollRingDrainLocked(generation: UInt64, deadline: DispatchTime) {
        guard generation == drainGeneration, !sessionActive, !stopRequested, let aq = activeQueue else { return }
        switch ring.prepareToStop() {
        case .noAudio:
            disposeQueue()
        case .ready:
            stopRequested = true
            let status = aq.stopAfterPlayback()
            if status == noErr {
                let stopDeadline = DispatchTime.now() + .milliseconds(1500)
                pollQueueStoppedLocked(deadline: stopDeadline)
            } else {
                finishDrainLocked()
            }
        case .waiting:
            if DispatchTime.now() >= deadline {
                disposeQueue()
                ring.clear()
            } else {
                stateQueue.asyncAfter(deadline: .now() + .milliseconds(15)) { [weak self] in
                    self?.pollRingDrainLocked(generation: generation, deadline: deadline)
                }
            }
        }
    }

    private func pollQueueStoppedLocked(deadline: DispatchTime) {
        guard stopRequested, let aq = activeQueue else { return }
        if !aq.isRunning() || DispatchTime.now() >= deadline {
            finishDrainLocked()
        } else {
            stateQueue.asyncAfter(deadline: .now() + .milliseconds(15)) { [weak self] in
                self?.pollQueueStoppedLocked(deadline: deadline)
            }
        }
    }

    private func finishDrainLocked() {
        disposeQueue()
        stopRequested = false
        if sessionActive || ring.hasSamples {
            startQueueLocked()
            if !sessionActive {
                beginDrainLocked()
            }
        }
    }

    private func disposeQueue() {
        activeQueue?.dispose()
        activeQueue = nil
    }

    // MARK: - CoreAudio System Device Listeners

    private func installDeviceListeners() {
        let sysObj = AudioObjectID(kAudioObjectSystemObject)
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.refreshDeviceState()
        }

        var devicesAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectAddPropertyListenerBlock(sysObj, &devicesAddr, stateQueue, block) == noErr {
            devicesListenerBlock = block
        }

        var defaultInAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectAddPropertyListenerBlock(sysObj, &defaultInAddr, stateQueue, block) == noErr {
            defaultInputListenerBlock = block
        }
    }

    private func removeDeviceListeners() {
        let sysObj = AudioObjectID(kAudioObjectSystemObject)
        if let block = devicesListenerBlock {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDevices,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            _ = AudioObjectRemovePropertyListenerBlock(sysObj, &addr, stateQueue, block)
            devicesListenerBlock = nil
        }
        if let block = defaultInputListenerBlock {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultInputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            _ = AudioObjectRemovePropertyListenerBlock(sysObj, &addr, stateQueue, block)
            defaultInputListenerBlock = nil
        }
    }
}
