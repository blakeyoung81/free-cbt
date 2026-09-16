import Charts
import SwiftData
import SwiftUI

struct TrendsView: View {
    enum Range: Int, CaseIterable, Identifiable {
        case week = 7, month = 30, quarter = 90, all = 0

        var id: Int { rawValue }
        var label: String {
            switch self {
            case .week: "7 days"
            case .month: "30 days"
            case .quarter: "90 days"
            case .all: "All"
            }
        }

        var isPremium: Bool { self == .quarter || self == .all }
    }

    @Environment(StoreManager.self) private var store
    @Query(sort: \MoodEntry.date) private var moods: [MoodEntry]
    @Query(sort: \ThoughtRecord.createdAt) private var records: [ThoughtRecord]
    @Query(sort: \PlannedActivity.scheduledFor) private var activities: [PlannedActivity]

    @State private var range: Range = .month
    @State private var showPaywall = false

    private var startDate: Date {
        guard range != .all else { return .distantPast }
        return Calendar.current.date(byAdding: .day, value: -(range.rawValue - 1), to: Calendar.current.startOfDay(for: .now)) ?? .now
    }

    private var moodsInRange: [MoodEntry] { moods.filter { $0.date >= startDate } }
    private var recordsInRange: [ThoughtRecord] { records.filter { $0.createdAt >= startDate } }
    private var doneActivitiesInRange: [PlannedActivity] { activities.filter { $0.isDone && $0.scheduledFor >= startDate } }

    private struct DailyMood: Identifiable {
        let day: Date
        let average: Double
        var id: Date { day }
    }

    private var dailyMoods: [DailyMood] {
        let grouped = Dictionary(grouping: moodsInRange) { Calendar.current.startOfDay(for: $0.date) }
        return grouped.map { day, entries in
            DailyMood(day: day, average: Double(entries.map(\.level).reduce(0, +)) / Double(entries.count))
        }
        .sorted { $0.day < $1.day }
    }

    private var averageBeliefShift: Int? {
        guard !recordsInRange.isEmpty else { return nil }
        return recordsInRange.map(\.beliefShift).reduce(0, +) / recordsInRange.count
    }

    private var topTraps: [(distortion: Distortion, count: Int)] {
        let counts = recordsInRange.flatMap(\.distortionIDs).reduce(into: [String: Int]()) { $0[$1, default: 0] += 1 }
        return counts
            .compactMap { id, count -> (distortion: Distortion, count: Int)? in
                guard let distortion = Distortion.byID[id] else { return nil }
                return (distortion: distortion, count: count)
            }
            .sorted { $0.count > $1.count }
            .prefix(5)
            .map { $0 }
    }

    private var hasAnyData: Bool {
        !moodsInRange.isEmpty || !recordsInRange.isEmpty || !doneActivitiesInRange.isEmpty
    }

    private var rangeBinding: Binding<Range> {
        Binding(
            get: { range },
            set: { newValue in
                if newValue.isPremium && !store.isSubscribed {
                    showPaywall = true
                } else {
                    range = newValue
                }
            }
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Picker("Range", selection: rangeBinding) {
                        ForEach(Range.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    WeeklyReflectionCard(onUpgrade: { showPaywall = true })

                    if hasAnyData {
                        statsRow
                        if !dailyMoods.isEmpty { moodChart }
                        MoodPatternsCard(moods: moodsInRange, onUpgrade: { showPaywall = true })
                        if !topTraps.isEmpty { trapsChart }
                        if !doneActivitiesInRange.isEmpty { activityInsight }
                    } else {
                        EmptyStateView(
                            pose: .brain,
                            systemImage: "chart.xyaxis.line",
                            title: "Your patterns will show up here",
                            message: "Check in with your mood and complete a few thought records. After a week or so, trends start to appear."
                        )
                    }
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.vertical, 8)
                .padding(.bottom, 24)
            }
            .screenBackground()
            .navigationTitle("Trends")
            .animation(.smooth, value: range)
            .sheet(isPresented: $showPaywall) { InsightPaywallSheet() }
        }
    }

    private var statsRow: some View {
        HStack(spacing: 12) {
            stat(value: "\(moodsInRange.count)", label: "Check-ins")
            stat(value: "\(recordsInRange.count)", label: "Thought records")
            stat(value: averageBeliefShift.map { "\($0 > 0 ? "-" : "")\(abs($0))" } ?? "--", label: "Avg. belief shift")
        }
    }

