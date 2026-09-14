import StoreKit
import SwiftData
import SwiftUI

struct InsightTabView: View {
    @Environment(StoreManager.self) private var store

    var body: some View {
        NavigationStack {
            Group {
                if !store.hasLoadedEntitlements {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if store.isSubscribed {
                    InsightHomeView()
                } else {
                    InsightPaywallView()
                }
            }
            .screenBackground()
        }
    }
}

// MARK: - Home

struct InsightHomeView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \InsightConversation.updatedAt, order: .reverse) private var conversations: [InsightConversation]

    @State private var launch: ChatLaunch?

    private struct ChatLaunch: Identifiable, Hashable {
        let id = UUID()
        let conversation: InsightConversation
        let initialMessage: String?
    }

    private let starters: [(title: String, message: String, symbol: String)] = [
        ("Something's weighing on me", "Something is weighing on me and I'd like help sorting through it.", "cloud.rain"),
        ("I can't stop worrying", "I keep worrying about something and can't seem to switch it off.", "arrow.triangle.2.circlepath"),
        ("Prepare for a hard conversation", "I have a difficult conversation coming up and I'm anxious about it.", "bubble.left.and.bubble.right"),
        ("I'm stuck and unmotivated", "I feel stuck and unmotivated, and I'm not sure where to start.", "tortoise"),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("What's on your mind?")
                            .font(.rounded(.largeTitle, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Insight guides you through CBT techniques, one question at a time. Pick a starting point or write your own.")
                            .font(.body)
                            .foregroundStyle(Theme.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    BuddyView(pose: .headset, height: 120)
                }

                VStack(spacing: 10) {
                    ForEach(starters, id: \.title) { starter in
                        Button {
                            start(with: starter.message)
                        } label: {
                            HStack(spacing: 14) {
                                IconBadge(systemName: starter.symbol, size: 40)
                                Text(starter.title)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(Theme.ink)
                                    .multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                                Image(systemName: "arrow.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(Theme.inkTertiary)
                            }
                            .card(padding: 14)
                        }
                        .buttonStyle(.pressable)
                    }

                    Button("Start a blank session") { start(with: nil) }
                        .buttonStyle(.secondary)
                        .padding(.top, 4)
                }

                if !conversations.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle(title: "Past sessions")
                        VStack(spacing: 0) {
                            ForEach(conversations.prefix(15)) { conversation in
                                Button {
                                    launch = ChatLaunch(conversation: conversation, initialMessage: nil)
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(conversation.title)
                                                .font(.body.weight(.medium))
                                                .foregroundStyle(Theme.ink)
                                                .lineLimit(1)
                                            Text(conversation.updatedAt, format: .relative(presentation: .named))
                                                .font(.caption)
                                                .foregroundStyle(Theme.inkSecondary)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.footnote.weight(.semibold))
                                            .foregroundStyle(Theme.inkTertiary)
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 12)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button("Delete session", role: .destructive) {
                                        context.delete(conversation)
                                        try? context.save()
                                    }
                                }
                                if conversation.id != conversations.prefix(15).last?.id {
                                    Divider().overlay(Theme.hairline).padding(.leading, 16)
                                }
                            }
                        }
                        .card(padding: 0)
                    }
                }

                Text("Insight is an AI guide, not a therapist, and can make mistakes. It can't respond to emergencies. If you're in crisis, call or text 988.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSecondary)
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.vertical, 8)
            .padding(.bottom, 24)
        }
        .navigationTitle("Insight")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $launch) { launch in
            InsightChatView(conversation: launch.conversation, initialMessage: launch.initialMessage)
        }
    }

    private func start(with message: String?) {
        let conversation = InsightConversation()
        context.insert(conversation)
        try? context.save()
        launch = ChatLaunch(conversation: conversation, initialMessage: message)
    }
}

/// Opens a fresh Insight session seeded with a message (used from thought records).
struct InsightChatLauncher: View {
    let initialMessage: String

    @Environment(\.modelContext) private var context
    @State private var conversation: InsightConversation?

