import Foundation
import IOKit.hidsystem

/// Turns the keyboard's volume keys into F18, F19 and F20 while this app controls the volume.
///
/// Catching the real volume keys needs access to everything on the Mac. Function keys can be ordinary
/// shortcuts, which need no permission. macOS forgets the change at restart.
final class VolumeKeyRemap {
    private static let property = "UserKeyMapping" as CFString
    private static let source = "HIDKeyboardModifierMappingSrc"
    private static let destination = "HIDKeyboardModifierMappingDst"
    /// Volume up, volume down and mute (consumer page) to F18, F19 and F20 (keyboard page).
    private static let mapping: [[String: Int]] = [(0xE9, 0x6D), (0xEA, 0x6E), (0xE2, 0x6F)].map {
        [source: 0xC_0000_0000 | $0.0, destination: 0x7_0000_0000 | $0.1]
    }

    private var port: IONotificationPortRef?
    private var arrivals: io_iterator_t = 0
    private var isActive = false

    /// Also clears a change left behind by a crash.
    func start() {
        apply()
        guard port == nil, let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        self.port = port
        IONotificationPortSetDispatchQueue(port, .main)
        IOServiceAddMatchingNotification(port, kIOFirstMatchNotification, IOServiceMatching("IOHIDEventService"), { context, iterator in
            VolumeKeyRemap.drain(iterator)
            let remap = Unmanaged<VolumeKeyRemap>.fromOpaque(context!).takeUnretainedValue()
            // A keyboard was connected. Give macOS a moment to finish setting it up.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak remap] in remap?.apply() }
        }, Unmanaged.passUnretained(self).toOpaque(), &arrivals)
        Self.drain(arrivals)
    }

    func setActive(_ active: Bool) {
        guard active != isActive else { return }
        isActive = active
        apply()
    }

    func stop() {
        setActive(false)
        if arrivals != 0 { IOObjectRelease(arrivals) }
        if let port { IONotificationPortDestroy(port) }
        arrivals = 0
        port = nil
    }

    /// Adds or removes this app's entries and keeps any others.
    private func apply() {
        // A client only lists the keyboards that were connected when it was created, so make a new one each time.
        let client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
        for service in IOHIDEventSystemClientCopyServices(client) as? [IOHIDServiceClient] ?? [] {
            guard IOHIDServiceClientConformsTo(service, 1, 6) != 0 || IOHIDServiceClientConformsTo(service, 0xC, 1) != 0 else { continue }
            let current = IOHIDServiceClientCopyProperty(service, Self.property) as? [[String: Int]] ?? []
            let others = current.filter { !Self.mapping.contains($0) }
            let taken = Set(others.compactMap { $0[Self.source] })
            let wanted = others + (isActive ? Self.mapping.filter { !taken.contains($0[Self.source]!) } : [])
            if wanted != current { IOHIDServiceClientSetProperty(service, Self.property, wanted as CFArray) }
        }
    }

    /// macOS reports the next arrival only after the previous ones were read.
    private static func drain(_ iterator: io_iterator_t) {
        while case let service = IOIteratorNext(iterator), service != 0 { IOObjectRelease(service) }
    }
}
