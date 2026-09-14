import SwiftData
import SwiftUI

struct ThoughtRecordDraft {
    var situation = ""
    var emotions: [EmotionRating] = []
    var automaticThought = ""
    var beliefBefore = 70
    var distortionIDs: [String] = []
    var evidenceFor = ""
    var evidenceAgainst = ""
    var balancedThought = ""
    var beliefAfter = 50
    var emotionsAfter: [EmotionRating] = []

    static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct ThoughtRecordFlow: View {
    enum Step: Int, CaseIterable {
        case situation, emotions, thought, traps, evidenceFor, evidenceAgainst, balanced, rerate

        var title: String {
            switch self {
            case .situation: "What happened?"
            case .emotions: "What did you feel?"
            case .thought: "What went through your mind?"
            case .traps: "Spot the thinking traps"
            case .evidenceFor: "Evidence for the thought"
            case .evidenceAgainst: "Evidence against the thought"
            case .balanced: "A more balanced view"
            case .rerate: "How do you feel now?"
            }
        }

        var subtitle: String {
            switch self {
            case .situation: "Describe the moment the feeling showed up."
            case .emotions: "Pick every emotion that fits, then rate how strong each one was."
            case .thought: "This is often called the automatic thought. It's the one that stung the most."
            case .traps: "Thoughts often follow familiar patterns. Tap any that fit. It's fine to pick none."
            case .evidenceFor: "Be fair to the thought. What makes it feel true?"
            case .evidenceAgainst: "Now look for what the thought leaves out."
            case .balanced: "You don't have to believe the opposite. Aim for something fair and believable."
            case .rerate: "Re-rate the original thought and your emotions. Any shift counts."
            }
        }
    }

    var onSaved: ((ThoughtRecord) -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var draft = ThoughtRecordDraft()
    @State private var step: Step = .situation
    @State private var movingForward = true
    @State private var savedRecord: ThoughtRecord?
    @State private var confirmDiscard = false
    @State private var customEmotion = ""
    @State private var trapReasons: [String: String] = [:]
    @State private var balancedIdeas: [String] = []
    @State private var aiLoading = false
    @State private var aiError: String?
    @State private var showCrisis = false

    var body: some View {
        NavigationStack {
            Group {
                if let savedRecord {
                    ThoughtRecordSummaryView(record: savedRecord) { dismiss() }
                } else {
                    flow
                }
            }
            .screenBackground()
        }
        .interactiveDismissDisabled()
    }

    private var flow: some View {
        VStack(spacing: 0) {
            progressHeader

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(step.title)
                            .font(.rounded(.title, weight: .bold))
                            .foregroundStyle(Theme.ink)
                        Text(step.subtitle)
                            .font(.body)
                            .foregroundStyle(Theme.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    stepContent
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.top, 20)
                .padding(.bottom, 32)
                .id(step)
                .transition(stepTransition)
            }
            .scrollDismissesKeyboard(.interactively)

            bottomBar
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button {
                    if hasContent { confirmDiscard = true } else { dismiss() }
                } label: {
                    Image(systemName: "xmark")
                }
                .accessibilityLabel("Close")
            }
        }
        .sheet(isPresented: $showCrisis) { NavigationStack { CrisisResourcesView() } }
        .confirmationDialog("Discard this thought record?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard", role: .destructive) { dismiss() }
            Button("Keep writing", role: .cancel) {}
        }
    }

    private var stepTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .move(edge: movingForward ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: movingForward ? .leading : .trailing).combined(with: .opacity)
        )
    }

    private var progressHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Step \(step.rawValue + 1) of \(Step.allCases.count)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.inkSecondary)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.hairline)
                    Capsule()
                        .fill(Theme.accent)
                        .frame(width: proxy.size.width * CGFloat(step.rawValue + 1) / CGFloat(Step.allCases.count))
                }
            }
            .frame(height: 4)
            .animation(.smooth, value: step)
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.top, 4)
        .accessibilityElement(children: .combine)
    }

    private var bottomBar: some View {
        HStack(spacing: 12) {
            if step != .situation {
                Button("Back") { go(to: step.rawValue - 1) }
                    .buttonStyle(.secondary)
                    .frame(width: 110)
            }
            Button(step == .rerate ? "Save record" : "Next") {
                if step == .rerate {
                    save()
                } else {
                    go(to: step.rawValue + 1)
                }
            }
            .buttonStyle(.primary)
            .disabled(!canContinue)
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.vertical, 12)
        .background(Theme.canvas)
    }

    // MARK: Step content

    @ViewBuilder
    private var stepContent: some View {
        switch step {
        case .situation:
            VStack(alignment: .leading, spacing: 20) {
                LabeledEditor(label: "The situation", prompt: CBTPrompts.situation, text: $draft.situation, minHeight: 160)
                BuddyTip(pose: .magnifier, text: "Detectives start with the facts. Just what happened, not what it meant.")
            }

        case .emotions:
            emotionsStep

        case .thought:
            VStack(alignment: .leading, spacing: 24) {
                LabeledEditor(label: "The thought", prompt: CBTPrompts.thought, text: $draft.automaticThought, minHeight: 140)
                RatingSlider(label: "How much do you believe it?", value: $draft.beliefBefore)
            }

        case .traps:
            trapsStep

        case .evidenceFor:
            VStack(alignment: .leading, spacing: 20) {
                quotedThought
                LabeledEditor(label: "What supports it", prompt: CBTPrompts.evidenceFor, text: $draft.evidenceFor, minHeight: 160)
                BuddyTip(pose: .scales, text: "Only facts count here. Feelings and guesses go in a different pile.")
            }

        case .evidenceAgainst:
            VStack(alignment: .leading, spacing: 20) {
                quotedThought
                LabeledEditor(label: "What doesn't fit", prompt: CBTPrompts.evidenceAgainst, text: $draft.evidenceAgainst, minHeight: 160)
                helperQuestions(challengeQuestions)
            }

        case .balanced:
            VStack(alignment: .leading, spacing: 20) {
                quotedThought
                LabeledEditor(label: "Balanced thought", prompt: CBTPrompts.balanced, text: $draft.balancedThought, minHeight: 140)
                if OnDeviceIntelligence.isAvailable {
                    balancedIdeasSection
                }
                helperQuestions(CBTPrompts.balancedHelpers)
            }

        case .rerate:
            rerateStep
        }
    }

    private var emotionsStep: some View {
        VStack(alignment: .leading, spacing: 24) {
            FlowLayout(spacing: 8) {
                ForEach(allEmotionOptions, id: \.self) { name in
                    Chip(title: name, isSelected: draft.emotions.contains { $0.name == name }) {
                        toggleEmotion(name)
                    }
                }
            }

            HStack(spacing: 8) {
                TextField("Add your own", text: $customEmotion)
                    .submitLabel(.done)
                    .onSubmit(addCustomEmotion)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous).strokeBorder(Theme.hairline))
                Button("Add", action: addCustomEmotion)
                    .font(.subheadline.weight(.semibold))
                    .disabled(ThoughtRecordDraft.trimmed(customEmotion).isEmpty)
            }

            if !draft.emotions.isEmpty {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach($draft.emotions) { $emotion in
                        RatingSlider(label: emotion.name, value: $emotion.intensity)
                    }
                }
                .card()
            }
        }
    }

    private var trapsStep: some View {
        VStack(alignment: .leading, spacing: 10) {
            quotedThought
                .padding(.bottom, 6)
            if OnDeviceIntelligence.isAvailable {
                aiButton(title: trapReasons.isEmpty ? "Ask Buddy to spot traps" : "Ask Buddy again", action: suggestTraps)
                    .padding(.bottom, 6)
            }
            ForEach(Distortion.all) { distortion in
                let isSelected = draft.distortionIDs.contains(distortion.id)
                Button {
                    if isSelected {
                        draft.distortionIDs.removeAll { $0 == distortion.id }
                    } else {
                        draft.distortionIDs.append(distortion.id)
                    }
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        IconBadge(systemName: distortion.symbol, size: 36)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(distortion.name)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(Theme.ink)
                            Text(distortion.summary)
                                .font(.subheadline)
                                .foregroundStyle(Theme.inkSecondary)
                                .multilineTextAlignment(.leading)
                            if let reason = trapReasons[distortion.id] {
                                Label(reason, systemImage: "apple.intelligence")
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.accent)
                                    .multilineTextAlignment(.leading)
                                    .padding(.top, 4)
                            }
                        }
                        Spacer(minLength: 0)
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(isSelected ? Theme.accent : Theme.inkTertiary)
                    }
                    .padding(14)
                    .background(
                        isSelected ? Theme.accentSoft : Theme.surface,
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(isSelected ? Theme.accent.opacity(0.4) : Theme.hairline)
                    )
                }
                .buttonStyle(.pressable)
                .sensoryFeedback(.selection, trigger: isSelected)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private var rerateStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            quotedThought
            VStack(alignment: .leading, spacing: 18) {
                RatingSlider(label: "Belief in the original thought", value: $draft.beliefAfter)
                Text("Before: \(draft.beliefBefore)%")
                    .font(.caption)
                    .foregroundStyle(Theme.inkSecondary)
            }
            .card()

            if !draft.emotionsAfter.isEmpty {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach($draft.emotionsAfter) { $emotion in
                        VStack(alignment: .leading, spacing: 4) {
                            RatingSlider(label: emotion.name, value: $emotion.intensity)
                            if let before = draft.emotions.first(where: { $0.name == emotion.name }) {
                                Text("Before: \(before.intensity)%")
                                    .font(.caption)
                                    .foregroundStyle(Theme.inkSecondary)
                            }
                        }
                    }
                }
                .card()
            }
        }
    }

    private var quotedThought: some View {
        HStack(alignment: .top, spacing: 12) {
            Rectangle()
                .fill(Theme.accent)
                .frame(width: 3)
            Text(draft.automaticThought)
                .font(.body.italic())
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 2)
        .accessibilityLabel("Your thought: \(draft.automaticThought)")
    }

    private func helperQuestions(_ questions: [String]) -> some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(questions, id: \.self) { question in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "questionmark.circle")
                            .foregroundStyle(Theme.accent)
                        Text(question)
                            .font(.subheadline)
                            .foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.top, 10)
        } label: {
            Text("Questions that can help")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.accent)
        }
        .card(padding: 16)
    }

    // MARK: Apple Intelligence

    private func aiButton(title: String, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: action) {
                HStack(spacing: 10) {
                    if aiLoading {
                        ProgressView().tint(Theme.accent)
                    } else {
                        Image(systemName: "apple.intelligence")
                    }
                    Text(aiLoading ? "Buddy is thinking" : title)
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
            .disabled(aiLoading)

            if let aiError {
                Text(aiError)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSecondary)
            }
        }
    }

    private var balancedIdeasSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            aiButton(title: balancedIdeas.isEmpty ? "Get ideas from Buddy" : "More ideas", action: suggestBalancedThoughts)
            ForEach(balancedIdeas, id: \.self) { idea in
                Button {
                    draft.balancedThought = idea
                } label: {
                    HStack(alignment: .top, spacing: 10) {
                        Text(idea)
                            .font(.subheadline)
                            .foregroundStyle(Theme.ink)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.left")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                    }
                    .card(padding: 14)
                }
                .buttonStyle(.pressable)
                .accessibilityHint("Uses this as your balanced thought. You can edit it.")
            }
            if !balancedIdeas.isEmpty {
                Text("Tap an idea to use it, then make it your own.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSecondary)
            }
        }
    }

    /// Safety first: never route crisis language to a model. Show real resources instead.
    private func needsCrisisSupport() -> Bool {
        let text = [draft.situation, draft.automaticThought, draft.evidenceFor, draft.evidenceAgainst].joined(separator: " ")
        if CrisisDetector.containsCrisisLanguage(text) {
            showCrisis = true
            return true
        }
        return false
    }

    private func suggestTraps() {
        guard !needsCrisisSupport() else { return }
        aiLoading = true
        aiError = nil
        Task {
            defer { aiLoading = false }
            do {
                let suggestions = try await OnDeviceIntelligence.suggestThinkingTraps(
                    thought: draft.automaticThought, situation: draft.situation
                )
                withAnimation(.smooth) {
                    trapReasons = Dictionary(uniqueKeysWithValues: suggestions.map { ($0.distortionID, $0.reason) })
                    for suggestion in suggestions where !draft.distortionIDs.contains(suggestion.distortionID) {
                        draft.distortionIDs.append(suggestion.distortionID)
                    }
                }
                if suggestions.isEmpty {
                    aiError = "Buddy didn't spot a clear trap. That's okay, pick any that feel right to you."
                }
            } catch {
                aiError = (error as? LocalizedError)?.errorDescription
            }
        }
    }

    private func suggestBalancedThoughts() {
        guard !needsCrisisSupport() else { return }
        aiLoading = true
        aiError = nil
        Task {
            defer { aiLoading = false }
            do {
                let ideas = try await OnDeviceIntelligence.suggestBalancedThoughts(
                    thought: draft.automaticThought,
                    situation: draft.situation,
                    evidenceFor: draft.evidenceFor,
                    evidenceAgainst: draft.evidenceAgainst
                )
                withAnimation(.smooth) { balancedIdeas = ideas }
            } catch {
                aiError = (error as? LocalizedError)?.errorDescription
            }
        }
    }

    // MARK: Logic

    private var allEmotionOptions: [String] {
        let custom = draft.emotions.map(\.name).filter { !EmotionCatalog.difficult.contains($0) }
        return EmotionCatalog.difficult + custom
    }

    private var challengeQuestions: [String] {
        let fromTraps = draft.distortionIDs.compactMap { Distortion.byID[$0] }.flatMap(\.questions)
        let general = [
            "Is there another way to explain what happened?",
            "What would I tell a close friend who had this thought?",
            "Am I confusing a thought with a fact?",
        ]
        return Array((fromTraps + general).prefix(6))
    }

    private var hasContent: Bool {
        !ThoughtRecordDraft.trimmed(draft.situation).isEmpty || !ThoughtRecordDraft.trimmed(draft.automaticThought).isEmpty
    }

    private var canContinue: Bool {
        switch step {
        case .situation: !ThoughtRecordDraft.trimmed(draft.situation).isEmpty
        case .emotions: !draft.emotions.isEmpty
        case .thought: !ThoughtRecordDraft.trimmed(draft.automaticThought).isEmpty
        case .balanced: !ThoughtRecordDraft.trimmed(draft.balancedThought).isEmpty
        default: true
        }
    }

    private func toggleEmotion(_ name: String) {
        if let index = draft.emotions.firstIndex(where: { $0.name == name }) {
            draft.emotions.remove(at: index)
        } else {
            draft.emotions.append(EmotionRating(name: name, intensity: 60))
        }
    }

    private func addCustomEmotion() {
        let name = ThoughtRecordDraft.trimmed(customEmotion).capitalized
        guard !name.isEmpty else { return }
        if !draft.emotions.contains(where: { $0.name == name }) {
            draft.emotions.append(EmotionRating(name: name, intensity: 60))
        }
        customEmotion = ""
    }

    private func go(to rawValue: Int) {
        guard let next = Step(rawValue: rawValue) else { return }
        if next == .rerate {
            // Carry emotions forward, keeping any re-ratings already made.
            draft.emotionsAfter = draft.emotions.map { original in
                draft.emotionsAfter.first(where: { $0.name == original.name }) ?? original
            }
            if draft.beliefAfter > draft.beliefBefore { draft.beliefAfter = draft.beliefBefore }
        }
        movingForward = next.rawValue > step.rawValue
        aiError = nil
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.35)) {
            step = next
        }
    }

    private func save() {
        let record = ThoughtRecord(
            situation: ThoughtRecordDraft.trimmed(draft.situation),
            emotions: draft.emotions,
            automaticThought: ThoughtRecordDraft.trimmed(draft.automaticThought),
            beliefBefore: draft.beliefBefore,
            distortionIDs: draft.distortionIDs,
            evidenceFor: ThoughtRecordDraft.trimmed(draft.evidenceFor),
            evidenceAgainst: ThoughtRecordDraft.trimmed(draft.evidenceAgainst),
            balancedThought: ThoughtRecordDraft.trimmed(draft.balancedThought),
            beliefAfter: draft.beliefAfter,
            emotionsAfter: draft.emotionsAfter
        )
        context.insert(record)
        try? context.save()
        onSaved?(record)
        withAnimation(.smooth) { savedRecord = record }
    }
}

