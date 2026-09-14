import SwiftData
import SwiftUI

struct MoodCheckInSheet: View {
    let initialLevel: MoodLevel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(StoreManager.self) private var store

    @State private var level: MoodLevel
    @State private var emotions: Set<String> = []
    @State private var note = ""
    @State private var factors: Set<String> = []
    @State private var didSave = false
    @State private var showPaywall = false
    @State private var suggestingEmotions = false
    @State private var suggestionMessage: String?
    @State private var showCrisis = false

    init(initialLevel: MoodLevel) {
        self.initialLevel = initialLevel
        _level = State(initialValue: initialLevel)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Overall mood")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                        HStack(spacing: 8) {
                            ForEach(MoodLevel.allCases) { option in
                                Button {
                                    level = option
                                } label: {
                                    VStack(spacing: 6) {
                                        Image(systemName: option.symbol)
                                            .font(.system(size: 22, weight: .medium))
                                            .frame(height: 26)
                                        Text(option.label)
                                            .font(.caption.weight(.medium))
                                    }
                                    .foregroundStyle(option == level ? Theme.onAccent : Theme.ink)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(
                                        option == level ? Theme.accent : Theme.surface,
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    )
                                }
                                .buttonStyle(.pressable)
                                .sensoryFeedback(.selection, trigger: level)
                                .accessibilityAddTraits(option == level ? .isSelected : [])
                            }
                        }
                    }

                    emotionPicker(title: "Anything heavy?", options: EmotionCatalog.difficult)
                    emotionPicker(title: "Anything good?", options: EmotionCatalog.pleasant)

                    LabeledEditor(
                        label: "What's going on? (optional)",
                        prompt: "A few words is plenty.",
                        text: $note,
                        minHeight: 96
                    )

                    if OnDeviceIntelligence.isAvailable && !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        emotionSuggestionButton
                    }

                    factorsSection
                }
                .padding(Theme.gutter)
            }
            .screenBackground()
            .navigationTitle("Check in")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button("Save check-in", action: save)
                    .buttonStyle(.primary)
                    .padding(.horizontal, Theme.gutter)
                    .padding(.vertical, 12)
                    .background(Theme.canvas)
            }
            .sensoryFeedback(.success, trigger: didSave)
            .sheet(isPresented: $showPaywall) { InsightPaywallSheet() }
            .sheet(isPresented: $showCrisis) { NavigationStack { CrisisResourcesView() } }
        }
    }

    private var emotionSuggestionButton: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                suggestEmotions()
            } label: {
                HStack(spacing: 8) {
                    if suggestingEmotions {
                        ProgressView().tint(Theme.accent)
                    } else {
                        Image(systemName: "apple.intelligence")
                    }
                    Text(suggestingEmotions ? "Buddy is reading your note" : "Help me name the feeling")
                    Spacer()
                    Text("On device")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.inkSecondary)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .padding(14)
                .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.pressable)
            .disabled(suggestingEmotions)

            if let suggestionMessage {
                Text(suggestionMessage)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSecondary)
            }
        }
    }

    private var factorsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("What's been going on today?")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                if !store.isSubscribed { InsightBadge() }
            }
            FlowLayout(spacing: 8) {
                ForEach(MoodFactor.allCases) { factor in
                    Chip(title: factor.label, isSelected: factors.contains(factor.rawValue)) {
                        guard store.isSubscribed else {
                            showPaywall = true
                            return
                        }
                        if factors.contains(factor.rawValue) {
                            factors.remove(factor.rawValue)
                        } else {
                            factors.insert(factor.rawValue)
                        }
                    }
                    .opacity(store.isSubscribed ? 1 : 0.6)
                }
            }
            Text(store.isSubscribed
                 ? "Tagging factors lets Trends show what lifts or lowers your mood."
                 : "With Insight, tag factors like sleep and exercise to see what affects your mood.")
                .font(.footnote)
                .foregroundStyle(Theme.inkSecondary)
        }
    }

    private func suggestEmotions() {
        if CrisisDetector.containsCrisisLanguage(note) {
            showCrisis = true
            return
        }
        suggestingEmotions = true
        suggestionMessage = nil
        Task {
            defer { suggestingEmotions = false }
            do {
                let suggested = try await OnDeviceIntelligence.suggestEmotions(note: note)
                withAnimation(.smooth) { emotions.formUnion(suggested) }
                suggestionMessage = suggested.isEmpty
                    ? "Buddy wasn't sure. Pick whatever feels closest."
                    : "Buddy picked \(suggested.joined(separator: ", ")). Change anything that doesn't fit."
            } catch {
                suggestionMessage = (error as? LocalizedError)?.errorDescription
            }
        }
    }

    private func emotionPicker(title: String, options: [String]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
            FlowLayout(spacing: 8) {
                ForEach(options, id: \.self) { emotion in
                    Chip(title: emotion, isSelected: emotions.contains(emotion)) {
                        if emotions.contains(emotion) {
                            emotions.remove(emotion)
                        } else {
                            emotions.insert(emotion)
                        }
                    }
                }
            }
        }
    }

    private func save() {
        let ordered = (EmotionCatalog.difficult + EmotionCatalog.pleasant).filter { emotions.contains($0) }
        let orderedFactors = MoodFactor.allCases.map(\.rawValue).filter { factors.contains($0) }
        context.insert(MoodEntry(
            level: level.rawValue,
            emotions: ordered,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            factors: orderedFactors
        ))
        try? context.save()
        didSave = true
        dismiss()
    }
}
