import Foundation

/// Permission to capture other apps' sound. Without it macOS delivers silence and no error, so it
/// must be known before anything is muted. The only way to ask is a private system call.
enum CapturePermission {
    enum Status { case granted, denied, undecided }

    private typealias Preflight = @convention(c) (CFString, CFDictionary?) -> Int32
    private typealias Request = @convention(c) (CFString, CFDictionary?, @escaping @convention(block) (Bool) -> Void) -> Void

    private static let service = "kTCCServiceAudioCapture" as CFString
    private static let library = dlopen("/System/Library/PrivateFrameworks/TCC.framework/Versions/A/TCC", RTLD_NOW)

    /// Reports `denied` when macOS can't say, which leaves the sound alone.
    static var status: Status {
        guard let library, let symbol = dlsym(library, "TCCAccessPreflight") else { return .denied }
        return switch unsafeBitCast(symbol, to: Preflight.self)(service, nil) {
        case 0: .granted
        case 1: .denied
        default: .undecided
        }
    }

    static func request(_ completion: @escaping () -> Void) {
        guard let library, let symbol = dlsym(library, "TCCAccessRequest") else { return completion() }
        unsafeBitCast(symbol, to: Request.self)(service, nil) { _ in DispatchQueue.main.async(execute: completion) }
    }
}
