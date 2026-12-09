import Foundation

struct Badge: Identifiable, Equatable {
    let id: String
    let emoji: String
    let title: String
    let detail: String
    let progress: Double
    var unlocked: Bool { progress >= 1 }
}

struct GameState {
    var xp: Int
    var level: Int
    var title: String
    var levelStartXP: Int
    var nextLevelXP: Int
    var streak: Int
    var bestStreak: Int
    var activeToday: Bool
    var spendsLogged: Int
    var zenDays: Int
    var onTrackDays: Int
    var jarsFilled: Int
    var badges: [Badge]

    var levelProgress: Double {
        Double(xp - levelStartXP) / Double(max(1, nextLevelXP - levelStartXP))
    }
    var unlockedKey: String { badges.filter(\.unlocked).map(\.id).joined(separator: ",") }
    var nextBadge: Badge? { badges.filter { !$0.unlocked }.max { $0.progress < $1.progress } }
}

enum GameEngine {
    static let xpPerSpend = 10
    static let xpPerDeposit = 15
    static let xpPerZenDay = 20
    static let xpPerOnTrackDay = 30
    static let xpPerJarFilled = 200
    static let xpPerBadge = 50

    static let titles = [
        "Little Egg", "Fluffy Fledgling", "Chirpy Chick", "Seed Saver", "Budget Birdie",
        "Nest Builder", "High Flyer", "Feather Fortune", "Golden Budgie", "Legend of the Flock",
    ]

    /// Total XP needed to reach a level: 0, 100, 250, 450, 700, ...
    static func threshold(_ level: Int) -> Int { 25 * (level - 1) * (level + 2) }

    static func levelFor(_ xp: Int) -> Int {
        var level = 1
        while threshold(level + 1) <= xp { level += 1 }
        return level
    }

    static func title(for level: Int) -> String { titles[min(max(level, 1), titles.count) - 1] }

    static func compute(profile: Profile, expenses: [Expense], categories: [BudgetCategory], goals: [SavingsGoal],
                        deposits: [Deposit], noSpend: [NoSpendDay], now: Date = .now,
                        calendar cal: Calendar = .current) -> GameState {
        let today = cal.startOfDay(for: now)

        var spendDays: [Date: Int] = [:]
        for e in expenses { spendDays[cal.startOfDay(for: e.date), default: 0] += 1 }
        var depositDays: [Date: Int] = [:]
        for d in deposits { depositDays[cal.startOfDay(for: d.date), default: 0] += 1 }
        let zenDays = Set(noSpend.map { cal.startOfDay(for: $0.day) }).filter { spendDays[$0] == nil }
        let active = Set(spendDays.keys).union(depositDays.keys).union(zenDays)

        var xp = 0
        // Logging counts, but only the first few a day, so tapping in tiny spends doesn't farm XP.
        xp += spendDays.values.reduce(0) { $0 + min($1, 5) * xpPerSpend }
        xp += depositDays.values.reduce(0) { $0 + min($1, 3) * xpPerDeposit }
        xp += zenDays.count * xpPerZenDay

        // A finished day you were active on, where the month so far stayed at or under pace.
        let sorted = expenses.sorted { $0.date < $1.date }
        var onTrack = 0
        for day in active where day < today {
            guard let month = cal.dateInterval(of: .month, for: day),
                  let end = cal.date(byAdding: .day, value: 1, to: day) else { continue }
            var spent = 0
            for e in sorted {
                if e.date >= end { break }
                if e.date >= month.start { spent += e.amount }
            }
            let daysInMonth = cal.range(of: .day, in: .month, for: day)?.count ?? 30
            let dayOfMonth = cal.component(.day, from: day)
            if spent * daysInMonth <= profile.monthlyBudget * dayOfMonth { onTrack += 1 }
        }
        xp += onTrack * xpPerOnTrackDay

        let jarsFilled = goals.filter(\.isComplete).count
        xp += jarsFilled * xpPerJarFilled

        // Streaks: consecutive active days, counting today once you've done something.
        var streak = 0
        var cursor = active.contains(today) ? today : (cal.date(byAdding: .day, value: -1, to: today) ?? today)
        while active.contains(cursor) {
            streak += 1
            guard let previous = cal.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        var best = 0
        var run = 0
        var last: Date?
        for day in active.sorted() {
            if let last, let next = cal.date(byAdding: .day, value: 1, to: last), cal.isDate(next, inSameDayAs: day) {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
            last = day
        }

        // Whole months, before this one, that you were active in and finished at or under budget.
        let thisMonth = cal.dateInterval(of: .month, for: now)?.start ?? today
        let firstMonth = cal.dateInterval(of: .month, for: profile.createdAt)?.start ?? .distantPast
        var monthSpend: [Date: Int] = [:]
        for e in expenses {
            if let m = cal.dateInterval(of: .month, for: e.date)?.start { monthSpend[m, default: 0] += e.amount }
        }
        var activeMonths = Set<Date>()
        for d in active {
            if let m = cal.dateInterval(of: .month, for: d)?.start { activeMonths.insert(m) }
        }
        let underMonths = activeMonths.filter {
            $0 < thisMonth && $0 >= firstMonth && (monthSpend[$0] ?? 0) <= profile.monthlyBudget
        }.count

        var badges: [Badge] = []
        func add(_ id: String, _ emoji: String, _ title: String, _ detail: String, _ value: Int, _ goal: Int) {
            badges.append(Badge(id: id, emoji: emoji, title: title, detail: detail,
                                progress: min(1, Double(value) / Double(goal))))
        }
        add("first_log", "🐣", "First Chirp", "Log your first spend", expenses.count, 1)
        add("envelopes5", "🪺", "Nest Maker", "Have 5 envelopes", categories.count, 5)
        add("zen1", "🌙", "Quiet Perch", "Claim a no-spend day", zenDays.count, 1)
        add("jar1", "🌻", "Seed Stash", "Put money in a jar", deposits.count, 1)
        add("scan1", "🧾", "Sharp Eyes", "Scan a receipt", expenses.filter(\.scanned).count, 1)
        add("streak3", "🔥", "Warming Up", "Keep a 3-day streak", best, 3)
        add("streak7", "🎶", "Week of Song", "Keep a 7-day streak", best, 7)
        add("ontrack7", "🎯", "On Target", "7 on-track days", onTrack, 7)
        add("zen5", "🌿", "Chill Bird", "5 no-spend days", zenDays.count, 5)
        add("goal1", "🏆", "Goal Getter", "Fill a jar to the top", jarsFilled, 1)
        add("month1", "💎", "Under Budget", "Finish a month under budget", underMonths, 1)
        add("logs50", "🪶", "Fifty Feathers", "Log 50 spends", expenses.count, 50)
        add("streak30", "👑", "Flock Leader", "Keep a 30-day streak", best, 30)
        xp += badges.filter(\.unlocked).count * xpPerBadge

        let level = levelFor(xp)
        add("level5", "🕊️", "Taking Flight", "Reach level 5", level, 5)
        add("level10", "🌈", "Budget Legend", "Reach level 10", level, 10)

        return GameState(xp: xp, level: level, title: title(for: level),
                         levelStartXP: threshold(level), nextLevelXP: threshold(level + 1),
                         streak: streak, bestStreak: best, activeToday: active.contains(today),
                         spendsLogged: expenses.count, zenDays: zenDays.count, onTrackDays: onTrack,
                         jarsFilled: jarsFilled, badges: badges)
    }
}
