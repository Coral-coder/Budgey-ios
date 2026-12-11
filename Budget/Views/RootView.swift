import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Profile.createdAt) private var profiles: [Profile]
    private let sync = SyncCenter.shared

    var body: some View {
        Group {
            if let profile = profiles.first {
                MainTabView(profile: profile)
                    .transition(.opacity)
            } else if !sync.firstImportDone && !AppFlags.uiTesting {
                // A new iPhone or Mac: give iCloud a moment to bring the budget down before
                // offering to start a new one.
                CheckingICloudView()
                    .transition(.opacity)
            } else {
                OnboardingView()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: profiles.isEmpty)
        .animation(.easeInOut(duration: 0.35), value: sync.firstImportDone)
        .onChange(of: profiles.count) { _, count in
            // Two devices that each started a budget before they synced: keep the first one.
            guard count > 1 else { return }
            for extra in profiles.dropFirst() { context.delete(extra) }
            // Their starter envelopes doubled up too: fold each copy into the first one.
            if let all = try? context.fetch(FetchDescriptor<BudgetCategory>(sortBy: [SortDescriptor(\.createdAt)])) {
                var keep: [String: BudgetCategory] = [:]
                for category in all {
                    let key = category.name.lowercased()
                    if let first = keep[key] {
                        for expense in category.expenses ?? [] { expense.category = first }
                        context.delete(category)
                    } else {
                        keep[key] = category
                    }
                }
            }
            try? context.save()
        }
    }
}

struct CheckingICloudView: View {
    private let sync = SyncCenter.shared

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            BudgeyView(mood: .excited, size: 130)
            Text("Looking for your budget in iCloud…")
                .font(.system(size: 22, weight: .heavy, design: .rounded))
                .multilineTextAlignment(.center)
            ProgressView()
            Spacer()
            Button("Start a new budget instead") { sync.firstImportDone = true }
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .padding(.bottom, 30)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
    }
}

struct MainTabView: View {
    @Bindable var profile: Profile
    @Query(sort: \Expense.date, order: .reverse) private var expenses: [Expense]
    @Query(sort: \BudgetCategory.createdAt) private var categories: [BudgetCategory]
    @Query(sort: \SavingsGoal.createdAt) private var goals: [SavingsGoal]
    @Query private var deposits: [Deposit]
    @Query private var noSpendDays: [NoSpendDay]

    @State private var celebration: Celebration?
    @State private var tab = 0
    @State private var router = AppRouter.shared
    @State private var importBatch: ImportBatch?
    @State private var dropTargeted = false

    private var game: GameState {
        GameEngine.compute(profile: profile, expenses: expenses, categories: categories, goals: goals,
                           deposits: deposits, noSpend: noSpendDays)
    }

    var body: some View {
        let game = self.game
        TabView(selection: $tab) {
            HomeView(profile: profile, game: game, expenses: expenses, categories: categories, noSpendDays: noSpendDays)
                .tabItem { Label("Home", systemImage: "house.fill") }
                .tag(0)
            ActivityView(expenses: expenses, categories: categories, budget: profile.monthlyBudget)
                .tabItem { Label("Activity", systemImage: "list.bullet.rectangle.fill") }
                .tag(1)
            GoalsView(goals: goals)
                .tabItem { Label("Jars", systemImage: "heart.circle.fill") }
                .tag(2)
            TrophiesView(game: game)
                .tabItem { Label("Trophies", systemImage: "trophy.fill") }
                .tag(3)
        }
        .overlay {
            if let celebration {
                CelebrationView(celebration: celebration) {
                    withAnimation(.easeOut(duration: 0.2)) { self.celebration = nil }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { checkCelebrations() }
                }
                .transition(.opacity)
                .zIndex(10)
            }
        }
        .overlay {
            if dropTargeted {
                DropHint().transition(.opacity).allowsHitTesting(false)
            }
        }
        .onDrop(of: ReceiptImporter.contentTypes + [.fileURL], isTargeted: $dropTargeted) { providers in
            importBatch = ImportBatch(urls: [], providers: providers)
            return true
        }
        .fileImporter(isPresented: $router.showImportPicker, allowedContentTypes: ReceiptImporter.contentTypes,
                      allowsMultipleSelection: true) { result in
            if case .success(let urls) = result, !urls.isEmpty { importBatch = ImportBatch(urls: urls) }
        }
        .sheet(item: $importBatch) { batch in
            ImportReviewView(urls: batch.urls, providers: batch.providers)
        }
        .sheet(isPresented: $router.showExport) { ExportView() }
        .onChange(of: router.pendingImports, initial: true) { _, urls in
            guard !urls.isEmpty, importBatch == nil else { return }
            router.pendingImports = []
            importBatch = ImportBatch(urls: urls)
        }
        .onChange(of: importBatch == nil) { _, closed in
            if closed, !router.pendingImports.isEmpty {
                let urls = router.pendingImports
                router.pendingImports = []
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { importBatch = ImportBatch(urls: urls) }
            }
        }
        .onChange(of: "\(game.level)|\(game.unlockedKey)") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { checkCelebrations() }
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { checkCelebrations() }
        }
    }

    private func checkCelebrations() {
        guard celebration == nil else { return }
        let game = self.game
        if game.level > profile.celebratedLevel {
            profile.celebratedLevel = game.level
            withAnimation {
                celebration = Celebration(emoji: "⭐️", title: "Level \(game.level)!",
                                          subtitle: "You're now a \(game.title). Budgey is doing a happy dance!",
                                          isLevelUp: true)
            }
            return
        }
        var seen = Set(profile.celebratedBadges.split(separator: ",").map(String.init))
        if let badge = game.badges.first(where: { $0.unlocked && !seen.contains($0.id) }) {
            seen.insert(badge.id)
            profile.celebratedBadges = seen.sorted().joined(separator: ",")
            let bonus = badge.id.hasPrefix("level") ? "" : " +\(GameEngine.xpPerBadge) XP"
            withAnimation {
                celebration = Celebration(emoji: badge.emoji, title: badge.title,
                                          subtitle: "Badge unlocked: \(badge.detail).\(bonus)", isLevelUp: false)
            }
        }
    }
}

struct ImportBatch: Identifiable {
    let id = UUID()
    var urls: [URL]
    var providers: [NSItemProvider] = []
}

private struct DropHint: View {
    var body: some View {
        ZStack {
            Theme.pink.opacity(0.18).ignoresSafeArea()
            VStack(spacing: 12) {
                BudgeyView(mood: .excited, size: 110)
                Text("Drop receipts here")
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                Text("PDFs, emails, screenshots or a bank's CSV")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.6))
            }
            .padding(30)
            .background(RoundedRectangle(cornerRadius: 30, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous)
                .strokeBorder(Theme.pink, style: StrokeStyle(lineWidth: 3, dash: [10, 8])))
        }
    }
}