    private func stat(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.rounded(.title, weight: .bold).monospacedDigit())
                .foregroundStyle(Theme.ink)
                .contentTransition(.numericText())
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.inkSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 14)
        .accessibilityElement(children: .combine)
    }

    private var moodChart: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Mood")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            Chart(dailyMoods) { point in
                AreaMark(x: .value("Day", point.day, unit: .day), yStart: .value("Baseline", 1), yEnd: .value("Mood", point.average))
                    .foregroundStyle(Theme.accent.opacity(0.12))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Day", point.day, unit: .day), y: .value("Mood", point.average))
                    .foregroundStyle(Theme.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .interpolationMethod(.monotone)
                PointMark(x: .value("Day", point.day, unit: .day), y: .value("Mood", point.average))
                    .foregroundStyle(Theme.accent)
                    .symbolSize(dailyMoods.count > 30 ? 0 : 30)
            }
            .chartYScale(domain: 1...5)
            .chartPlotStyle { $0.clipped() }
            .chartYAxis {
                AxisMarks(values: [1, 3, 5]) { value in
                    AxisGridLine().foregroundStyle(Theme.hairline)
                    AxisValueLabel {
                        if let level = value.as(Int.self).flatMap(MoodLevel.init(rawValue:)) {
                            Text(level.label)
                        }
                    }
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                    AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                }
            }
            .frame(height: 200)
        }
        .card()
    }

    private var trapsChart: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Most common thinking traps")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            Chart(topTraps, id: \.distortion.id) { item in
                BarMark(x: .value("Times", item.count), y: .value("Trap", item.distortion.name))
                    .foregroundStyle(Theme.accent)
                    .cornerRadius(6)
                    .annotation(position: .trailing) {
                        Text("\(item.count)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(Theme.inkSecondary)
                    }
            }
            .chartXAxis(.hidden)
            .chartYAxis {
                AxisMarks { _ in AxisValueLabel().foregroundStyle(Theme.ink) }
            }
            .frame(height: CGFloat(topTraps.count) * 40 + 10)
            Text("Knowing your go-to traps makes them easier to catch in the moment.")
                .font(.subheadline)
                .foregroundStyle(Theme.inkSecondary)
        }
        .card()
    }

    private var activityInsight: some View {
        let predicted = Double(doneActivitiesInRange.map(\.predictedEnjoyment).reduce(0, +)) / Double(doneActivitiesInRange.count)
        let actual = Double(doneActivitiesInRange.compactMap(\.actualEnjoyment).reduce(0, +)) / Double(doneActivitiesInRange.count)
        let difference = actual - predicted

        return VStack(alignment: .leading, spacing: 12) {
            Text("Activities")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            HStack(alignment: .firstTextBaseline, spacing: 24) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(predicted, format: .number.precision(.fractionLength(1)))
                        .font(.rounded(.title, weight: .bold))
                        .foregroundStyle(Theme.inkSecondary)
                    Text("expected enjoyment").font(.caption).foregroundStyle(Theme.inkSecondary)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(actual, format: .number.precision(.fractionLength(1)))
                        .font(.rounded(.title, weight: .bold))
                        .foregroundStyle(Theme.accent)
                    Text("actual enjoyment").font(.caption).foregroundStyle(Theme.inkSecondary)
                }
            }
            Text(difference > 0.4
                 ? "Your activities turned out better than you expected. Low mood tends to predict less enjoyment than we actually get."
                 : "Keep experimenting with small activities. Noticing what helps is the whole point.")
                .font(.subheadline)
                .foregroundStyle(Theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }
}

// MARK: - Insight: mood patterns

private struct MoodPatternsCard: View {
    let moods: [MoodEntry]
    let onUpgrade: () -> Void

    @Environment(StoreManager.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Mood patterns")
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                Spacer()
                InsightBadge()
            }

            if store.isSubscribed {
                subscribedContent
            } else {
                HStack(spacing: 12) {
                    BuddyView(pose: .flags, height: 84)
                    Text("See what lifts your mood and what drags it down, like sleep, exercise, or time of day.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button("Unlock with Insight", action: onUpgrade)
                    .buttonStyle(.secondary)
            }
        }
        .card()
    }

