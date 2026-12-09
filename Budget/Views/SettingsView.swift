import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Bindable var profile: Profile
    @State private var budgetText = ""
    @State private var confirmReset = false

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
                Section("About") {
                    LabeledContent("Version", value: version)
                    Text("Everything you enter stays on this iPhone. No accounts, no bank logins, no tracking.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section {
                    Button("Start fresh", role: .destructive) { confirmReset = true }
                } footer: {
                    Text("Deletes every spend, envelope, jar and badge, and takes you back to the start.")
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

    private static func wipe<T: PersistentModel>(_ type: T.Type, in context: ModelContext) {
        if let all = try? context.fetch(FetchDescriptor<T>()) {
            for item in all { context.delete(item) }
        }
    }
}
