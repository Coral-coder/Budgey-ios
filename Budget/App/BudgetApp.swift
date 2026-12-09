import SwiftUI
import SwiftData

enum AppFlags {
    /// Set by the screenshot UI tests: start from an empty, in-memory store and hold animations still.
    static let uiTesting = ProcessInfo.processInfo.arguments.contains("-uitest-fresh")
}

@main
struct BudgetApp: App {
    let container: ModelContainer

    init() {
        let schema = Schema([
            Profile.self, BudgetCategory.self, Expense.self,
            SavingsGoal.self, Deposit.self, NoSpendDay.self,
        ])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: AppFlags.uiTesting)
        do {
            container = try ModelContainer(for: schema, configurations: [config])
        } catch {
            fatalError("Couldn't open the Budget store: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .fontDesign(.rounded)
                .foregroundStyle(Theme.ink)
                .tint(Theme.pink)
                .preferredColorScheme(.light)
        }
        .modelContainer(container)
    }
}
