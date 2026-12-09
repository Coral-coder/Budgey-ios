import SwiftUI
import SwiftData

struct RootView: View {
    @Query private var profiles: [Profile]

    var body: some View {
        Group {
            if let profile = profiles.first {
                MainTabView(profile: profile)
                    .transition(.opacity)
            } else {
                OnboardingView()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: profiles.isEmpty)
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
