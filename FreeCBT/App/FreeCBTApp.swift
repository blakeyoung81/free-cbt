import SwiftUI
import SwiftData

@main
struct FreeCBTApp: App {
    @State private var store = StoreManager()
    @State private var lock = AppLockManager()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(lock)
                .tint(Theme.accent)
        }
        .modelContainer(for: [
            MoodEntry.self,
            ThoughtRecord.self,
            PlannedActivity.self,
            InsightConversation.self,
            WeeklyReflection.self,
        ])
    }
}

struct RootView: View {
    @AppStorage(StorageKeys.hasOnboarded) private var hasOnboarded = false
    @Environment(AppLockManager.self) private var lock
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            if hasOnboarded {
                MainTabView()
            } else {
                OnboardingView {
                    withAnimation(.smooth) { hasOnboarded = true }
                }
            }

            if lock.isEnabled && (lock.isLocked || scenePhase != .active) {
                LockScreenView()
                    .transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.25), value: lock.isLocked)
        #if DEBUG
        .modelContextSeeding()
        #endif
        .onChange(of: scenePhase) { _, phase in
            lock.handle(phase)
            if phase == .active {
                Task { await NudgeScheduler.refreshAll() }
            }
        }
    }
}

enum AppTab: Hashable {
    case today, journal, tools, insight, trends
}

struct MainTabView: View {
    @State private var selection: AppTab = .today

    var body: some View {
        TabView(selection: $selection) {
            TodayView(selectedTab: $selection)
                .tabItem { Label("Today", systemImage: "sun.horizon") }
                .tag(AppTab.today)

            JournalView()
                .tabItem { Label("Journal", systemImage: "book.closed") }
                .tag(AppTab.journal)

            ToolsView()
                .tabItem { Label("Tools", systemImage: "square.grid.2x2") }
                .tag(AppTab.tools)

            InsightTabView()
                .tabItem { Label("Insight", systemImage: "bubble.left.and.text.bubble.right") }
                .tag(AppTab.insight)

            TrendsView()
                .tabItem { Label("Trends", systemImage: "chart.xyaxis.line") }
                .tag(AppTab.trends)
        }
    }
}

#if DEBUG
private struct DemoSeeder: ViewModifier {
    @Environment(\.modelContext) private var context
    func body(content: Content) -> some View {
        content.onAppear { DemoData.seedIfRequested(context) }
    }
}

private extension View {
    func modelContextSeeding() -> some View { modifier(DemoSeeder()) }
}
#endif
