import Carbon.HIToolbox
import Foundation

/// System-wide keyboard shortcuts. macOS delivers only these exact combinations, so they need no permission.
/// The real volume keys arrive here as function keys, see `VolumeKeyRemap`.
final class Shortcuts {
    enum Action: UInt32, CaseIterable {
        case up = 1, down, mute

        var keyCode: Int {
            switch self {
            case .up: kVK_UpArrow
            case .down: kVK_DownArrow
            case .mute: kVK_ANSI_M
            }
        }

        /// What `VolumeKeyRemap` turns the matching volume key into.
        var remappedKeyCode: Int {
            switch self {
            case .up: kVK_F18
            case .down: kVK_F19
            case .mute: kVK_F20
            }
        }
    }

    static let summary = "Volume keys, or ⌃⌥ / ⌃⌘ with ↑ ↓ and M"
    /// Command works too, because many Windows-style keyboards have Option and Command swapped.
    private static let modifiers = [controlKey | optionKey, controlKey | cmdKey]
    private static var count: Int { Action.allCases.count * (modifiers.count + 1) }
    private static let signature: OSType = 0x4D56_4F4C // "MVOL"

    var onPress: (Action) -> Void = { _ in }

    private var handler: EventHandlerRef?
    private var registered: [EventHotKeyRef] = []
    private var repeatTimer: Timer?

    /// Returns whether every shortcut could be registered.
    func start() -> Bool {
        guard handler == nil else { return registered.count == Self.count }
        var events = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            return Unmanaged<Shortcuts>.fromOpaque(context).takeUnretainedValue().handle(event)
        }, events.count, &events, Unmanaged.passUnretained(self).toOpaque(), &handler)
        for action in Action.allCases {
            for (code, modifiers) in [(action.remappedKeyCode, 0)] + Self.modifiers.map({ (action.keyCode, $0) }) {
                var key: EventHotKeyRef?
                let status = RegisterEventHotKey(
                    UInt32(code), UInt32(modifiers), EventHotKeyID(signature: Self.signature, id: action.rawValue),
                    GetApplicationEventTarget(), 0, &key)
                if status == noErr, let key { registered.append(key) }
            }
        }
        return registered.count == Self.count
    }

    func stop() {
        repeatTimer?.invalidate()
        registered.forEach { UnregisterEventHotKey($0) }
        registered = []
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }

    private func handle(_ event: EventRef) -> OSStatus {
        var id = EventHotKeyID()
        guard GetEventParameter(
            event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
            MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
            id.signature == Self.signature, let action = Action(rawValue: id.id)
        else { return OSStatus(eventNotHandledErr) }
        repeatTimer?.invalidate()
        guard GetEventKind(event) == UInt32(kEventHotKeyPressed) else { return noErr }
        onPress(action)
        // macOS reports a held shortcut once, so repeat it here like a volume key.
        if action != .mute {
            let timer = Timer(fire: Date().addingTimeInterval(0.4), interval: 0.09, repeats: true) { [weak self] _ in self?.onPress(action) }
            RunLoop.main.add(timer, forMode: .common)
            repeatTimer = timer
        }
        return noErr
    }
}
