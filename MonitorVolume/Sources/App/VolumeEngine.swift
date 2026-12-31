import CoreAudio
import Foundation

/// Gives an output without a volume control one of its own.
///
/// A tap takes the sound other apps send to the device and mutes the original. A private aggregate
/// device then plays the tapped sound on the same output, scaled. Audio only runs while another app
/// plays, because running audio keeps the Mac awake.
final class VolumeEngine {
    struct Failure: Error, CustomStringConvertible {
        let step: String
        let status: OSStatus
        var description: String { "\(step) failed (\(status))" }
    }

    struct Measurements {
        var buffers = 0
        var inputPeak: Float = 0
        var outputPeak: Float = 0
        /// Time between a captured sound and its replay, in milliseconds.
        var delay = 0.0
        var longestDelay = 0.0
    }

    /// Owned by the audio thread, except `ramp.target`, which the main thread writes.
    fileprivate struct RenderState {
        var ramp: GainRamp
        var buffers = 0
        var inputPeak: Float = 0
        var outputPeak: Float = 0
        var delayTicks: UInt64 = 0
        var longestDelayTicks: UInt64 = 0
    }

    static let uidPrefix = "local.monitorvolume."
    private static let running = HAL.address(kAudioProcessPropertyIsRunningOutput)
    private static let outputs = HAL.address(kAudioProcessPropertyDevices, kAudioObjectPropertyScopeOutput)
    /// macOS never announces a change of `running` itself, and fills in `outputs` just after a sound starts.
    private static let playbackChanges = [HAL.address(kAudioProcessPropertyIsRunning), outputs]
    private static let processList = HAL.address(kAudioHardwarePropertyProcessObjectList)
    /// Apps often pause between sounds. Staying on briefly keeps the start of the next one.
    private static let idleDelay: TimeInterval = 8

    let device: AudioObjectID
    private let deviceUID: String
    private let state: UnsafeMutablePointer<RenderState>
    private var tap = AudioObjectID(0)
    private var aggregate = AudioObjectID(0)
    private var procedure: AudioDeviceIOProcID?
    private var isRunning = false
    private var processListener: HALListener?
    private var playbackListeners: [AudioObjectID: [HALListener]] = [:]
    private var idleTimer: Timer?

    /// Called when playback can't start. Release the engine then, or the original sound stays muted.
    var onFailure: (Failure) -> Void = { _ in }

    init(device: AudioObjectID, uid: String, gain: Float) throws {
        self.device = device
        deviceUID = uid
        state = .allocate(capacity: 1)
        state.initialize(to: RenderState(ramp: GainRamp(current: gain, target: gain)))
        do {
            try connect()
        } catch {
            disconnect()
            throw error
        }
        processListener = HALListener(HAL.system, Self.processList) { [weak self] in self?.followProcesses() }
        followProcesses()
    }

    deinit {
        idleTimer?.invalidate()
        disconnect()
        state.deinitialize(count: 1)
        state.deallocate()
    }

    var gain: Float {
        get { state.pointee.ramp.target }
        set { state.pointee.ramp.target = newValue }
    }

    var measurements: Measurements {
        let state = state.pointee
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        let milliseconds = Double(timebase.numer) / Double(timebase.denom) / 1_000_000
        return Measurements(
            buffers: state.buffers, inputPeak: state.inputPeak, outputPeak: state.outputPeak,
            delay: state.buffers == 0 ? 0 : Double(state.delayTicks) / Double(state.buffers) * milliseconds,
            longestDelay: Double(state.longestDelayTicks) * milliseconds)
    }

