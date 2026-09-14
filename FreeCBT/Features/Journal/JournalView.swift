import SwiftData
import SwiftUI

struct JournalView: View {
    enum Segment: String, CaseIterable, Identifiable {
        case thoughts = "Thoughts"
        case moods = "Moods"
        case activities = "Activities"

        var id: String { rawValue }
    }

    @Environment(\.modelContext) private var context
    @Query(sort: \ThoughtRecord.createdAt, order: .reverse) private var records: [ThoughtRecord]
    @Query(sort: \MoodEntry.date, order: .reverse) private var moods: [MoodEntry]
    @Query(sort: \PlannedActivity.scheduledFor, order: .reverse) private var activities: [PlannedActivity]

    @State private var segment: Segment = .thoughts
    @State private var searchText = ""
    @State private var showNewRecord = false
    @State private var moodSheetLevel: MoodLevel?

    private var filteredRecords: [ThoughtRecord] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return records }
        return records.filter {
            $0.situation.localizedCaseInsensitiveContains(query)
                || $0.automaticThought.localizedCaseInsensitiveContains(query)
                || $0.balancedThought.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Picker("Show", selection: $segment) {
                    ForEach(Segment.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 8, trailing: 0))

                switch segment {
                case .thoughts: thoughtsSection
                case .moods: moodsSection
                case .activities: activitiesSection
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Journal")
            .searchable(text: $searchText, prompt: "Search thought records")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showNewRecord = true
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                    .accessibilityLabel("New thought record")
                }
            }
            .fullScreenCover(isPresented: $showNewRecord) {
                ThoughtRecordFlow()
            }
            .sheet(item: $moodSheetLevel) { MoodCheckInSheet(initialLevel: $0) }
        }
    }

    @ViewBuilder
    private var thoughtsSection: some View {
        if filteredRecords.isEmpty {
            EmptyStateView(
                pose: searchText.isEmpty ? .scroll : .magnifier,
                systemImage: "square.and.pencil",
                title: searchText.isEmpty ? "No thought records yet" : "No matches",
                message: searchText.isEmpty
                    ? "When a feeling hits hard, a thought record helps you slow down and look at it clearly."
                    : "Try a different word.",
                actionTitle: searchText.isEmpty ? "Start one" : nil,
                action: searchText.isEmpty ? { showNewRecord = true } : nil
            )
            .listRowBackground(Color.clear)
        } else {
            ForEach(groupedByDay(filteredRecords, date: \.createdAt), id: \.day) { group in
                Section {
                    ForEach(group.items) { record in
                        NavigationLink {
                            ThoughtRecordDetailView(record: record)
                        } label: {
                            ThoughtRecordRow(record: record)
                        }
                        .listRowBackground(Theme.surface)
                    }
                    .onDelete { offsets in
                        offsets.map { group.items[$0] }.forEach(context.delete)
                        try? context.save()
                    }
                } header: {
                    Text(group.day, format: .dateTime.weekday(.wide).month().day())
                }
            }
        }
    }

    @ViewBuilder
    private var moodsSection: some View {
        if moods.isEmpty {
            EmptyStateView(
                pose: .welcome,
                systemImage: "cloud.sun",
                title: "No check-ins yet",
                message: "Logging your mood a few times a day helps you spot patterns over time.",
                actionTitle: "Check in now",
                action: { moodSheetLevel = .okay }
            )
            .listRowBackground(Color.clear)
        } else {
            ForEach(groupedByDay(moods, date: \.date), id: \.day) { group in
                Section {
                    ForEach(group.items) { entry in
                        HStack(alignment: .top, spacing: 12) {
                            IconBadge(systemName: entry.mood.symbol, size: 36)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(entry.mood.label)
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(Theme.ink)
                                    Spacer()
                                    Text(entry.date, format: .dateTime.hour().minute())
                                        .font(.caption)
                                        .foregroundStyle(Theme.inkSecondary)
                                }
                                if !entry.emotions.isEmpty {
                                    Text(entry.emotions.joined(separator: ", "))
                                        .font(.subheadline)
                                        .foregroundStyle(Theme.inkSecondary)
                                }
                                if !entry.note.isEmpty {
                                    Text(entry.note)
                                        .font(.subheadline)
                                        .foregroundStyle(Theme.ink)
                                        .padding(.top, 2)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                        .listRowBackground(Theme.surface)
                    }
                    .onDelete { offsets in
                        offsets.map { group.items[$0] }.forEach(context.delete)
                        try? context.save()
                    }
                } header: {
                    Text(group.day, format: .dateTime.weekday(.wide).month().day())
                }
            }
        }
    }

    @ViewBuilder
    private var activitiesSection: some View {
        let done = activities.filter(\.isDone)
        if done.isEmpty {
            EmptyStateView(
                pose: .steps,
                systemImage: "figure.walk",
                title: "No completed activities",
                message: "Plan something small in Tools, then rate how it actually went. The gap between expected and real enjoyment is often surprising."
            )
            .listRowBackground(Color.clear)
        } else {
            Section {
                ForEach(done) { activity in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Label(activity.title, systemImage: activity.activityCategory.symbol)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(Theme.ink)
                            Spacer()
                            Text((activity.completedAt ?? activity.scheduledFor), format: .dateTime.month().day())
                                .font(.caption)
                                .foregroundStyle(Theme.inkSecondary)
                        }
                        Text("Expected \(activity.predictedEnjoyment)/10 enjoyment, got \(activity.actualEnjoyment ?? 0)/10")
                            .font(.subheadline)
                            .foregroundStyle(Theme.inkSecondary)
                        if !activity.note.isEmpty {
                            Text(activity.note)
                                .font(.subheadline)
                                .foregroundStyle(Theme.ink)
                        }
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(Theme.surface)
                }
                .onDelete { offsets in
                    offsets.map { done[$0] }.forEach(context.delete)
                    try? context.save()
                }
            }
        }
    }

    private struct DayGroup<Item> {
        let day: Date
        let items: [Item]
    }

    private func groupedByDay<Item>(_ items: [Item], date: KeyPath<Item, Date>) -> [DayGroup<Item>] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: items) { calendar.startOfDay(for: $0[keyPath: date]) }
        return grouped.keys.sorted(by: >).map { DayGroup(day: $0, items: grouped[$0] ?? []) }
    }
}

