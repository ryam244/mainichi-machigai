import SwiftUI

// Design tokens (designer mock, measured): washi paper + ink + vermillion stamp.
enum Theme {
    static let paper = Color(red: 0xFB/255, green: 0xF8/255, blue: 0xF2/255)
    static let ink = Color(red: 0x1A/255, green: 0x1A/255, blue: 0x1A/255)
    static let sub = Color(red: 0x57/255, green: 0x53/255, blue: 0x4A/255)
    static let vermillion = Color(red: 0xB5/255, green: 0x34/255, blue: 0x1A/255)
    static let card = Color.white
    static let border = Color(red: 0xE7/255, green: 0xE1/255, blue: 0xD3/255)
    static let ringUnused = Color(red: 0xC9/255, green: 0xC2/255, blue: 0xB2/255)
    static let pressBg = Color(red: 0xF1/255, green: 0xEA/255, blue: 0xD9/255)
}

// Motion springs (MOTION-SPEC.md is the source of truth)
enum Motion {
    static let cellPress = Animation.spring(response: 0.18, dampingFraction: 1.0)
    static let stamp = Animation.spring(response: 0.30, dampingFraction: 0.68)
    static let wrongDip = Animation.spring(response: 0.22, dampingFraction: 1.0)
    static let nextButton = Animation.spring(response: 0.30, dampingFraction: 1.0)
    static let gridIn = Animation.spring(response: 0.38, dampingFraction: 1.0)
    static let resultSheet = Animation.spring(response: 0.45, dampingFraction: 0.92)
    static let hintFrame = Animation.spring(response: 0.24, dampingFraction: 1.0)
    static let buttonRelease = Animation.spring(response: 0.25, dampingFraction: 0.85)
    static let tabRing = Animation.spring(response: 0.35, dampingFraction: 0.8)
    static func fade(_ reduceMotion: Bool) -> Animation { .easeInOut(duration: reduceMotion ? 0.18 : 0.2) }
}

/// Progress stamp: filled vermillion + white check when cleared, ring for current, pale ring for upcoming.
/// Hint-used clears render as ring only (MOTION-SPEC 2-5).
struct StampView: View {
    enum Kind { case cleared, clearedWithHint, current, upcoming }
    let kind: Kind
    var size: CGFloat = 34
    @State private var scale: CGFloat = 1.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            switch kind {
            case .cleared:
                Circle().fill(Theme.vermillion)
                Image(systemName: "checkmark").font(.system(size: size * 0.44, weight: .bold)).foregroundStyle(.white)
            case .clearedWithHint:
                Circle().stroke(Theme.vermillion, lineWidth: 2)
                Image(systemName: "checkmark").font(.system(size: size * 0.44, weight: .bold)).foregroundStyle(Theme.vermillion)
            case .current:
                Circle().stroke(Theme.ink, lineWidth: 2)
            case .upcoming:
                Circle().stroke(Theme.ringUnused, lineWidth: 2)
            }
        }
        .frame(width: size, height: size)
        .scaleEffect(scale)
        .onChange(of: kind) { _, new in
            if (new == .cleared || new == .clearedWithHint), !reduceMotion {
                scale = 1.22
                withAnimation(Motion.stamp) { scale = 1.0 }
            }
        }
    }
}

/// Button that reacts on press-down (MOTION-SPEC 2-8): filled -> opacity, outline -> bg change.
struct PressableButtonStyle: ButtonStyle {
    var filled: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(filled && configuration.isPressed ? 0.75 : 1.0)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(!filled && configuration.isPressed ? Theme.pressBg : Color.clear)
            )
            .animation(reduceMotion ? Motion.fade(true) : Motion.buttonRelease, value: configuration.isPressed)
    }
}
