import Foundation
import SwiftData

@Model
final class Profile {
    var name: String = ""
    /// Monthly spending budget, in cents.
    var monthlyBudget: Int = 0
    var createdAt: Date = Date()
    /// The highest level the user has already been congratulated on.
    var celebratedLevel: Int = 1
    /// Comma-separated ids of badges the user has already been congratulated on.
    var celebratedBadges: String = ""

    init(name: String, monthlyBudget: Int) {
        self.name = name
        self.monthlyBudget = monthlyBudget
        self.createdAt = Date()
    }
}

@Model
final class BudgetCategory {
    var name: String = ""
    var emoji: String = "💸"
    var colorIndex: Int = 0
    /// Monthly limit in cents; 0 means no limit.
    var monthlyLimit: Int = 0
    var createdAt: Date = Date()
    // Optional because iCloud sync (CloudKit) needs every relationship to be optional.
    @Relationship(deleteRule: .nullify, inverse: \Expense.category)
    var expenses: [Expense]? = []

    init(name: String, emoji: String, colorIndex: Int, monthlyLimit: Int) {
        self.name = name
        self.emoji = emoji
        self.colorIndex = colorIndex
        self.monthlyLimit = monthlyLimit
        self.createdAt = Date()
    }
}

@Model
final class Expense {
    /// Amount in cents.
    var amount: Int = 0
    var note: String = ""
    var date: Date = Date()
    var category: BudgetCategory?
    /// Logged from a scanned receipt.
    var scanned: Bool = false
    /// Where an imported receipt came from ("PDF", "Email", "Screenshot", "Spreadsheet"); empty when typed or scanned.
    var source: String = ""

    init(amount: Int, note: String, date: Date) {
        self.amount = amount
        self.note = note
        self.date = date
    }
}

@Model
final class SavingsGoal {
    var name: String = ""
    var emoji: String = "🎯"
    var colorIndex: Int = 0
    /// Target in cents.
    var target: Int = 0
    var createdAt: Date = Date()
    @Relationship(deleteRule: .cascade, inverse: \Deposit.goal)
    var deposits: [Deposit]? = []

    init(name: String, emoji: String, colorIndex: Int, target: Int) {
        self.name = name
        self.emoji = emoji
        self.colorIndex = colorIndex
        self.target = target
        self.createdAt = Date()
    }

    var saved: Int { (deposits ?? []).reduce(0) { $0 + $1.amount } }
    var progress: Double { target > 0 ? min(1, Double(saved) / Double(target)) : 0 }
    var isComplete: Bool { target > 0 && saved >= target }
}

@Model
final class Deposit {
    var amount: Int = 0
    var date: Date = Date()
    var goal: SavingsGoal?

    init(amount: Int, date: Date) {
        self.amount = amount
        self.date = date
    }
}

/// A day the user claimed as a no-spend day.
@Model
final class NoSpendDay {
    var day: Date = Date()

    init(day: Date) {
        self.day = day
    }
}
