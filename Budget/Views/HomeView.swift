import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(\.modelContext) private var context
    @Bindable var profile: Profile
    let game: GameState
    let expenses: [Expense]
    let categories: [BudgetCategory]
    let noSpendDays: [NoSpendDay]

    @State private var showAdd = false
    @State private var showSettings = false
    @State private var showNewEnvelope = false
    @State private var editing: BudgetCategory?
    @State private var editingSpend: Expense?
    @Query(sort: \IncomeSource.createdAt) private var paySources: [IncomeSource]
    @Query(sort: \Income.date, order: .reverse) private var incomes: [Income]
    @State private var showAddIncome = false
    @State private var showNewPay = false
    @State private var editingPay: IncomeSource?
    @State private var editingIncome: Income?
    @State private var zenTick = 0

    private var todaysSpends: [Expense] {
        expenses.filter { Calendar.current.isDateInToday($0.date) }
    }

    private var todaysIncome: [Income] {
        incomes.filter { Calendar.current.isDateInToday($0.date) }
    }

    private var claimedZenToday: Bool {
        noSpendDays.contains { Calendar.current.isDateInToday($0.day) }
    }

    var body: some View {
        let snap = BudgetMath.snapshot(budget: profile.monthlyBudget, expenses: expenses)
        let mood = BudgetMath.mood(for: snap, activeToday: game.activeToday)
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    header
                    HStack(alignment: .center, spacing: 10) {
                        BudgeyView(mood: mood, size: 92)
                        SpeechBubble(text: mood.line(leftToday: Money.string(max(0, snap.leftToday))))
                    }
                    .card(padding: 14)
                    todayCard(snap)
                    IncomeCard(sources: paySources, incomes: incomes, spentThisMonth: snap.spent,
                               onLog: { showAddIncome = true },
                               onAddPay: { showNewPay = true },
                               onEditPay: { editingPay = $0 })
                    levelCard
                    envelopes
                    if !todaysSpends.isEmpty || !todaysIncome.isEmpty { todayList }
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 110)
            }
            .background(Theme.background.ignoresSafeArea())
            .overlay(alignment: .bottomTrailing) { addButton }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showAdd) { AddExpenseView() }
            .sheet(item: $editingSpend) { expense in AddExpenseView(existing: expense) }
            .sheet(isPresented: $showAddIncome) { AddIncomeView() }
            .sheet(item: $editingIncome) { income in AddIncomeView(existing: income) }
            .sheet(isPresented: $showNewPay) { IncomeSourceEditorView(source: nil) }
            .sheet(item: $editingPay) { source in IncomeSourceEditorView(source: source) }
            .sheet(isPresented: $showSettings) { SettingsView(profile: profile) }
            .sheet(isPresented: $showNewEnvelope) { CategoryEditorView(category: nil) }
            .sheet(item: $editing) { category in CategoryEditorView(category: category) }
            .sensoryFeedback(.success, trigger: zenTick)
        }
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: .now)
        switch hour {
        case 5..<12: return "Good morning ☀️"
        case 12..<17: return "Good afternoon 🌤️"
        case 17..<22: return "Good evening 🌙"
        default: return "Hello, night owl 🦉"
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(greeting)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.55))
                Text(profile.name.isEmpty ? "Hi there!" : "Hi, \(profile.name)!")
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            Spacer(minLength: 4)
            Pill(text: "\(game.streak)", systemImage: "flame.fill", color: Theme.peach)
                .accessibilityIdentifier("home.streak")
            Pill(text: "Lv \(game.level)", systemImage: "star.fill", color: Theme.lemon)
            Button {
                if let files = AppFlags.testImports {
                    AppRouter.shared.pendingImports = files
                } else {
                    AppRouter.shared.showImportPicker = true
                }
            } label: {
                Image(systemName: "tray.and.arrow.down.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.ink.opacity(0.55))
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.white))
            }
            .accessibilityLabel("Import receipts")
            .accessibilityIdentifier("home.import")
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Theme.ink.opacity(0.55))
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.white))
            }
            .accessibilityIdentifier("home.settings")
        }
        .padding(.top, 6)
    }

    private func todayCard(_ snap: MonthSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(snap.leftToday >= 0 ? "Safe to spend today" : "Over today by")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.ink.opacity(0.55))
                    Text(Money.string(abs(snap.leftToday)))
                        .font(.system(size: 40, weight: .heavy, design: .rounded))
                        .foregroundStyle(snap.leftToday >= 0 ? Theme.ink : Theme.coral)
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .accessibilityIdentifier("home.safeToSpend")
                    Text("\(snap.daysLeft) \(snap.daysLeft == 1 ? "day" : "days") left this month")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.ink.opacity(0.5))
                }
                Spacer()
                MonthRing(progress: snap.progress, expected: snap.expectedProgress)
            }
            HStack {
                stat("Spent", snap.spent)
                Spacer()
                stat("Left", snap.remaining)
                Spacer()
                stat("Budget", snap.budget)
            }
            if claimedZenToday {
                Label("No-spend day claimed. Quiet perch mode! 🌙", systemImage: "leaf.fill")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.7))
            } else if snap.spentToday == 0 {
                Button {
                    context.insert(NoSpendDay(day: Calendar.current.startOfDay(for: .now)))
                    try? context.save()
                    zenTick += 1
                } label: {
                    HStack {
                        Text("🌙")
                        Text("No spending today? Claim it!")
                        Spacer()
                        Text("+\(GameEngine.xpPerZenDay) XP").foregroundStyle(Theme.ink.opacity(0.5))
                    }
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.mint.opacity(0.3)))
                }
                .buttonStyle(SquishyButtonStyle())
                .accessibilityIdentifier("home.zen")
            }
        }
        .card()
    }

    private func stat(_ label: String, _ cents: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.ink.opacity(0.45))
            Text(Money.short(cents))
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(cents < 0 ? Theme.coral : Theme.ink)
        }
    }

    private var levelCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Level \(game.level) · \(game.title)")
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                Spacer()
                Text("\(game.xp - game.levelStartXP)/\(game.nextLevelXP - game.levelStartXP) XP")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.5))
            }
            XPBar(progress: game.levelProgress)
            if let next = game.nextBadge {
                Text("Next badge: \(next.emoji) \(next.title), \(next.detail.lowercased())")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.55))
            }
        }
        .card()
    }

    private var envelopes: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionTitle(text: "Envelopes")
                Button {
                    showNewEnvelope = true
                } label: {
                    Label("New", systemImage: "plus.circle.fill")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                }
                .accessibilityIdentifier("home.newEnvelope")
            }
            if categories.isEmpty {
                Text("Make an envelope for each kind of spending, like groceries or fun.")
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.6))
                    .card()
            }
            ForEach(categories) { category in
                Button {
                    editing = category
                } label: {
                    EnvelopeRow(category: category, spent: BudgetMath.spentThisMonth(category, expenses: expenses))
                }
                .buttonStyle(SquishyButtonStyle())
                .accessibilityIdentifier("envelope.\(category.name)")
            }
        }
    }

    private var todayList: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Today")
            VStack(spacing: 12) {
                ForEach(todaysIncome) { income in
                    Button {
                        editingIncome = income
                    } label: {
                        IncomeRow(income: income)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("income.\(income.note)")
                }
                ForEach(todaysSpends) { expense in
                    Button {
                        editingSpend = expense
                    } label: {
                        ExpenseRow(expense: expense)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("spend.\(expense.note)")
                    .contextMenu {
                        Button {
                            editingSpend = expense
                        } label: {
                            Label("Edit", systemImage: "pencil")
                        }
                        Button(role: .destructive) {
                            context.delete(expense)
                            try? context.save()
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }
            .card(padding: 14)
        }
    }

    private var addButton: some View {
        Button {
            showAdd = true
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 28, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 66, height: 66)
                .background(
                    Circle()
                        .fill(LinearGradient(colors: [Theme.pink, Theme.peach], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .shadow(color: Theme.pink.opacity(0.5), radius: 12, y: 6))
        }
        .buttonStyle(SquishyButtonStyle())
        .padding(.trailing, 20)
        .padding(.bottom, 16)
        .accessibilityLabel("Add a spend")
        .accessibilityIdentifier("add.fab")
    }
}

struct MonthRing: View {
    var progress: Double
    var expected: Double

    var body: some View {
        let over = progress > 1
        ZStack {
            Circle().stroke(Theme.ink.opacity(0.08), lineWidth: 12)
            Circle()
                .trim(from: 0, to: CGFloat(min(1, max(0.001, progress))))
                .stroke(LinearGradient(colors: over ? [Theme.coral, Theme.coral] : [Theme.mint, Theme.pink],
                                       startPoint: .top, endPoint: .bottom),
                        style: StrokeStyle(lineWidth: 12, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Circle()
                .fill(Theme.ink.opacity(0.35))
                .frame(width: 6, height: 6)
                .offset(y: -42)
                .rotationEffect(.degrees(360 * min(1, expected)))
            VStack(spacing: 0) {
                Text("\(Int((progress * 100).rounded()))%")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                Text("used")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.45))
            }
        }
        .frame(width: 84, height: 84)
        .animation(.spring(response: 0.7, dampingFraction: 0.8), value: progress)
    }
}

struct EnvelopeRow: View {
    let category: BudgetCategory
    let spent: Int

    var body: some View {
        let limit = category.monthlyLimit
        let color = Theme.color(category.colorIndex)
        HStack(spacing: 12) {
            EmojiBubble(emoji: category.emoji, color: color, size: 46)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(category.name)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                    Spacer()
                    if limit > 0 {
                        Text(spent > limit ? "\(Money.short(spent - limit)) over" : "\(Money.short(limit - spent)) left")
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .foregroundStyle(spent > limit ? Theme.coral : Theme.ink)
                    } else {
                        Text(Money.short(spent))
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                    }
                }
                if limit > 0 {
                    XPBar(progress: Double(spent) / Double(limit),
                          colors: spent > limit ? [Theme.coral, Theme.coral] : [color.opacity(0.7), color], height: 10)
                    Text("\(Money.short(spent)) of \(Money.short(limit))")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.ink.opacity(0.5))
                } else {
                    Text("No limit set · tap to add one")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.ink.opacity(0.5))
                }
            }
        }
        .foregroundStyle(Theme.ink)
        .card(padding: 14)
    }
}

struct ExpenseRow: View {
    let expense: Expense

    var body: some View {
        HStack(spacing: 12) {
            EmojiBubble(emoji: expense.category?.emoji ?? "💸", color: Theme.color(expense.category?.colorIndex ?? 3), size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(expense.note.isEmpty ? (expense.category?.name ?? "Spend") : expense.note)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                Text("\(expense.category?.name ?? "No envelope") · \(expense.date.formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.5))
            }
            Spacer()
            Text("-\(Money.string(expense.amount))")
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .monospacedDigit()
        }
    }
}
