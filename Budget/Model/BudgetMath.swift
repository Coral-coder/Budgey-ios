import Foundation

struct MonthSnapshot {
    var budget: Int
    var spent: Int
    var spentToday: Int
    var allowanceToday: Int
    var daysLeft: Int
    var daysInMonth: Int
    var dayOfMonth: Int

    var remaining: Int { budget - spent }
    var leftToday: Int { allowanceToday - spentToday }
    var progress: Double { budget > 0 ? Double(spent) / Double(budget) : 0 }
    var expectedProgress: Double { Double(dayOfMonth) / Double(max(daysInMonth, 1)) }
    var isOver: Bool { budget > 0 && spent > budget }
}

enum BudgetMath {
    static func snapshot(budget: Int, expenses: [Expense], now: Date = .now, calendar cal: Calendar = .current) -> MonthSnapshot {
        let today = cal.startOfDay(for: now)
        let monthStart = cal.dateInterval(of: .month, for: now)?.start ?? today
        let tomorrow = cal.date(byAdding: .day, value: 1, to: today) ?? now
        var spent = 0
        var spentToday = 0
        for e in expenses where e.date >= monthStart && e.date < tomorrow {
            spent += e.amount
            if e.date >= today { spentToday += e.amount }
        }
        let daysInMonth = cal.range(of: .day, in: .month, for: now)?.count ?? 30
        let day = cal.component(.day, from: now)
        let daysLeft = max(1, daysInMonth - day + 1)
        let spentBefore = spent - spentToday
        let allowance = max(0, budget - spentBefore) / daysLeft
        return MonthSnapshot(budget: budget, spent: spent, spentToday: spentToday, allowanceToday: allowance,
                             daysLeft: daysLeft, daysInMonth: daysInMonth, dayOfMonth: day)
    }

    static func spentThisMonth(_ category: BudgetCategory, expenses: [Expense], now: Date = .now, calendar cal: Calendar = .current) -> Int {
        guard let month = cal.dateInterval(of: .month, for: now) else { return 0 }
        return expenses.reduce(0) { total, e in
            (e.category == category && month.contains(e.date)) ? total + e.amount : total
        }
    }

    static func mood(for s: MonthSnapshot, activeToday: Bool) -> Mood {
        if s.isOver { return .sad }
        if s.leftToday < 0 { return .worried }
        if !activeToday { return .sleepy }
        if s.progress <= s.expectedProgress { return .proud }
        return .happy
    }
}
