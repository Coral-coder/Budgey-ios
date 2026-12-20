import SwiftUI
import SwiftData

private struct DayGroup: Identifiable {
    let day: Date
    let items: [Expense]
    let incomes: [Income]
    var id: Date { day }
    var total: Int { items.reduce(0) { $0 + $1.amount } }
    var moneyIn: Int { incomes.reduce(0) { $0 + $1.amount } }
}

struct ActivityView: View {
    @Environment(\.modelContext) private var context
    let expenses: [Expense]
    let categories: [BudgetCategory]
    let budget: Int
    @State private var editingSpend: Expense?
    @State private var editingIncome: Income?
    @Query(sort: \Income.date, order: .reverse) private var incomes: [Income]

    private var groups: [DayGroup] {
        let cal = Calendar.current
        let spends = Dictionary(grouping: expenses) { cal.startOfDay(for: $0.date) }
        let ins = Dictionary(grouping: incomes) { cal.startOfDay(for: $0.date) }
        return Set(spends.keys).union(ins.keys)
            .map { day in
                DayGroup(day: day,
                         items: (spends[day] ?? []).sorted { $0.date > $1.date },
                         incomes: (ins[day] ?? []).sorted { $0.date > $1.date })
            }
            .sorted { $0.day > $1.day }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    breakdown
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))

                if expenses.isEmpty && incomes.isEmpty {
                    Section {
                        VStack(spacing: 10) {
                            BudgeyView(mood: .sleepy, size: 90)
                            Text("Nothing logged yet")
                                .font(.system(size: 18, weight: .heavy, design: .rounded))
                            Text("Every spend you log shows up here, day by day.")
                                .font(.system(size: 15, weight: .medium, design: .rounded))
                                .foregroundStyle(Theme.ink.opacity(0.55))
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 20)
                    }
                    .listRowBackground(Color.clear)
                }

                ForEach(groups) { group in
                    Section {
                        ForEach(group.incomes) { income in
                            Button {
                                editingIncome = income
                            } label: {
                                IncomeRow(income: income)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("activity.income.\(income.note)")
                        }
                        .onDelete { offsets in
                            for index in offsets { context.delete(group.incomes[index]) }
                            try? context.save()
                        }
                        ForEach(group.items) { expense in
                            Button {
                                editingSpend = expense
                            } label: {
                                ExpenseRow(expense: expense)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("activity.spend.\(expense.note)")
                        }
                        .onDelete { offsets in
                            for index in offsets { context.delete(group.items[index]) }
                            try? context.save()
                        }
                    } header: {
                        HStack {
                            Text(title(for: group.day))
                            Spacer()
                            if group.moneyIn > 0 { Text("+\(Money.string(group.moneyIn))") }
                            if !group.items.isEmpty { Text("-\(Money.string(group.total))") }
                        }
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.ink.opacity(0.6))
                        .textCase(nil)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Activity")
            .sheet(item: $editingSpend) { expense in AddExpenseView(existing: expense) }
            .sheet(item: $editingIncome) { income in AddIncomeView(existing: income) }
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        AppRouter.shared.showImportPicker = true
                    } label: {
                        Label("Import receipts", systemImage: "tray.and.arrow.down")
                    }
                    .accessibilityIdentifier("activity.import")
                    Button {
                        AppRouter.shared.showExport = true
                    } label: {
                        Label("Export spreadsheet", systemImage: "tablecells")
                    }
                    .accessibilityIdentifier("activity.export")
                }
            }
        }
    }

    private func title(for day: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(day) { return "Today" }
        if cal.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }

    private var breakdown: some View {
        let cal = Calendar.current
        let month = cal.dateInterval(of: .month, for: .now)
        let thisMonth = expenses.filter { month?.contains($0.date) ?? false }
        let total = thisMonth.reduce(0) { $0 + $1.amount }
        var rows: [(emoji: String, name: String, color: Color, amount: Int)] = categories.map { category in
            let amount = thisMonth.filter { $0.category == category }.reduce(0) { $0 + $1.amount }
            return (category.emoji, category.name, Theme.color(category.colorIndex), amount)
        }
        let loose = thisMonth.filter { $0.category == nil }.reduce(0) { $0 + $1.amount }
        if loose > 0 { rows.append(("💸", "No envelope", Theme.lavender, loose)) }
        let shown = rows.filter { $0.amount > 0 }.sorted { $0.amount > $1.amount }
        let moneyIn = IncomeMath.receivedThisMonth(incomes)

        return VStack(alignment: .leading, spacing: 12) {
            Text(Date.now.formatted(.dateTime.month(.wide)))
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.ink.opacity(0.5))
            HStack(alignment: .firstTextBaseline) {
                Text(Money.string(total))
                    .font(.system(size: 32, weight: .heavy, design: .rounded))
                Text("of \(Money.short(budget))")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.5))
            }
            if moneyIn > 0 {
                Text("\(Money.string(moneyIn)) came in · \(Money.string(moneyIn - total)) left over")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.6))
                    .accessibilityIdentifier("activity.moneyIn")
            }
            if shown.isEmpty {
                Text("Log a spend to see where your money goes.")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.55))
            } else {
                ForEach(shown.indices, id: \.self) { i in
                    let row = shown[i]
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text("\(row.emoji) \(row.name)")
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                            Spacer()
                            Text(Money.string(row.amount))
                                .font(.system(size: 15, weight: .heavy, design: .rounded))
                        }
                        XPBar(progress: total > 0 ? Double(row.amount) / Double(total) : 0,
                              colors: [row.color.opacity(0.7), row.color], height: 10)
                    }
                }
            }
        }
        .card()
    }
}