    @ViewBuilder
    private var subscribedContent: some View {
        let impacts = MoodPatterns.factorImpacts(moods: moods)
        let dayParts = MoodPatterns.dayParts(moods: moods)

        if impacts.isEmpty {
            Text("Tag factors like sleep or exercise when you check in. After a few check-ins, Buddy will show what makes a difference.")
                .font(.subheadline)
                .foregroundStyle(Theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(spacing: 12) {
                ForEach(impacts.prefix(5)) { impact in
                    HStack(spacing: 12) {
                        IconBadge(systemName: impact.factor.symbol, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(impact.factor.label)
                                .font(.body.weight(.medium))
                                .foregroundStyle(Theme.ink)
                            Text("Mood \(impact.withAverage, format: .number.precision(.fractionLength(1))) with, \(impact.withoutAverage, format: .number.precision(.fractionLength(1))) without")
                                .font(.caption)
                                .foregroundStyle(Theme.inkSecondary)
                        }
                        Spacer()
                        Text("\(impact.difference >= 0 ? "+" : "")\(impact.difference, format: .number.precision(.fractionLength(1)))")
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(impact.difference >= 0 ? Theme.accent : Theme.inkSecondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }

        if dayParts.count >= 2 {
            Divider().overlay(Theme.hairline)
            Text("By time of day")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
            Chart(dayParts) { part in
                BarMark(x: .value("Time", part.label), y: .value("Mood", part.average))
                    .foregroundStyle(Theme.accent)
                    .cornerRadius(6)
            }
            .chartYScale(domain: 0...5)
            .chartYAxis(.hidden)
            .frame(height: 120)
        }
    }
}

// MARK: - Insight: weekly reflection

private struct WeeklyReflectionCard: View {
    let onUpgrade: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(StoreManager.self) private var store
    @Query(sort: \WeeklyReflection.createdAt, order: .reverse) private var reflections: [WeeklyReflection]
    @Query(sort: \MoodEntry.date) private var moods: [MoodEntry]
    @Query(sort: \ThoughtRecord.createdAt) private var records: [ThoughtRecord]
    @Query(sort: \PlannedActivity.scheduledFor) private var activities: [PlannedActivity]

    @State private var streamingText = ""
    @State private var isGenerating = false
    @State private var errorMessage: String?
    @State private var expanded = false

    private let service = InsightService()

    private var latest: WeeklyReflection? { reflections.first }

    private var canWriteNew: Bool {
        guard let latest else { return true }
        return Date.now.timeIntervalSince(latest.createdAt) > 60 * 60 * 20
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Weekly reflection")
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                Spacer()
                InsightBadge()
            }

            if !store.isSubscribed {
                HStack(spacing: 12) {
                    BuddyView(pose: .map, height: 90)
                    Text("Buddy reads your week and writes a kind look back: what went well, patterns to notice, and one idea to try.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button("Unlock with Insight", action: onUpgrade)
                    .buttonStyle(.secondary)
            } else if isGenerating {
                if streamingText.isEmpty {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Buddy is reading your week")
                            .font(.subheadline)
                            .foregroundStyle(Theme.inkSecondary)
                    }
                } else {
                    reflectionText(streamingText)
                }
            } else {
                if let latest {
                    Text("\(latest.periodStart.formatted(date: .abbreviated, time: .omitted)) to \(latest.periodEnd.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption)
                        .foregroundStyle(Theme.inkSecondary)
                    reflectionText(latest.text)
                        .lineLimit(expanded ? nil : 6)
                    Button(expanded ? "Show less" : "Read full reflection") {
                        withAnimation(.smooth) { expanded.toggle() }
                    }
                    .font(.subheadline.weight(.semibold))
                } else {
                    HStack(spacing: 12) {
                        BuddyView(pose: .map, height: 80)
                        Text("Get a written reflection on your last 7 days of check-ins, thought records, and activities.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(Theme.alert)
                }

                if canWriteNew {
                    Button(latest == nil ? "Write my reflection" : "Reflect on this week", action: generate)
                        .buttonStyle(.secondary)
                }
            }
        }
        .card()
    }

    private func reflectionText(_ text: String) -> some View {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return Text((try? AttributedString(markdown: text, options: options)) ?? AttributedString(text))
            .font(.body)
            .foregroundStyle(Theme.ink)
            .lineSpacing(3)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func generate() {
        errorMessage = nil
        let end = Date.now
        let start = Calendar.current.date(byAdding: .day, value: -7, to: end) ?? end
        guard let summary = ReflectionComposer.summary(moods: moods, records: records, activities: activities, from: start, to: end) else {
            errorMessage = "Log a few check-ins or a thought record this week first, then Buddy will have something to reflect on."
            return
        }

        let credentials = InsightService.Credentials(store: store)
        isGenerating = true
        streamingText = ""
        Task {
            var received = ""
            do {
                for try await chunk in service.streamReply(
                    to: [InsightMessage(role: .user, text: summary)],
                    credentials: credentials,
                    mode: .reflection
                ) {
                    received += chunk
                    streamingText = received
                }
                if !received.isEmpty {
                    context.insert(WeeklyReflection(periodStart: start, periodEnd: end, text: received))
                    try? context.save()
                    expanded = true
                }
            } catch {
                errorMessage = (error as? LocalizedError)?.errorDescription ?? "Couldn't write a reflection right now."
            }
            isGenerating = false
            streamingText = ""
        }
    }
}
