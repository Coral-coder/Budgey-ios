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

/// A way the user gets paid: an hourly job, a salary, a set paycheck or other monthly money.
@Model
final class IncomeSource {
    var name: String = ""
    var emoji: String = "💼"
    var colorIndex: Int = 0
    /// A PayKind raw value.
    var kindRaw: String = PayKind.hourly.rawValue
    /// In cents: the hourly rate, the yearly salary, one paycheck, or one month, by kind.
    var amount: Int = 0
    /// Only for hourly pay.
    var hoursPerWeek: Double = 40
    /// A PayFrequency raw value: how often the paychecks come.
    var frequencyRaw: String = PayFrequency.biweekly.rawValue
    var createdAt: Date = Date()
    @Relationship(deleteRule: .nullify, inverse: \Income.source)
    var incomes: [Income]? = []

    init(name: String, emoji: String, colorIndex: Int, kind: PayKind, amount: Int,
         hoursPerWeek: Double, frequency: PayFrequency) {
        self.name = name
        self.emoji = emoji
        self.colorIndex = colorIndex
        self.kindRaw = kind.rawValue
        self.amount = amount
        self.hoursPerWeek = hoursPerWeek
        self.frequencyRaw = frequency.rawValue
        self.createdAt = Date()
    }

    var kind: PayKind {
        get { PayKind(rawValue: kindRaw) ?? .hourly }
        set { kindRaw = newValue.rawValue }
    }

    var frequency: PayFrequency {
        get { PayFrequency(rawValue: frequencyRaw) ?? .biweekly }
        set { frequencyRaw = newValue.rawValue }
    }

    /// Pay for a whole year, in cents, before taxes for hourly and salary.
    var yearly: Int { kind.yearly(amount: amount, hoursPerWeek: hoursPerWeek, frequency: frequency) }
    /// An average month, in cents.
    var monthly: Int { yearly / 12 }
    /// One paycheck, in cents.
    var perPaycheck: Int { kind == .monthly ? amount : yearly / frequency.perYear }
}

/// Money that came in: a paycheck, a gift, a refund, a side job.
@Model
final class Income {
    /// Amount in cents.
    var amount: Int = 0
    var note: String = ""
    var date: Date = Date()
    var source: IncomeSource?

    init(amount: Int, note: String, date: Date) {
        self.amount = amount
        self.note = note
        self.date = date
    }
}

enum PayKind: String, CaseIterable, Identifiable {
    case hourly, salary, paycheck, monthly
    var id: String { rawValue }

    var label: String {
        switch self {
        case .hourly: return "Hourly"
        case .salary: return "Salary"
        case .paycheck: return "Paycheck"
        case .monthly: return "Monthly"
        }
    }

    /// What the amount field asks for.
    var amountLabel: String {
        switch self {
        case .hourly: return "Pay per hour"
        case .salary: return "Salary per year"
        case .paycheck: return "Each paycheck"
        case .monthly: return "Each month"
        }
    }

    var usesFrequency: Bool { self != .monthly }

    func yearly(amount: Int, hoursPerWeek: Double, frequency: PayFrequency) -> Int {
        switch self {
        case .hourly: return Int((Double(amount) * hoursPerWeek * 52).rounded())
        case .salary: return amount
        case .paycheck: return amount * frequency.perYear
        case .monthly: return amount * 12
        }
    }
}

enum PayFrequency: String, CaseIterable, Identifiable {
    case weekly, biweekly, semimonthly, monthly
    var id: String { rawValue }

    var label: String {
        switch self {
        case .weekly: return "Weekly"
        case .biweekly: return "Every 2 weeks"
        case .semimonthly: return "Twice a month"
        case .monthly: return "Monthly"
        }
    }

    var perYear: Int {
        switch self {
        case .weekly: return 52
        case .biweekly: return 26
        case .semimonthly: return 24
        case .monthly: return 12
        }
    }
}
