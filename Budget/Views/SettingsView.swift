import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Bindable var profile: Profile
    @State private var budgetText = ""
    @State private var confirmReset = false
    private let sync = SyncCenter.shared

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("You") {
                    TextField("Your name", text: $profile.name)
                }
                Section {
                    TextField("Monthly budget", text: $budgetText)
                        .keyboardType(.decimalPad)
                } header: {
                    Text("Monthly budget")
                } footer: {
                    Text("Budgey uses this to work out what's safe to spend each day.")
                }
                Section {
                    HStack(spacing: 12) {
                        Image(systemName: syncIcon)
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(sync.isHealthy ? Theme.mint : Theme.peach)
                            .frame(width: 30)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("iCloud sync")
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                            Text(sync.summary)
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundStyle(Theme.ink.opacity(0.6))
                                .accessibilityIdentifier("settings.syncStatus")
                        }
                    }
                } header: {
                    Text("Sync")
                } footer: {
                    Text("Your iPhone and Mac share one budget through your own iCloud when they're signed in to the same Apple Account.")
                }
                Section("Receipts and spreadsheets") {
                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { AppRouter.shared.showImportPicker = true }
                    } label: {
                        Label("Import receipts (PDF, email, screenshots, CSV)", systemImage: "tray.and.arrow.down")
                    }
                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { AppRouter.shared.showExport = true }
                    } label: {
                        Label("Export to Numbers or Excel", systemImage: "tablecells")
                    }
                    .accessibilityIdentifier("settings.export")
                }
                Section("About") {
                    LabeledContent("Version", value: version)
                    Text(sync.mode == .on
                         ? "Your budget lives on your devices and in your own iCloud. No bank logins, no tracking. Receipts are read on the device."
                         : "Everything you enter stays on this device. No bank logins, no tracking. Receipts are read on the device.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section {
                    Button("Start fresh", role: .destructive) { confirmReset = true }
                } footer: {
                    Text(sync.mode == .on
                         ? "Deletes every spend, envelope, jar and badge on every device that shares this budget, and takes you back to the start."
                         : "Deletes every spend, envelope, jar and badge, and takes you back to the start.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        let cents = Money.parse(budgetText)
                        if cents > 0 { profile.monthlyBudget = cents }
                        try? context.save()
                        dismiss()
                    }
                }
            }
            .onAppear { budgetText = Money.plain(profile.monthlyBudget) }
            .task { await sync.refreshAccount() }
            .confirmationDialog("Start fresh?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Delete everything", role: .destructive) {
                    dismiss()
                    let context = self.context
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        Self.wipe(Expense.self, in: context)
                        Self.wipe(Deposit.self, in: context)
                        Self.wipe(SavingsGoal.self, in: context)
                        Self.wipe(BudgetCategory.self, in: context)
                        Self.wipe(NoSpendDay.self, in: context)
                        Self.wipe(Profile.self, in: context)
                        try? context.save()
                    }
                }
            } message: {
                Text("This can't be undone.")
            }
        }
    }

    private var syncIcon: String {
        switch sync.mode {
        case .off: return "icloud.slash"
        case .failed: return "exclamationmark.icloud"
        case .on: return sync.isHealthy ? (sync.busy ? "arrow.triangle.2.circlepath.icloud" : "checkmark.icloud") : "exclamationmark.icloud"
        }
    }

    private static func wipe<T: PersistentModel>(_ type: T.Type, in context: ModelContext) {
        if let all = try? context.fetch(FetchDescriptor<T>()) {
            for item in all { context.delete(item) }
        }
    }
}
