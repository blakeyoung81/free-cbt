import SwiftData
import SwiftUI

struct TodayView: View {
    @Binding var selectedTab: AppTab

    @Environment(\.modelContext) private var context
    @Query(sort: \MoodEntry.date, order: .reverse) private var moods: [MoodEntry]
    @Query(sort: \PlannedActivity.scheduledFor) private var activities: [PlannedActivity]
    @Query(sort: \ThoughtRecord.createdAt, order: .reverse) private var records: [ThoughtRecord]

    @State private var moodSheetLevel: MoodLevel?
    @State private var showThoughtRecord = false
    @State private var showSettings = false
    @State private var showCrisis = false
    @State private var showBreathing = false
    @State private var showGrounding = false
    @State private var ratingActivity: PlannedActivity?
    @AppStorage("nudgePromptDismissed") private var nudgePromptDismissed = false
    @State private var nudgesOn = NudgeKind.allCases.contains(where: NudgeScheduler.isEnabled)

    private var todaysMoods: [MoodEntry] {
        moods.filter { Calendar.current.isDateInToday($0.date) }
    }

    private var todaysActivities: [PlannedActivity] {
        activities.filter { Calendar.current.isDateInToday($0.scheduledFor) }
    }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<12: "Good morning"
        case 12..<17: "Good afternoon"
        case 17..<22: "Good evening"
        default: "Hello, night owl"
        }
    }

    private var streak: Int {
        let calendar = Calendar.current
        let activeDays = Set(
            moods.map { calendar.startOfDay(for: $0.date) } + records.map { calendar.startOfDay(for: $0.createdAt) }
        )
        var day = calendar.startOfDay(for: .now)
        if !activeDays.contains(day) {
            day = calendar.date(byAdding: .day, value: -1, to: day) ?? day
        }
        var count = 0
        while activeDays.contains(day) {
            count += 1
            day = calendar.date(byAdding: .day, value: -1, to: day) ?? day
        }
        return count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    header
                    if !nudgePromptDismissed && !nudgesOn {
                        nudgePrompt
                    }
                    moodCard
                    thoughtRecordCard
                    quickTools
                    planSection
                    learnCard
                    helpLink
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .screenBackground()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .sheet(item: $moodSheetLevel) { level in
                MoodCheckInSheet(initialLevel: level)
            }
            .fullScreenCover(isPresented: $showThoughtRecord) {
                ThoughtRecordFlow()
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
            .sheet(isPresented: $showCrisis) {
                NavigationStack { CrisisResourcesView() }
            }
            .fullScreenCover(isPresented: $showBreathing) {
                BreathingView()
            }
            .fullScreenCover(isPresented: $showGrounding) {
                GroundingView()
            }
            .sheet(item: $ratingActivity) { activity in
                RateActivitySheet(activity: activity)
            }
        }
    }

    // MARK: Sections

    private var header: some View {
        HStack(alignment: .bottom, spacing: 8) {
        VStack(alignment: .leading, spacing: 4) {
            Text(Date.now, format: .dateTime.weekday(.wide).month(.wide).day())
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.inkSecondary)
            Text(greeting)
                .font(.rounded(.largeTitle, weight: .bold))
                .foregroundStyle(Theme.ink)
            if streak > 1 {
                Text("\(streak) days in a row of showing up for yourself")
                    .font(.subheadline)
                    .foregroundStyle(Theme.accent)
                    .padding(.top, 2)
            }
        }
        Spacer(minLength: 0)
        BuddyView(pose: .wave, height: 104)
        }
    }

    private var nudgePrompt: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                BuddyView(pose: .steps, height: 84)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Want a daily nudge?")
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                    Text("Buddy can remind you to move your body and share a healthy way to think each day.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 10) {
                Button("Not now") {
                    withAnimation(.smooth) { nudgePromptDismissed = true }
                }
                .buttonStyle(.secondary)
                Button("Turn on") {
                    Task {
                        var anyEnabled = false
                        for kind in NudgeKind.allCases {
                            if await NudgeScheduler.enable(kind) { anyEnabled = true }
                        }
                        withAnimation(.smooth) {
                            nudgesOn = anyEnabled
                            nudgePromptDismissed = true
                        }
                    }
                }
                .buttonStyle(.primary)
            }
        }
        .card()
    }

    private var moodCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let latest = todaysMoods.first {
                HStack(spacing: 12) {
                    IconBadge(systemName: latest.mood.symbol, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Feeling \(latest.mood.label.lowercased())")
                            .font(.headline)
                            .foregroundStyle(Theme.ink)
                        Text(latest.emotions.isEmpty
                             ? "Checked in at \(latest.date.formatted(date: .omitted, time: .shortened))"
                             : latest.emotions.joined(separator: ", "))
                            .font(.subheadline)
                            .foregroundStyle(Theme.inkSecondary)
                            .lineLimit(1)
                    }
                }
                Text("How about now?")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.inkSecondary)
            } else {
                Text("How are you, right now?")
                    .font(.rounded(.title3))
                    .foregroundStyle(Theme.ink)
            }

            HStack(spacing: 8) {
                ForEach(MoodLevel.allCases) { level in
                    Button {
                        moodSheetLevel = level
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: level.symbol)
                                .font(.system(size: 22, weight: .medium))
                                .frame(height: 26)
                            Text(level.label)
                                .font(.caption.weight(.medium))
                        }
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Theme.canvas, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel("Log mood: \(level.label)")
                }
            }
        }
        .card()
    }

    private var thoughtRecordCard: some View {
        Button {
            showThoughtRecord = true
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Work through a thought")
                        .font(.rounded(.title2, weight: .bold))
                        .foregroundStyle(Theme.onAccent)
                    Text("Something bothering you? A thought record walks you from the feeling to a fairer view in about 10 minutes.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.onAccent.opacity(0.85))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 6) {
                    Text("Start a thought record")
                    Image(systemName: "arrow.right")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.onAccent)
                .padding(.top, 4)
            }
            .padding(22)
            .padding(.trailing, 70)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(alignment: .bottomTrailing) {
                BuddyView(pose: .scales, height: 128)
                    .offset(x: 6, y: 8)
                    .clipped()
            }
            .background(Theme.accent, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        }
        .buttonStyle(.pressable)
    }

    private var quickTools: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "When you need a moment")
            HStack(spacing: 12) {
                quickTool(title: "Breathe", subtitle: "2 minutes", symbol: "wind") { showBreathing = true }
                quickTool(title: "Ground", subtitle: "5-4-3-2-1", symbol: "hand.raised.fingers.spread") { showGrounding = true }
            }
        }
    }

    private func quickTool(title: String, subtitle: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                IconBadge(systemName: symbol)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Theme.inkSecondary)
                }
                Spacer(minLength: 0)
            }
            .card(padding: 14)
        }
        .buttonStyle(.pressable)
    }

    private var planSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(
                title: "Today's plan",
                trailing: AnyView(
                    NavigationLink("Plan more") { ActivityPlannerView() }
                        .font(.subheadline.weight(.semibold))
                )
            )

            if todaysActivities.isEmpty {
                NavigationLink {
                    ActivityPlannerView()
                } label: {
                    HStack(spacing: 12) {
                        IconBadge(systemName: "calendar.badge.plus")
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Nothing planned yet")
                                .font(.headline)
                                .foregroundStyle(Theme.ink)
                            Text("Small, doable activities are one of the best ways to lift a low mood.")
                                .font(.subheadline)
                                .foregroundStyle(Theme.inkSecondary)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                    }
                    .card(padding: 16)
                }
                .buttonStyle(.pressable)
            } else {
                VStack(spacing: 0) {
                    ForEach(todaysActivities) { activity in
                        ActivityRow(activity: activity) {
                            ratingActivity = activity
                        }
                        if activity.id != todaysActivities.last?.id {
                            Divider().overlay(Theme.hairline).padding(.leading, 56)
                        }
                    }
                }
                .card(padding: 8)
            }
        }
    }

    private var learnCard: some View {
        let distortion = Distortion.ofTheDay()
        return VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Thinking trap of the day")
            NavigationLink {
                DistortionDetailView(distortion: distortion)
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        IconBadge(systemName: distortion.symbol)
                        Text(distortion.name)
                            .font(.headline)
                            .foregroundStyle(Theme.ink)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.inkTertiary)
                    }
                    Text(distortion.summary)
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkSecondary)
                        .multilineTextAlignment(.leading)
                    Text(distortion.example)
                        .font(.subheadline.italic())
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.leading)
                }
                .card()
            }
            .buttonStyle(.pressable)
        }
    }

    private var helpLink: some View {
        Button {
            showCrisis = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "phone.fill")
                Text("Need to talk to someone now?")
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.alert)
            .padding(16)
            .background(Theme.alertSoft, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        }
        .buttonStyle(.pressable)
    }
}

struct ActivityRow: View {
    let activity: PlannedActivity
    let onComplete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button {
                if !activity.isDone { onComplete() }
            } label: {
                Image(systemName: activity.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 24))
                    .foregroundStyle(activity.isDone ? Theme.accent : Theme.inkTertiary)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(activity.isDone ? "Completed" : "Mark \(activity.title) as done")

            VStack(alignment: .leading, spacing: 2) {
                Text(activity.title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.ink)
                    .strikethrough(activity.isDone, color: Theme.inkTertiary)
                Text(activity.isDone
                     ? "Enjoyed \(activity.actualEnjoyment ?? 0)/10, expected \(activity.predictedEnjoyment)/10"
                     : "\(activity.activityCategory.label), \(activity.scheduledFor.formatted(date: .omitted, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(Theme.inkSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
        .padding(.trailing, 8)
    }
}