    var body: some View {
        Group {
            if let conversation {
                InsightChatView(conversation: conversation, initialMessage: initialMessage)
            } else {
                ProgressView()
            }
        }
        .onAppear {
            guard conversation == nil else { return }
            let new = InsightConversation(title: "Thought record reflection")
            context.insert(new)
            try? context.save()
            conversation = new
        }
    }
}

// MARK: - Chat

struct InsightChatView: View {
    @Bindable var conversation: InsightConversation
    var initialMessage: String?

    @Environment(\.modelContext) private var context
    @Environment(StoreManager.self) private var store

    @State private var draft = ""
    @State private var streamingText = ""
    @State private var isStreaming = false
    @State private var errorMessage: String?
    @State private var streamTask: Task<Void, Never>?
    @State private var didSendInitial = false
    @State private var showCrisis = false
    @FocusState private var inputFocused: Bool

    private let service = InsightService()

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        intro

                        if conversation.flaggedCrisis {
                            crisisBanner
                        }

                        ForEach(conversation.messages) { message in
                            MessageView(message: message)
                                .id(message.id)
                        }

                        if isStreaming {
                            Group {
                                if streamingText.isEmpty {
                                    TypingIndicator()
                                } else {
                                    MessageView(message: InsightMessage(role: .assistant, text: streamingText))
                                }
                            }
                            .id("streaming")
                        }

                        if let errorMessage {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(errorMessage)
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.ink)
                                Button("Try again") { requestReply() }
                                    .font(.subheadline.weight(.semibold))
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.alertSoft, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
                            .id("error")
                        }

                        Color.clear.frame(height: 1).id("bottom")
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.vertical, 16)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: streamingText) { _, _ in proxy.scrollTo("bottom", anchor: .bottom) }
                .onChange(of: conversation.messages.count) { _, _ in
                    withAnimation(.smooth) { proxy.scrollTo("bottom", anchor: .bottom) }
                }
                .onAppear { proxy.scrollTo("bottom", anchor: .bottom) }
            }

            inputBar
        }
        .screenBackground()
        .navigationTitle(conversation.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showCrisis = true
                } label: {
                    Image(systemName: "phone")
                }
                .accessibilityLabel("Crisis resources")
            }
        }
        .sheet(isPresented: $showCrisis) { NavigationStack { CrisisResourcesView() } }
        .onAppear {
            if let initialMessage, !didSendInitial, conversation.messages.isEmpty {
                didSendInitial = true
                send(initialMessage)
            }
        }
        .onDisappear { streamTask?.cancel() }
    }

    private var intro: some View {
        HStack(alignment: .top, spacing: 12) {
            BuddyView(pose: .face, height: 40)
            Text("I'm Insight. I'll ask questions to help you look at things from a few angles. I'm an AI, not a therapist, and I can't help in an emergency.")
                .font(.subheadline)
                .foregroundStyle(Theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.bottom, 4)
    }

    private var crisisBanner: some View {
        Button {
            showCrisis = true
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text("It sounds like you might be going through something really painful.")
                    .font(.subheadline.weight(.semibold))
                Text("You deserve support from a real person right now. Call or text 988, or tap here for more options.")
                    .font(.subheadline)
                    .multilineTextAlignment(.leading)
            }
            .foregroundStyle(Theme.alert)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.alertSoft, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
        }
        .buttonStyle(.pressable)
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Write what's on your mind", text: $draft, axis: .vertical)
                .lineLimit(1...6)
                .focused($inputFocused)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.hairline))

            if isStreaming {
                Button {
                    streamTask?.cancel()
                } label: {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.onAccent)
                        .frame(width: 44, height: 44)
                        .background(Theme.ink, in: Circle())
                }
                .accessibilityLabel("Stop response")
            } else {
                Button {
                    send(draft)
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Theme.onAccent)
                        .frame(width: 44, height: 44)
                        .background(canSend ? Theme.accent : Theme.accent.opacity(0.35), in: Circle())
                }
                .disabled(!canSend)
                .accessibilityLabel("Send")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Theme.canvas)
    }

    private var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func send(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isStreaming else { return }

        if CrisisDetector.containsCrisisLanguage(trimmed) {
            conversation.flaggedCrisis = true
        }
        if conversation.messages.isEmpty && conversation.title == "New session" {
            conversation.title = String(trimmed.prefix(48))
        }

        var messages = conversation.messages
        messages.append(InsightMessage(role: .user, text: trimmed))
        conversation.messages = messages
        try? context.save()
        draft = ""
        requestReply()
    }

    private func requestReply(isRetry: Bool = false) {
        errorMessage = nil
        let credentials = InsightService.Credentials(store: store)
        guard !credentials.isEmpty else {
            errorMessage = InsightService.InsightError.subscriptionRequired.errorDescription
            return
        }

        isStreaming = true
        streamingText = ""
        let history = conversation.messages

        streamTask = Task {
            var received = ""
            do {
                for try await chunk in service.streamReply(to: history, credentials: credentials) {
                    received += chunk
                    streamingText = received
                }
            } catch let error as InsightService.InsightError where error == .subscriptionRequired && !isRetry {
                // The signed transaction may be stale after a renewal. Refresh once and retry.
                await store.refreshEntitlements()
                isStreaming = false
                if store.isSubscribed {
                    requestReply(isRetry: true)
                } else {
                    errorMessage = error.errorDescription
                }
                return
            } catch {
                errorMessage = (error as? LocalizedError)?.errorDescription ?? "Insight is unavailable right now. Please try again."
            }

            if !received.isEmpty {
                var messages = conversation.messages
                messages.append(InsightMessage(role: .assistant, text: received))
                conversation.messages = messages
                try? context.save()
            }
            streamingText = ""
            isStreaming = false
        }
    }
}