private struct ThoughtRecordRow: View {
    let record: ThoughtRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(record.automaticThought)
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
            Text(record.situation)
                .font(.subheadline)
                .foregroundStyle(Theme.inkSecondary)
                .lineLimit(1)
            HStack(spacing: 6) {
                Text("Belief \(record.beliefBefore)%")
                Image(systemName: "arrow.right")
                    .font(.caption2.weight(.bold))
                Text("\(record.beliefAfter)%")
                    .foregroundStyle(record.beliefShift > 0 ? Theme.accent : Theme.inkSecondary)
            }
            .font(.caption.weight(.medium).monospacedDigit())
            .foregroundStyle(Theme.inkSecondary)
        }
        .padding(.vertical, 4)
    }
}

struct ThoughtRecordDetailView: View {
    let record: ThoughtRecord

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(StoreManager.self) private var store
    @State private var confirmDelete = false
    @State private var openInsight = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(record.createdAt, format: .dateTime.weekday(.wide).month().day().hour().minute())
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSecondary)

                field("Situation", record.situation)

                if !record.emotions.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        label("Emotions")
                        ForEach(record.emotions) { emotion in
                            let after = record.emotionsAfter.first { $0.name == emotion.name }?.intensity
                            HStack {
                                Text(emotion.name).foregroundStyle(Theme.ink)
                                Spacer()
                                Text(after.map { "\(emotion.intensity)% to \($0)%" } ?? "\(emotion.intensity)%")
                                    .font(.body.monospacedDigit())
                                    .foregroundStyle(Theme.inkSecondary)
                            }
                        }
                    }
                    .card()
                }

                VStack(alignment: .leading, spacing: 8) {
                    label("Automatic thought")
                    Text(record.automaticThought)
                        .font(.title3.weight(.medium))
                        .foregroundStyle(Theme.ink)
                    Text("Believed \(record.beliefBefore)% before, \(record.beliefAfter)% after")
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkSecondary)
                }
                .card()

                if !record.distortions.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        label("Thinking traps")
                        FlowLayout(spacing: 8) {
                            ForEach(record.distortions) { distortion in
                                NavigationLink {
                                    DistortionDetailView(distortion: distortion)
                                } label: {
                                    Text(distortion.name)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(Theme.accent)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(Theme.accentSoft, in: Capsule())
                                }
                            }
                        }
                    }
                    .card()
                }

                if !record.evidenceFor.isEmpty { field("Evidence for", record.evidenceFor) }
                if !record.evidenceAgainst.isEmpty { field("Evidence against", record.evidenceAgainst) }
                field("Balanced thought", record.balancedThought)

                if store.isSubscribed {
                    Button("Talk it through with Insight") { openInsight = true }
                        .buttonStyle(.secondary)
                        .padding(.top, 8)
                }
            }
            .padding(Theme.gutter)
        }
        .screenBackground()
        .navigationTitle("Thought record")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    Image(systemName: "trash")
                }
                .accessibilityLabel("Delete")
            }
        }
        .confirmationDialog("Delete this thought record?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                context.delete(record)
                try? context.save()
                dismiss()
            }
        }
        .navigationDestination(isPresented: $openInsight) {
            InsightChatLauncher(initialMessage: "I'd like to revisit this thought record with you.\n\n" + record.insightSummary)
        }
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.inkSecondary)
    }

    private func field(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            label(title)
            Text(value)
                .font(.body)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }
}