struct ThoughtRecordSummaryView: View {
    let record: ThoughtRecord
    let onDone: () -> Void

    @Environment(StoreManager.self) private var store
    @State private var openInsight = false
    @State private var celebrate = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 10) {
                    BuddyView(pose: .heart, height: 150)
                    Text("Nice work")
                        .font(.rounded(.largeTitle, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Text(headline)
                        .font(.title3)
                        .foregroundStyle(Theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 16) {
                    ChangeRow(label: "Belief in the thought", before: record.beliefBefore, after: record.beliefAfter)
                    ForEach(record.emotions) { emotion in
                        if let after = record.emotionsAfter.first(where: { $0.name == emotion.name }) {
                            ChangeRow(label: emotion.name, before: emotion.intensity, after: after.intensity)
                        }
                    }
                }
                .card()

                VStack(alignment: .leading, spacing: 8) {
                    Text("Your balanced thought")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.inkSecondary)
                    Text(record.balancedThought)
                        .font(.title3.weight(.medium))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .card()

                if store.isSubscribed {
                    Button("Talk it through with Insight") { openInsight = true }
                        .buttonStyle(.secondary)
                }
            }
            .padding(Theme.gutter)
        }
        .safeAreaInset(edge: .bottom) {
            Button("Done", action: onDone)
                .buttonStyle(.primary)
                .padding(.horizontal, Theme.gutter)
                .padding(.vertical, 12)
                .background(Theme.canvas)
        }
        .navigationDestination(isPresented: $openInsight) {
            InsightChatLauncher(initialMessage: "Here's a thought record I just finished. Can you help me reflect on it?\n\n" + record.insightSummary)
        }
        .onAppear { celebrate = true }
        .sensoryFeedback(.success, trigger: celebrate)
    }

    private var headline: String {
        let shift = record.beliefShift
        if shift >= 20 { return "Your belief in that thought dropped by \(shift) points. That's a real shift." }
        if shift > 0 { return "Your belief in that thought eased by \(shift) points. Small shifts add up." }
        return "Even when the feeling doesn't move yet, slowing down to examine a thought builds the skill."
    }
}

private struct ChangeRow: View {
    let label: String
    let before: Int
    let after: Int

    var body: some View {
        HStack {
            Text(label)
                .font(.body)
                .foregroundStyle(Theme.ink)
            Spacer()
            Text("\(before)%")
                .foregroundStyle(Theme.inkSecondary)
            Image(systemName: "arrow.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.inkTertiary)
            Text("\(after)%")
                .fontWeight(.semibold)
                .foregroundStyle(after < before ? Theme.accent : Theme.ink)
        }
        .font(.body.monospacedDigit())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): from \(before) percent to \(after) percent")
    }
}