private struct MessageView: View {
    let message: InsightMessage

    var body: some View {
        switch message.role {
        case .user:
            HStack {
                Spacer(minLength: 48)
                Text(message.text)
                    .font(.body)
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .textSelection(.enabled)
            }
        case .assistant:
            Text(Self.render(message.text))
                .font(.body)
                .foregroundStyle(Theme.ink)
                .lineSpacing(3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
        }
    }

    private static func render(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }
}

private struct TypingIndicator: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animate = false

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<3) { index in
                Circle()
                    .fill(Theme.inkTertiary)
                    .frame(width: 8, height: 8)
                    .opacity(animate ? 1 : 0.3)
                    .animation(
                        reduceMotion ? nil : .easeInOut(duration: 0.6).repeatForever().delay(Double(index) * 0.2),
                        value: animate
                    )
            }
        }
        .padding(.vertical, 8)
        .onAppear { animate = true }
        .accessibilityLabel("Insight is writing")
    }
}

// MARK: - Paywall

/// Presents the paywall modally from anywhere a premium feature is tapped.
struct InsightPaywallSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(StoreManager.self) private var store

    var body: some View {
        NavigationStack {
            InsightPaywallView()
                .screenBackground()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Not now") { dismiss() }
                    }
                }
        }
        .onChange(of: store.isSubscribed) { _, subscribed in
            if subscribed { dismiss() }
        }
    }
}

struct InsightPaywallView: View {
    @Environment(StoreManager.self) private var store
    @State private var selectedPlanID: String?
    @State private var errorMessage: String?
    @State private var isRestoring = false
    @State private var pendingNotice = false

    private var selectedPlan: StoreManager.Plan? {
        store.plans.first { $0.id == selectedPlanID } ?? store.primaryPlan
    }

