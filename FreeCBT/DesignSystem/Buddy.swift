import SwiftUI

/// Buddy, the Good Thoughts mascot. Each pose maps to an image in Assets.xcassets/Buddy.
enum BuddyPose: String {
    case wave = "BuddyWave"
    case welcome = "BuddyWelcome"
    case heart = "BuddyHeart"
    case shield = "BuddyShield"
    case magnifier = "BuddyMagnifier"
    case scales = "BuddyScales"
    case headset = "BuddyHeadset"
    case scroll = "BuddyScroll"
    case steps = "BuddySteps"
    case brain = "BuddyBrain"
    case map = "BuddyMap"
    case gift = "BuddyGift"
    case flags = "BuddyFlags"
    case face = "BuddyFace"
}

struct BuddyView: View {
    let pose: BuddyPose
    var height: CGFloat = 140

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    var body: some View {
        Image(pose.rawValue)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(height: height)
            .scaleEffect(appeared || reduceMotion ? 1 : 0.9)
            .opacity(appeared || reduceMotion ? 1 : 0)
            .onAppear {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { appeared = true }
            }
            .accessibilityHidden(true)
    }
}

/// Buddy with a short speech line, used for gentle guidance and empty states.
struct BuddyTip: View {
    let pose: BuddyPose
    let text: String
    var height: CGFloat = 88

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            BuddyView(pose: pose, height: height)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(14)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.hairline))
        }
        .accessibilityElement(children: .combine)
    }
}

/// Small "Insight" badge for premium features.
struct InsightBadge: View {
    var body: some View {
        Text("Insight")
            .font(.caption2.weight(.bold))
            .foregroundStyle(Theme.onAccent)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Theme.accent, in: Capsule())
            .accessibilityLabel("Insight subscription feature")
    }
}
