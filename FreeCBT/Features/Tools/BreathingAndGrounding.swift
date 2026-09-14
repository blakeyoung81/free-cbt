import SwiftUI

// MARK: - Breathing

struct BreathingView: View {
    struct Phase: Equatable {
        let label: String
        let seconds: Int
        let scale: CGFloat
    }

    enum Pattern: String, CaseIterable, Identifiable {
        case box = "Box"
        case calm = "Long exhale"

        var id: String { rawValue }

        var phases: [Phase] {
            switch self {
            case .box:
                [Phase(label: "Breathe in", seconds: 4, scale: 1),
                 Phase(label: "Hold", seconds: 4, scale: 1),
                 Phase(label: "Breathe out", seconds: 4, scale: 0.55),
                 Phase(label: "Hold", seconds: 4, scale: 0.55)]
            case .calm:
                [Phase(label: "Breathe in", seconds: 4, scale: 1),
                 Phase(label: "Breathe out", seconds: 6, scale: 0.55)]
            }
        }

        var description: String {
            switch self {
            case .box: "In for 4, hold for 4, out for 4, hold for 4."
            case .calm: "In for 4, out for 6. A longer exhale tells your body it's safe."
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var pattern: Pattern = .box
    @State private var isRunning = false
    @State private var phase: Phase?
    @State private var countdown = 0
    @State private var scale: CGFloat = 0.55
    @State private var cycles = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                        .frame(width: 44, height: 44)
                        .background(Theme.surface, in: Circle())
                }
                .accessibilityLabel("Close")
            }
            .padding(.horizontal, Theme.gutter)

            Spacer()

            ZStack {
                Circle()
                    .fill(Theme.accentSoft)
                    .frame(width: 280, height: 280)
                Circle()
                    .fill(Theme.accent)
                    .frame(width: 280, height: 280)
                    .scaleEffect(reduceMotion ? 0.55 : scale)
                    .opacity(0.9)
                VStack(spacing: 6) {
                    Text(phase?.label ?? "Ready")
                        .font(.rounded(.title, weight: .bold))
                    if isRunning {
                        Text("\(countdown)")
                            .font(.rounded(.title2, weight: .medium).monospacedDigit())
                            .contentTransition(.numericText(countsDown: true))
                    }
                }
                .foregroundStyle(Theme.onAccent)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(isRunning ? "\(phase?.label ?? ""), \(countdown)" : "Ready to begin")

            Spacer()

            VStack(spacing: 20) {
                if !isRunning {
                    Picker("Pattern", selection: $pattern) {
                        ForEach(Pattern.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Text(isRunning ? (cycles > 0 ? "\(cycles) \(cycles == 1 ? "round" : "rounds") complete" : pattern.description) : pattern.description)
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(minHeight: 40)
                Button(isRunning ? "Finish" : "Begin") {
                    isRunning.toggle()
                }
                .buttonStyle(.primary)
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.bottom, 24)
        }
        .screenBackground()
        .sensoryFeedback(.impact(weight: .light), trigger: phase)
        .task(id: isRunning) {
            guard isRunning else {
                phase = nil
                withAnimation(.easeOut(duration: 0.6)) { scale = 0.55 }
                return
            }
            cycles = 0
            while !Task.isCancelled {
                for next in pattern.phases {
                    phase = next
                    withAnimation(.easeInOut(duration: Double(next.seconds))) { scale = next.scale }
                    for remaining in stride(from: next.seconds, to: 0, by: -1) {
                        withAnimation { countdown = remaining }
                        try? await Task.sleep(for: .seconds(1))
                        if Task.isCancelled { return }
                    }
                }
                cycles += 1
            }
        }
        .onDisappear { isRunning = false }
    }
}

// MARK: - Grounding

struct GroundingView: View {
    private struct Sense {
        let count: Int
        let verb: String
        let symbol: String
        let hint: String
    }

    private let senses = [
        Sense(count: 5, verb: "see", symbol: "eye", hint: "Look around slowly. A color, a shadow, something small you'd usually miss."),
        Sense(count: 4, verb: "can feel", symbol: "hand.point.up.left", hint: "Your feet on the floor, fabric on your skin, the air temperature."),
        Sense(count: 3, verb: "hear", symbol: "ear", hint: "Near and far. Traffic, a fan, your own breathing."),
        Sense(count: 2, verb: "smell", symbol: "nose", hint: "If nothing comes, name two smells you like."),
        Sense(count: 1, verb: "taste", symbol: "mouth", hint: "Or one thing you're grateful for right now."),
    ]

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0
    @State private var notes: [String] = Array(repeating: "", count: 5)

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 24) {
                if index < senses.count {
                    let sense = senses[index]
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            ForEach(senses.indices, id: \.self) { i in
                                Capsule()
                                    .fill(i <= index ? Theme.accent : Theme.hairline)
                                    .frame(height: 4)
                            }
                        }
                        .accessibilityHidden(true)

                        IconBadge(systemName: sense.symbol, size: 64)
                            .padding(.top, 12)
                        Text("Name \(sense.count) \(sense.count == 1 ? "thing" : "things") you \(sense.verb)")
                            .font(.rounded(.largeTitle, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(sense.hint)
                            .font(.title3)
                            .foregroundStyle(Theme.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        LabeledEditor(label: "Jot them down (optional)", prompt: "Or just say them to yourself.", text: $notes[index], minHeight: 100)
                            .padding(.top, 8)
                    }
                    .id(index)
                    .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))

                    Spacer()

                    Button(index == senses.count - 1 ? "Finish" : "Next") {
                        withAnimation(.smooth) { index += 1 }
                    }
                    .buttonStyle(.primary)
                } else {
                    Spacer()
                    VStack(alignment: .leading, spacing: 16) {
                        IconBadge(systemName: "checkmark", size: 64)
                        Text("You're here, right now")
                            .font(.rounded(.largeTitle, weight: .bold))
                            .foregroundStyle(Theme.ink)
                        Text("Take one more slow breath. Notice if anything feels even slightly different than when you started.")
                            .font(.title3)
                            .foregroundStyle(Theme.inkSecondary)
                    }
                    Spacer()
                    Button("Done") { dismiss() }
                        .buttonStyle(.primary)
                }
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.bottom, 24)
            .screenBackground()
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Close")
                }
            }
        }
    }
}