    private var priceText: String {
        guard let plan = selectedPlan else { return "$9.99/month" }
        return "\(plan.price)/\(plan.periodLabel)"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                HStack(alignment: .bottom, spacing: 8) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Go deeper with Insight")
                            .font(.rounded(.largeTitle, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("AI guidance and patterns on top of every free CBT tool.")
                            .font(.title3)
                            .foregroundStyle(Theme.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    BuddyView(pose: .headset, height: 132)
                }

                VStack(alignment: .leading, spacing: 18) {
                    benefit(symbol: "bubble.left.and.text.bubble.right", title: "Talk it through", detail: "An AI guide walks you through what's on your mind with CBT techniques, one question at a time.")
                    benefit(symbol: "text.page", title: "Weekly reflections", detail: "A kind, written look back at your moods, thoughts, and wins, with one idea for the week ahead.")
                    benefit(symbol: "chart.dots.scatter", title: "Mood patterns", detail: "Tag sleep, exercise, and more. See what lifts your mood, plus time-of-day trends and full history.")
                    benefit(symbol: "square.and.pencil", title: "Reflect on your records", detail: "Share a thought record with Insight and dig deeper together.")
                }
                .card()

                Text("Every CBT tool in Good Thoughts stays free, forever.")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.accent)

                if store.plans.count > 1 {
                    VStack(spacing: 10) {
                        ForEach(store.plans) { plan in
                            planRow(plan)
                        }
                    }
                }

                VStack(spacing: 12) {
                    Button {
                        Task { await purchase() }
                    } label: {
                        if store.isPurchasing {
                            ProgressView().tint(Theme.onAccent)
                        } else {
                            Text("Subscribe for \(priceText)")
                        }
                    }
                    .buttonStyle(.primary)
                    .disabled(selectedPlan == nil || store.isPurchasing)

                    if store.productLoadState == .loading && store.plans.isEmpty {
                        ProgressView()
                    }

                    if store.productLoadState == .failed {
                        Button("Couldn't reach the App Store. Try again") {
                            Task { await store.loadProducts() }
                        }
                        .font(.subheadline.weight(.semibold))
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.subheadline)
                            .foregroundStyle(Theme.alert)
                    }

                    if pendingNotice {
                        Text("Your purchase is waiting for approval. Insight will unlock once it's approved.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.inkSecondary)
                    }

                    Button {
                        Task { await restore() }
                    } label: {
                        if isRestoring { ProgressView() } else { Text("Restore purchases") }
                    }
                    .font(.subheadline.weight(.semibold))
                    .padding(.top, 4)
                }
                .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 10) {
                    Text("\(priceText). Payment is charged to your Apple ID. The subscription renews automatically unless canceled at least 24 hours before the end of the current period. Manage or cancel anytime in your App Store account settings.")
                    Text("Insight is not therapy, medical advice, or a crisis service, and AI can make mistakes. If you're in crisis, call or text 988.")
                    HStack(spacing: 16) {
                        Link("Terms of Use", destination: AppConfig.termsURL)
                        Link("Privacy Policy", destination: AppConfig.privacyPolicyURL)
                    }
                    .font(.footnote.weight(.semibold))
                    .padding(.top, 2)
                }
                .font(.footnote)
                .foregroundStyle(Theme.inkSecondary)
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.vertical, 12)
            .padding(.bottom, 24)
        }
        .navigationTitle("Insight")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if store.plans.isEmpty { await store.loadProducts() }
        }
    }

    private func planRow(_ plan: StoreManager.Plan) -> some View {
        let isSelected = plan.id == selectedPlan?.id
        return Button {
            selectedPlanID = plan.id
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plan.isAnnual ? "Yearly" : "Monthly")
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                    if let monthly = plan.monthlyEquivalent {
                        Text(monthly)
                            .font(.caption)
                            .foregroundStyle(Theme.inkSecondary)
                    }
                }
                Spacer()
                Text("\(plan.price)/\(plan.periodLabel)")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Theme.accent : Theme.inkTertiary)
            }
            .padding(16)
            .background(isSelected ? Theme.accentSoft : Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(isSelected ? Theme.accent.opacity(0.5) : Theme.hairline))
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func benefit(symbol: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            IconBadge(systemName: symbol, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func purchase() async {
        guard let plan = selectedPlan else { return }
        errorMessage = nil
        pendingNotice = false
        do {
            switch try await store.purchase(plan) {
            case .pending: pendingNotice = true
            case .success, .cancelled: break
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func restore() async {
        errorMessage = nil
        isRestoring = true
        defer { isRestoring = false }
        do {
            try await store.restore()
            if !store.isSubscribed {
                errorMessage = "No active Insight subscription was found for this Apple ID."
            }
        } catch {
            errorMessage = "Restore didn't complete. Please try again."
        }
    }
}
