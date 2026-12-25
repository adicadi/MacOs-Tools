import Foundation

/// The speaker's sound presets. Raw values are the speaker's own.
///
/// 0 is confirmed as the mode without spatial audio. Which of 1 and 2 is Signature follows the
/// order in the manual and still needs checking by ear or against the soundcore app.
enum SoundMode: UInt8, Identifiable {
    case anker = 0, signature = 1, dynamic = 2, custom = 0xFE

    /// The modes that can be chosen directly. Changing the equalizer selects `custom`.
    static let selectable: [SoundMode] = [.dynamic, .signature, .anker]

    var id: Self { self }

    var title: String {
        switch self {
        case .dynamic: "Dynamic"
        case .signature: "Signature"
        case .anker: "Anker"
        case .custom: "Custom"
        }
    }

    var detail: String {
        switch self {
        case .dynamic: "Spatial Dynamic"
        case .signature: "Spatial Signature"
        case .anker: "Anker Signature, without spatial audio"
        case .custom: "Your own equalizer, without spatial audio"
        }
    }
}
