import SwiftUI

struct OnboardingView: View {
    let onFinish: () -> Void

    @State private var page = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let pages: [OnboardingPage] = [
        OnboardingPage(
            pose: .wave,
            title: "Hi, I'm Buddy",
            body: "I'll help you untangle hard thoughts with cognitive behavioral therapy (CBT): catch the thought behind a feeling, test it, and find a fairer view. Every CBT tool here is free."
        ),
        OnboardingPage(
            pose: .shield,
            title: "Your journal stays on your phone",
            body: "Thought records, moods, and plans are stored only on this device, and my smart suggestions run on-device with Apple Intelligence. No account needed."
        ),
        OnboardingPage(
            pose: .heart,
            title: "A tool, not a replacement for care",
            body: "Good Thoughts supports your mental health but isn't therapy, diagnosis, or emergency help. If you're in crisis, call or text 988 in the US, or your local emergency number."
        ),
    ]

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                ForEach(pages.indices, id: \.self) { index in
                    pageView(pages[index])
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .animation(reduceMotion ? nil : .smooth, value: page)

            VStack(spacing: 20) {
                HStack(spacing: 8) {
                    ForEach(pages.indices, id: \.self) { index in
                        Capsule()
                            .fill(index == page ? Theme.accent : Theme.hairline)
                            .frame(width: index == page ? 22 : 8, height: 8)
                    }
                }
                .animation(.spring(response: 0.35, dampingFraction: 0.8), value: page)
                .accessibilityElement()
                .accessibilityLabel("Page \(page + 1) of \(pages.count)")

                Button(page == pages.count - 1 ? "I understand, let's begin" : "Continue") {
                    if page == pages.count - 1 {
                        onFinish()
                    } else {
                        page += 1
                    }
                }
                .buttonStyle(.primary)
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.bottom, 24)
        }
        .screenBackground()
    }

    private func pageView(_ page: OnboardingPage) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            Spacer()
            BuddyView(pose: page.pose, height: 190)
            Text(page.title)
                .font(.rounded(.largeTitle, weight: .bold))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(page.body)
                .font(.title3)
                .foregroundStyle(Theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Spacer()
        }
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct OnboardingPage {
    let pose: BuddyPose
    let title: String
    let body: String
}

#Preview {
    OnboardingView {}
}
