import SwiftUI

struct OnboardingView: View {
    let onFinish: () -> Void

    @State private var page = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let pages: [OnboardingPage] = [
        OnboardingPage(
            symbol: "brain.head.profile",
            title: "Untangle hard thoughts",
            body: "Cognitive behavioral therapy (CBT) teaches you to notice the thoughts behind difficult feelings, test them, and find a more balanced view. Every CBT tool here is free."
        ),
        OnboardingPage(
            symbol: "lock.shield",
            title: "Your journal stays on your phone",
            body: "Thought records, moods, and plans are stored only on this device. No account needed. You can export or erase everything at any time."
        ),
        OnboardingPage(
            symbol: "hand.raised",
            title: "A tool, not a replacement for care",
            body: "Free CBT supports your mental health but isn't therapy, diagnosis, or emergency help. If you're in crisis, call or text 988 in the US, or your local emergency number."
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
            IconBadge(systemName: page.symbol, size: 72)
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
    let symbol: String
    let title: String
    let body: String
}

#Preview {
    OnboardingView {}
}
