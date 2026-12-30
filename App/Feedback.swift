import SwiftUI
import UIKit
import AudioToolbox

@MainActor
enum Feedback: String, CaseIterable {
    case tap, success, warning

    private static let sounds: [Feedback: SystemSoundID] = {
        var ids = [Feedback: SystemSoundID]()
        for cue in allCases {
            guard let url = Bundle.main.url(forResource: "pose-" + cue.rawValue, withExtension: "wav") else { continue }
            var id: SystemSoundID = 0
            if AudioServicesCreateSystemSoundID(url as CFURL, &id) == kAudioServicesNoError {
                ids[cue] = id
            }
        }
        return ids
    }()

    func play() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "poseHaptics") as? Bool ?? true {
            switch self {
            case .tap: UISelectionFeedbackGenerator().selectionChanged()
            case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
            case .warning: UINotificationFeedbackGenerator().notificationOccurred(.warning)
            }
        }
        if defaults.object(forKey: "poseAudio") as? Bool ?? true, let id = Self.sounds[self] {
            AudioServicesPlaySystemSound(id)
        }
    }
}

private struct FloatingSurface<S: Shape>: ViewModifier {
    let shape: S
    let interactive: Bool
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.accessibilityReduceMotion) private var still

    @ViewBuilder func body(content: Content) -> some View {
        if opaque {
            content.background(Color(uiColor: .secondarySystemGroupedBackground), in: shape)
        } else if #available(iOS 26.0, *) {
            if interactive && !still {
                content.glassEffect(.regular.interactive(), in: shape)
            } else {
                content.glassEffect(.regular, in: shape)
            }
        } else {
            content.background(.regularMaterial, in: shape)
        }
    }
}

extension View {
    func floatingSurface<S: Shape>(_ shape: S, interactive: Bool = false) -> some View {
        modifier(FloatingSurface(shape: shape, interactive: interactive))
    }
}
