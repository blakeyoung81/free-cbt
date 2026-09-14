import StoreKit
import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(StoreManager.self) private var store
    @Environment(AppLockManager.self) private var lock

    @AppStorage(StorageKeys.reminderEnabled) private var reminderEnabled = false
    @AppStorage(StorageKeys.reminderTime) private var reminderTimeInterval: Double = Self.defaultReminderTime

    @State private var lockToggle = false
    @State private var exportURL: URL?
    @State private var exportError: String?
    @State private var confirmDelete = false
    @State private var showManageSubscription = false
    @State private var showCrisis = false
    @State private var notificationsDenied = false

    private static var defaultReminderTime: Double {
        Calendar.current.date(bySettingHour: 20, minute: 0, second: 0, of: .now)?.timeIntervalSinceReferenceDate ?? 0
    }

    private var reminderTime: Binding<Date> {
        Binding(
            get: { Date(timeIntervalSinceReferenceDate: reminderTimeInterval) },
            set: { reminderTimeInterval = $0.timeIntervalSinceReferenceDate }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Lock with \(lock.biometryName)", isOn: $lockToggle)
                        .disabled(!lock.isAvailable)
                        .onChange(of: lockToggle) { _, newValue in
                            guard newValue != lock.isEnabled else { return }
                            Task {
                                let changed = await lock.setEnabled(newValue)
                                if !changed { lockToggle = lock.isEnabled }
                            }
                        }
                } header: {
                    Text("Privacy")
                } footer: {
                    Text(lock.isAvailable
                         ? "Your journal is stored only on this iPhone. App Lock hides it when you leave the app."
                         : "Set a device passcode to use App Lock. Your journal is stored only on this iPhone.")
                }

                Section {
                    Toggle("Daily check-in reminder", isOn: $reminderEnabled)
                        .onChange(of: reminderEnabled) { _, enabled in
                            Task { await updateReminder(enabled: enabled) }
                        }
                    if reminderEnabled {
                        DatePicker("Time", selection: reminderTime, displayedComponents: .hourAndMinute)
                            .onChange(of: reminderTimeInterval) { _, _ in
                                Task { await updateReminder(enabled: true) }
                            }
                    }
                } header: {
                    Text("Reminders")
                } footer: {
                    if notificationsDenied {
                        Text("Notifications are turned off for Good Thoughts. You can enable them in the Settings app.")
                    }
                }

                Section {
                    ForEach(NudgeKind.allCases) { kind in
                        NudgeSettingsRow(kind: kind)
                    }
                } header: {
                    Text("Nudges from Buddy")
                } footer: {
                    Text("One gentle notification a day for each nudge you turn on.")
                }

                Section("Insight subscription") {
                    if store.isSubscribed {
                        LabeledContent("Status", value: "Active")
                        if let renewal = store.renewalDate {
                            LabeledContent("Renews or ends", value: renewal.formatted(date: .abbreviated, time: .omitted))
                        }
                        Button("Manage subscription") { showManageSubscription = true }
                    } else {
                        LabeledContent("Status", value: "Not subscribed")
                    }
                    Button("Restore purchases") {
                        Task { try? await store.restore() }
                    }
                }

                Section {
                    Button("Export my data") { export() }
                    if let exportURL {
                        ShareLink(item: exportURL) {
                            Label("Share export file", systemImage: "square.and.arrow.up")
                        }
                    }
                    if let exportError {
                        Text(exportError).foregroundStyle(Theme.alert)
                    }
                    Button("Delete all data", role: .destructive) { confirmDelete = true }
                } header: {
                    Text("Your data")
                } footer: {
                    Text("Export creates a JSON file of everything you've written. Deleting cannot be undone.")
                }

                Section("Support") {
                    Button("Crisis resources") { showCrisis = true }
                    Link("Privacy Policy", destination: AppConfig.privacyPolicyURL)
                    Link("Terms of Use", destination: AppConfig.termsURL)
                    Link("Contact support", destination: AppConfig.supportURL)
                }

                Section {
                    Text("Good Thoughts is a self-help tool based on cognitive behavioral therapy principles. It does not provide medical advice, diagnosis, or treatment, and is not a substitute for a licensed mental health professional.")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSecondary)
                    LabeledContent("Version", value: Bundle.main.appVersion)
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .manageSubscriptionsSheet(isPresented: $showManageSubscription)
            .sheet(isPresented: $showCrisis) { NavigationStack { CrisisResourcesView() } }
            .confirmationDialog(
                "Delete all data?",
                isPresented: $confirmDelete,
                titleVisibility: .visible
            ) {
                Button("Delete everything", role: .destructive) {
                    try? DataExporter.deleteEverything(context: context)
                    exportURL = nil
                }
            } message: {
                Text("This permanently removes all moods, thought records, activities, and Insight sessions from this iPhone.")
            }
            .onAppear { lockToggle = lock.isEnabled }
        }
    }

    private func export() {
        do {
            exportURL = try DataExporter.makeExportFile(context: context)
            exportError = nil
        } catch {
            exportError = "Export failed. Please try again."
        }
    }

    private func updateReminder(enabled: Bool) async {
        guard enabled else {
            ReminderScheduler.cancel()
            notificationsDenied = false
            return
        }
        if await ReminderScheduler.requestAuthorization() {
            notificationsDenied = false
            await ReminderScheduler.schedule(at: reminderTime.wrappedValue)
        } else {
            notificationsDenied = true
            reminderEnabled = false
        }
    }
}

struct NudgeSettingsRow: View {
    let kind: NudgeKind

    @State private var enabled = false
    @State private var time = Date.now
    @State private var loaded = false
    @State private var denied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $enabled) {
                Label(kind.title, systemImage: kind.symbol)
            }
            .onChange(of: enabled) { _, isOn in
                guard loaded else { return }
                Task {
                    if isOn {
                        denied = !(await NudgeScheduler.enable(kind))
                        if denied { enabled = false }
                    } else {
                        await NudgeScheduler.disable(kind)
                    }
                }
            }

            Text(kind.settingsDescription)
                .font(.footnote)
                .foregroundStyle(Theme.inkSecondary)

            if enabled {
                DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                    .onChange(of: time) { _, newTime in
                        guard loaded else { return }
                        NudgeScheduler.setTime(newTime, for: kind)
                        Task { await NudgeScheduler.reschedule(kind) }
                    }
            }

            if denied {
                Text("Notifications are turned off for Good Thoughts. You can enable them in the Settings app.")
                    .font(.footnote)
                    .foregroundStyle(Theme.alert)
            }
        }
        .onAppear {
            enabled = NudgeScheduler.isEnabled(kind)
            time = NudgeScheduler.time(for: kind)
            DispatchQueue.main.async { loaded = true }
        }
    }
}

private extension Bundle {
    var appVersion: String {
        let version = infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
}