    private func connect() throws {
        guard let own = HAL.ownProcess else { throw Failure(step: "Finding this app in Core Audio", status: -1) }
        let description = CATapDescription(excludingProcesses: [own], deviceUID: deviceUID, stream: 0)
        description.name = "Monitor Volume"
        description.isPrivate = true
        description.muteBehavior = .muted
        try check("Capturing the sound", AudioHardwareCreateProcessTap(description, &tap))

        let composition: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Monitor Volume",
            kAudioAggregateDeviceUIDKey: Self.uidPrefix + UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: deviceUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: false,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: deviceUID]],
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapUIDKey: description.uuid.uuidString, kAudioSubTapDriftCompensationKey: false,
            ]],
        ]
        try check("Creating the output", AudioHardwareCreateAggregateDevice(composition as CFDictionary, &aggregate))
        try check("Preparing playback", AudioDeviceCreateIOProcID(aggregate, render, state, &procedure))
    }

    private func disconnect() {
        if let procedure {
            AudioDeviceStop(aggregate, procedure)
            AudioDeviceDestroyIOProcID(aggregate, procedure)
        }
        if aggregate != 0 { AudioHardwareDestroyAggregateDevice(aggregate) }
        if tap != 0 { AudioHardwareDestroyProcessTap(tap) }
    }

    private func check(_ step: String, _ status: OSStatus) throws {
        if status != noErr { throw Failure(step: step, status: status) }
    }

    private func followProcesses() {
        let own = HAL.ownProcess
        let others = Set(HAL.objects(HAL.system, Self.processList)).subtracting(own.map { [$0] } ?? [])
        playbackListeners = playbackListeners.filter { others.contains($0.key) }
        for process in others where playbackListeners[process] == nil {
            playbackListeners[process] = Self.playbackChanges.compactMap { change in
                HALListener(process, change) { [weak self] in self?.updateRunning() }
            }
        }
        updateRunning()
    }

    private func updateRunning() {
        let isNeeded = playbackListeners.keys.contains { process in
            HAL.read(process, Self.running, UInt32(0)) == 1 && HAL.objects(process, Self.outputs).contains(device)
        }
        if isNeeded {
            idleTimer?.invalidate()
            idleTimer = nil
            guard !isRunning, let procedure else { return }
            let status = AudioDeviceStart(aggregate, procedure)
            isRunning = status == noErr
            if !isRunning {
                // Not during `init`, when nobody listens yet, nor inside this object's own call.
                DispatchQueue.main.async { [weak self] in self?.onFailure(Failure(step: "Starting playback", status: status)) }
            }
        } else if isRunning, idleTimer == nil {
            idleTimer = .scheduledTimer(withTimeInterval: Self.idleDelay, repeats: false) { [weak self] _ in
                guard let self, let procedure else { return }
                idleTimer = nil
                AudioDeviceStop(aggregate, procedure)
                isRunning = false
            }
        }
    }
}

/// The audio thread. The tap's stream comes last, after any inputs the device has itself.
private let render: AudioDeviceIOProc = { _, _, input, inputTime, output, outputTime, context in
    guard let state = context?.assumingMemoryBound(to: VolumeEngine.RenderState.self) else { return noErr }
    let sources = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
    let targets = UnsafeMutableAudioBufferListPointer(output)
    let size = MemoryLayout<Float>.size
    guard let source = sources.last, let samples = source.mData?.assumingMemoryBound(to: Float.self), source.mNumberChannels > 0
    else {
        for target in targets { if let data = target.mData { memset(data, 0, Int(target.mDataByteSize)) } }
        return noErr
    }
    let channels = Int(source.mNumberChannels)
    let available = Int(source.mDataByteSize) / size / channels
    var played = 0
    for (index, target) in targets.enumerated() {
        guard let data = target.mData?.assumingMemoryBound(to: Float.self), target.mNumberChannels > 0 else { continue }
        memset(data, 0, Int(target.mDataByteSize))
        guard index == 0 else { continue }
        let width = Int(target.mNumberChannels)
        played = min(available, Int(target.mDataByteSize) / size / width)
        state.pointee.ramp.apply(input: samples, inputChannels: channels, output: data, outputChannels: width, frames: played)
        for sample in 0..<(played * width) { state.pointee.outputPeak = max(state.pointee.outputPeak, abs(data[sample])) }
    }
    for sample in 0..<(available * channels) { state.pointee.inputPeak = max(state.pointee.inputPeak, abs(samples[sample])) }
    state.pointee.ramp.advance(frames: played)
    let captured = inputTime.pointee.mHostTime, replayed = outputTime.pointee.mHostTime
    if replayed > captured {
        state.pointee.delayTicks += replayed - captured
        state.pointee.longestDelayTicks = max(state.pointee.longestDelayTicks, replayed - captured)
    }
    state.pointee.buffers += 1
    return noErr
}
