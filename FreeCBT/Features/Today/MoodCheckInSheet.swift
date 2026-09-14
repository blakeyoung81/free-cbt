import SwiftData
import SwiftUI

struct MoodCheckInSheet: View {
    let initialLevel: MoodLevel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var level: MoodLevel
    @State private var emotions: Set<String> = []
    @State private var note = ""
    @State private var didSave = false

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
        context.insert(MoodEntry(level: level.rawValue, emotions: ordered, note: note.trimmingCharacters(in: .whitespacesAndNewlines)))
        try? context.save()
        didSave = true
        dismiss()
    }
}
