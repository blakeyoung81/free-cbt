import SwiftData
import SwiftUI

struct ActivityPlannerView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \PlannedActivity.scheduledFor) private var activities: [PlannedActivity]

    @State private var showAdd = false
    @State private var ratingActivity: PlannedActivity?

    private var upcoming: [PlannedActivity] {
        activities.filter { !$0.isDone && $0.scheduledFor >= Calendar.current.startOfDay(for: .now) }
    }

    private var missed: [PlannedActivity] {
        activities.filter { !$0.isDone && $0.scheduledFor < Calendar.current.startOfDay(for: .now) }
    }

    private var completed: [PlannedActivity] {
        activities.filter(\.isDone).sorted { ($0.completedAt ?? $0.scheduledFor) > ($1.completedAt ?? $1.scheduledFor) }
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Action comes before motivation")
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                    Text("When mood is low, we wait to feel like doing things. Behavioral activation flips that: schedule something small, do it, then notice how it felt.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkSecondary)
                }
                .padding(.vertical, 6)
                .listRowBackground(Theme.accentSoft)
            }

            if activities.isEmpty {
                EmptyStateView(
                    pose: .steps,
                    systemImage: "calendar.badge.plus",
                    title: "Plan your first activity",
                    message: "Pick something you can do in under 30 minutes. Smaller is better.",
                    actionTitle: "Add activity",
                    action: { showAdd = true }
                )
                .listRowBackground(Color.clear)
            }

            if !upcoming.isEmpty {
                Section("Coming up") {
                    ForEach(upcoming) { activity in
                        ActivityRow(activity: activity) { ratingActivity = activity }
                            .listRowBackground(Theme.surface)
                    }
                    .onDelete { delete($0, from: upcoming) }
                }
            }

            if !missed.isEmpty {
                Section {
                    ForEach(missed) { activity in
                        ActivityRow(activity: activity) { ratingActivity = activity }
                            .listRowBackground(Theme.surface)
                    }
                    .onDelete { delete($0, from: missed) }
                } header: {
                    Text("Didn't happen yet")
                } footer: {
                    Text("That's okay. Mark it done if you did it, or swipe to remove it.")
                }
            }

            if !completed.isEmpty {
                Section("Done") {
                    ForEach(completed.prefix(20)) { activity in
                        ActivityRow(activity: activity) {}
                            .listRowBackground(Theme.surface)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Activity planner")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showAdd = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Add activity")
            }
        }
        .sheet(isPresented: $showAdd) { AddActivitySheet() }
        .sheet(item: $ratingActivity) { RateActivitySheet(activity: $0) }
    }

    private func delete(_ offsets: IndexSet, from list: [PlannedActivity]) {
        offsets.map { list[$0] }.forEach(context.delete)
        try? context.save()
    }
}

struct AddActivitySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var title = ""
    @State private var category: ActivityCategory = .enjoyment
    @State private var date = Calendar.current.date(byAdding: .hour, value: 1, to: .now) ?? .now
    @State private var predicted = 5

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Activity")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                        TextField("e.g. Walk around the block", text: $title)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 48)
                            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous).strokeBorder(Theme.hairline))
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Type")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                        FlowLayout(spacing: 8) {
                            ForEach(ActivityCategory.allCases) { option in
                                Chip(title: option.label, isSelected: option == category) { category = option }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Ideas")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                        FlowLayout(spacing: 8) {
                            ForEach(category.ideas, id: \.self) { idea in
                                Button(idea) { title = idea }
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.accent)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Theme.accentSoft, in: Capsule())
                                    .buttonStyle(.pressable)
                            }
                        }
                    }

                    DatePicker("When", selection: $date, in: Calendar.current.startOfDay(for: .now)...)
                        .font(.subheadline.weight(.semibold))
                        .card(padding: 14)

                    RatingSlider(label: "How much do you expect to enjoy it?", value: $predicted, range: 0...10, step: 1, suffix: "/10")
                        .card()
                }
                .padding(Theme.gutter)
            }
            .screenBackground()
            .navigationTitle("New activity")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        context.insert(PlannedActivity(title: trimmed, category: category, scheduledFor: date, predictedEnjoyment: predicted))
                        try? context.save()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct RateActivitySheet: View {
    let activity: PlannedActivity

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var enjoyment = 5
    @State private var accomplishment = 5
    @State private var note = ""
    @State private var saved = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(activity.title)
                            .font(.rounded(.title2, weight: .bold))
                            .foregroundStyle(Theme.ink)
                        Text("You expected to enjoy this \(activity.predictedEnjoyment)/10. How did it actually go?")
                            .font(.body)
                            .foregroundStyle(Theme.inkSecondary)
                    }

                    VStack(spacing: 20) {
                        RatingSlider(label: "Enjoyment", value: $enjoyment, range: 0...10, step: 1, suffix: "/10")
                        RatingSlider(label: "Sense of accomplishment", value: $accomplishment, range: 0...10, step: 1, suffix: "/10")
                    }
                    .card()

                    LabeledEditor(label: "Anything you noticed? (optional)", prompt: "How did your mood change before, during, and after?", text: $note, minHeight: 96)
                }
                .padding(Theme.gutter)
            }
            .screenBackground()
            .navigationTitle("How did it go?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button("Mark as done") {
                    activity.isDone = true
                    activity.actualEnjoyment = enjoyment
                    activity.actualAccomplishment = accomplishment
                    activity.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
                    activity.completedAt = .now
                    try? context.save()
                    saved = true
                    dismiss()
                }
                .buttonStyle(.primary)
                .padding(.horizontal, Theme.gutter)
                .padding(.vertical, 12)
                .background(Theme.canvas)
            }
            .sensoryFeedback(.success, trigger: saved)
        }
        .presentationDetents([.large])
    }
}
