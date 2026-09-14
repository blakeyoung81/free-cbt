import SwiftUI

struct ToolsView: View {
    @State private var showBreathing = false
    @State private var showGrounding = false
    @State private var showCrisis = false
    @State private var showThoughtRecord = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle(title: "Calm your body")
                        Button { showBreathing = true } label: {
                            HStack(spacing: 16) {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("Guided breathing")
                                        .font(.rounded(.title3, weight: .bold))
                                        .foregroundStyle(Theme.ink)
                                    Text("Slow your breath to settle a racing heart. Box and extended exhale patterns.")
                                        .font(.subheadline)
                                        .foregroundStyle(Theme.inkSecondary)
                                        .multilineTextAlignment(.leading)
                                }
                                Spacer(minLength: 0)
                                BreathingGlyph()
                                    .frame(width: 72, height: 72)
                            }
                            .card()
                        }
                        .buttonStyle(.pressable)

                        toolRow(
                            title: "5-4-3-2-1 grounding",
                            subtitle: "Come back to the present using your five senses.",
                            symbol: "hand.raised.fingers.spread"
                        ) { showGrounding = true }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle(title: "Change your thinking")
                        toolRow(
                            title: "Thought record",
                            subtitle: "The core CBT exercise. Catch, check, and change a thought.",
                            symbol: "square.and.pencil"
                        ) { showThoughtRecord = true }

                        NavigationLink {
                            DistortionLibraryView()
                        } label: {
                            toolLabel(
                                title: "Thinking traps",
                                subtitle: "Learn the 12 common patterns that distort how we see things.",
                                symbol: "book"
                            )
                        }
                        .buttonStyle(.pressable)
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle(title: "Change what you do")
                        NavigationLink {
                            ActivityPlannerView()
                        } label: {
                            toolLabel(
                                title: "Activity planner",
                                subtitle: "Schedule small activities that bring enjoyment or a sense of accomplishment.",
                                symbol: "calendar.badge.plus"
                            )
                        }
                        .buttonStyle(.pressable)
                    }

                    Button { showCrisis = true } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "phone.fill")
                                .font(.headline)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Help right now")
                                    .font(.headline)
                                Text("Crisis lines you can call or text, any time.")
                                    .font(.subheadline)
                                    .opacity(0.85)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                        }
                        .foregroundStyle(Theme.alert)
                        .padding(18)
                        .background(Theme.alertSoft, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                    }
                    .buttonStyle(.pressable)
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.vertical, 8)
                .padding(.bottom, 24)
            }
            .screenBackground()
            .navigationTitle("Tools")
            .fullScreenCover(isPresented: $showBreathing) { BreathingView() }
            .fullScreenCover(isPresented: $showGrounding) { GroundingView() }
            .fullScreenCover(isPresented: $showThoughtRecord) { ThoughtRecordFlow() }
            .sheet(isPresented: $showCrisis) { NavigationStack { CrisisResourcesView() } }
        }
    }

    private func toolRow(title: String, subtitle: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            toolLabel(title: title, subtitle: subtitle, symbol: symbol)
        }
        .buttonStyle(.pressable)
    }

    private func toolLabel(title: String, subtitle: String, symbol: String) -> some View {
        HStack(spacing: 14) {
            IconBadge(systemName: symbol, size: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSecondary)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.inkTertiary)
        }
        .card(padding: 16)
    }
}

private struct BreathingGlyph: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expanded = false

    var body: some View {
        ZStack {
            Circle().fill(Theme.accentSoft)
            Circle()
                .fill(Theme.accent.opacity(0.85))
                .scaleEffect(expanded ? 0.7 : 0.4)
        }
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 4).repeatForever(autoreverses: true)) {
                expanded = true
            }
        }
    }
}

// MARK: - Thinking traps

struct DistortionLibraryView: View {
    var body: some View {
        List {
            BuddyTip(pose: .magnifier, text: "Everyone falls into these. Spotting the pattern is the first step to loosening its grip.")
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 8, trailing: 0))
            ForEach(Distortion.all) { distortion in
            NavigationLink {
                DistortionDetailView(distortion: distortion)
            } label: {
                HStack(spacing: 12) {
                    IconBadge(systemName: distortion.symbol, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(distortion.name)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                        Text(distortion.summary)
                            .font(.subheadline)
                            .foregroundStyle(Theme.inkSecondary)
                    }
                }
                .padding(.vertical, 4)
            }
            .listRowBackground(Theme.surface)
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Thinking traps")
    }
}

struct DistortionDetailView: View {
    let distortion: Distortion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                IconBadge(systemName: distortion.symbol, size: 64)
                Text(distortion.name)
                    .font(.rounded(.largeTitle, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Text(distortion.summary)
                    .font(.title3)
                    .foregroundStyle(Theme.inkSecondary)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Sounds like")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.inkSecondary)
                    Text(distortion.example)
                        .font(.title3.italic())
                        .foregroundStyle(Theme.ink)
                }
                .card()

                VStack(alignment: .leading, spacing: 14) {
                    Text("Questions to ask yourself")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.inkSecondary)
                    ForEach(distortion.questions, id: \.self) { question in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "questionmark.circle.fill")
                                .foregroundStyle(Theme.accent)
                            Text(question)
                                .foregroundStyle(Theme.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .card()
            }
            .padding(Theme.gutter)
        }
        .screenBackground()
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Crisis resources

struct CrisisResourcesView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("You don't have to handle this alone. These services are free, confidential, and available 24/7.")
                    .font(.title3)
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text("If you or someone else is in immediate danger, call 911 or your local emergency number.")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.alert)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.alertSoft, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))

                VStack(spacing: 12) {
                    resource(title: "988 Suicide & Crisis Lifeline", detail: "Call 988 (US)", symbol: "phone.fill", url: "tel://988")
                    resource(title: "988 by text", detail: "Text 988 (US)", symbol: "message.fill", url: "sms:988")
                    resource(title: "Crisis Text Line", detail: "Text HOME to 741741 (US)", symbol: "message.fill", url: "sms:741741&body=HOME")
                    resource(title: "Emergency services", detail: "Call 911 (US)", symbol: "staroflife.fill", url: "tel://911")
                    resource(title: "Outside the US", detail: "Find a helpline in your country", symbol: "globe", url: "https://findahelpline.com")
                }
            }
            .padding(Theme.gutter)
        }
        .screenBackground()
        .navigationTitle("Help right now")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
    }

    private func resource(title: String, detail: String, symbol: String, url: String) -> some View {
        Link(destination: URL(string: url)!) {
            HStack(spacing: 14) {
                IconBadge(systemName: symbol, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkSecondary)
                }
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.inkTertiary)
            }
            .card(padding: 16)
        }
        .buttonStyle(.pressable)
    }
}
