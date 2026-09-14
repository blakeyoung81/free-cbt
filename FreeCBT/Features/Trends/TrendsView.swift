import Charts
import SwiftData
import SwiftUI

struct TrendsView: View {
    enum Range: Int, CaseIterable, Identifiable {
        case week = 7, month = 30, quarter = 90

        var id: Int { rawValue }
        var label: String {
            switch self {
            case .week: "7 days"
            case .month: "30 days"
            case .quarter: "90 days"
            }
        }
    }

    @Query(sort: \MoodEntry.date) private var moods: [MoodEntry]
    @Query(sort: \ThoughtRecord.createdAt) private var records: [ThoughtRecord]
    @Query(sort: \PlannedActivity.scheduledFor) private var activities: [PlannedActivity]

    @State private var range: Range = .month

    private var startDate: Date {
        Calendar.current.date(byAdding: .day, value: -(range.rawValue - 1), to: Calendar.current.startOfDay(for: .now)) ?? .now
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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Picker("Range", selection: $range) {
                        ForEach(Range.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    if hasAnyData {
                        statsRow
                        if !dailyMoods.isEmpty { moodChart }
                        if !topTraps.isEmpty { trapsChart }
                        if !doneActivitiesInRange.isEmpty { activityInsight }
                    } else {
                        EmptyStateView(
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
                AreaMark(x: .value("Day", point.day, unit: .day), y: .value("Mood", point.average))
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
