import SwiftUI
import SwiftData

enum IncomeMath {
    /// Money that came in during the month that holds `now`.
    static func receivedThisMonth(_ incomes: [Income], now: Date = .now, calendar cal: Calendar = .current) -> Int {
        guard let month = cal.dateInterval(of: .month, for: now) else { return 0 }
        return incomes.reduce(0) { month.contains($1.date) ? $0 + $1.amount : $0 }
    }

    /// What the user's pay adds up to in an average month.
    static func expectedMonthly(_ sources: [IncomeSource]) -> Int {
        sources.reduce(0) { $0 + $1.monthly }
    }
}

/// The Home card for money coming in: this month's pay so far, what the pay set up should bring, and what's left after spending.
struct IncomeCard: View {
    let sources: [IncomeSource]
    let incomes: [Income]
    let spentThisMonth: Int
    var onLog: () -> Void
    var onAddPay: () -> Void
    var onEditPay: (IncomeSource) -> Void

    var body: some View {
        let received = IncomeMath.receivedThisMonth(incomes)
        let expected = IncomeMath.expectedMonthly(sources)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionTitle(text: "Money in")
                Button(action: onAddPay) {
                    Label("Pay", systemImage: "plus.circle.fill")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                }
                .accessibilityIdentifier("income.addPay")
            }
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    stat("In this month", received, id: "income.received")
                    Spacer()
                    stat("Spent", spentThisMonth, id: "income.spent")
                    Spacer()
                    stat("Left over", received - spentThisMonth, id: "income.leftOver")
                }
                if expected > 0 {
                    VStack(alignment: .leading, spacing: 6) {
                        XPBar(progress: Double(received) / Double(expected), colors: [Theme.mint.opacity(0.7), Theme.mint], height: 10)
                        Text("\(Money.short(received)) of about \(Money.short(expected)) a month from your pay")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(Theme.ink.opacity(0.5))
                    }
                }
                ForEach(sources) { source in
                    Button {
                        onEditPay(source)
                    } label: {
                        IncomeSourceRow(source: source)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("pay.\(source.name)")
                }
                Button(action: onLog) {
                    HStack {
                        Text("💰")
                        Text("Log money in")
                        Spacer()
                        Image(systemName: "plus")
                    }
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.mint.opacity(0.3)))
                }
                .buttonStyle(SquishyButtonStyle())
                .accessibilityIdentifier("income.log")
            }
            .card()
        }
    }

    private func stat(_ label: String, _ cents: Int, id: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.ink.opacity(0.45))
            Text(Money.short(cents))
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(cents < 0 ? Theme.coral : Theme.ink)
                .accessibilityIdentifier(id)
        }
    }
}

struct IncomeSourceRow: View {
    let source: IncomeSource

    var body: some View {
        HStack(spacing: 12) {
            EmojiBubble(emoji: source.emoji, color: Theme.color(source.colorIndex), size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(source.name)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                Text(IncomeSourceRow.detail(source))
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.5))
                    .lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 0) {
                Text(Money.short(source.monthly))
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                Text("a month")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.45))
            }
        }
        .foregroundStyle(Theme.ink)
    }

    static func detail(_ source: IncomeSource) -> String {
        switch source.kind {
        case .hourly:
            let hours = source.hoursPerWeek.formatted(.number.precision(.fractionLength(0...1)))
            return "\(Money.string(source.amount))/hr · \(hours) hrs a week · \(source.frequency.label.lowercased())"
        case .salary:
            return "\(Money.short(source.amount)) a year · \(source.frequency.label.lowercased())"
        case .paycheck:
            return "\(Money.short(source.amount)) each paycheck · \(source.frequency.label.lowercased())"
        case .monthly:
            return "\(Money.short(source.amount)) each month"
        }
    }
}

struct IncomeRow: View {
    let income: Income

    var body: some View {
        HStack(spacing: 12) {
            EmojiBubble(emoji: income.source?.emoji ?? "💰", color: Theme.color(income.source?.colorIndex ?? 1), size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(income.note.isEmpty ? (income.source?.name ?? "Money in") : income.note)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                Text("\(income.source?.name ?? "Money in") · \(income.date.formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.5))
            }
            Spacer()
            Text("+\(Money.string(income.amount))")
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Color(red: 0.18, green: 0.55, blue: 0.45))
        }
    }
}

/// Sets up a way of getting paid: hourly, salary, a set paycheck or a monthly amount.
struct IncomeSourceEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let source: IncomeSource?

    @State private var name = ""
    @State private var emoji = "💼"
    @State private var colorIndex = 1
    @State private var kind: PayKind = .hourly
    @State private var amountText = ""
    @State private var hoursText = "40"
    @State private var frequency: PayFrequency = .biweekly
    @State private var confirmDelete = false

    static let emojis = ["💼", "🏢", "🧑‍💻", "🛠️", "🚀", "🏥", "🍳", "🚚", "🎨", "📦", "🧾", "🎁",
                         "🏠", "📈", "🎓", "💵"]

    private var amount: Int { Money.parse(amountText) }
    private var hours: Double { Double(hoursText.replacingOccurrences(of: ",", with: ".")) ?? 0 }
    private var yearly: Int { kind.yearly(amount: amount, hoursPerWeek: hours, frequency: frequency) }
    private var perPaycheck: Int { kind == .monthly ? amount : yearly / frequency.perYear }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Text(emoji)
                        .font(.system(size: 60))
                        .frame(width: 110, height: 110)
                        .background(Circle().fill(Theme.color(colorIndex).opacity(0.4)))
                        .padding(.top, 8)
                    VStack(alignment: .leading, spacing: 8) {
                        FieldLabel(text: "Name")
                        TextField("Day job", text: $name)
                            .font(.system(size: 17, weight: .semibold, design: .rounded))
                            .bubbleField()
                            .accessibilityIdentifier("pay.name")
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        FieldLabel(text: "How you're paid")
                        Picker("How you're paid", selection: $kind) {
                            ForEach(PayKind.allCases) { Text($0.label).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("pay.kind")
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        FieldLabel(text: kind.amountLabel)
                        TextField("0", text: $amountText)
                            .keyboardType(.decimalPad)
                            .font(.system(size: 17, weight: .semibold, design: .rounded))
                            .bubbleField()
                            .accessibilityIdentifier("pay.amount")
                    }
                    if kind == .hourly {
                        VStack(alignment: .leading, spacing: 8) {
                            FieldLabel(text: "Hours a week")
                            TextField("40", text: $hoursText)
                                .keyboardType(.decimalPad)
                                .font(.system(size: 17, weight: .semibold, design: .rounded))
                                .bubbleField()
                                .accessibilityIdentifier("pay.hours")
                        }
                    }
                    if kind.usesFrequency {
                        VStack(alignment: .leading, spacing: 8) {
                            FieldLabel(text: "Paid")
                            Picker("Paid", selection: $frequency) {
                                ForEach(PayFrequency.allCases) { Text($0.label).tag($0) }
                            }
                            .pickerStyle(.menu)
                            .tint(Theme.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .bubbleField()
                            .accessibilityIdentifier("pay.frequency")
                        }
                    }
                    if amount > 0 {
                        summary
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        FieldLabel(text: "Emoji")
                        EmojiGrid(selection: $emoji, emojis: Self.emojis)
                    }
                    .card(padding: 14)
                    VStack(alignment: .leading, spacing: 10) {
                        FieldLabel(text: "Color")
                        ColorRow(selection: $colorIndex)
                    }
                    .card(padding: 14)
                    if source != nil {
                        Button("Delete pay", role: .destructive) { confirmDelete = true }
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .padding(.top, 6)
                    }
                }
                .padding(18)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(source == nil ? "New pay" : "Edit pay")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || amount == 0
                                  || (kind == .hourly && hours <= 0))
                        .accessibilityIdentifier("pay.save")
                }
            }
            .confirmationDialog("Delete this pay?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    let target = source
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                        if let target {
                            context.delete(target)
                            try? context.save()
                        }
                    }
                }
            } message: {
                Text("Money you've already logged from it stays in your history.")
            }
            .onAppear {
                if let source {
                    name = source.name
                    emoji = source.emoji
                    colorIndex = source.colorIndex
                    kind = source.kind
                    amountText = Money.plain(source.amount)
                    hoursText = source.hoursPerWeek.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
                    frequency = source.frequency
                }
            }
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("About \(Money.short(yearly / 12)) a month")
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .accessibilityIdentifier("pay.monthly")
            Text(kind == .hourly || kind == .salary
                 ? "\(Money.short(perPaycheck)) a paycheck, \(Money.short(yearly)) a year, before taxes"
                 : "\(Money.short(yearly)) a year")
            .font(.system(size: 13, weight: .medium, design: .rounded))
            .foregroundStyle(Theme.ink.opacity(0.55))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 14)
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let source {
            source.name = trimmed
            source.emoji = emoji
            source.colorIndex = colorIndex
            source.kind = kind
            source.amount = amount
            source.hoursPerWeek = hours
            source.frequency = frequency
        } else {
            context.insert(IncomeSource(name: trimmed, emoji: emoji, colorIndex: colorIndex, kind: kind,
                                        amount: amount, hoursPerWeek: hours, frequency: frequency))
        }
        try? context.save()
        Haptics.success()
        dismiss()
    }
}

/// Logs money that came in, or changes one already logged.
struct AddIncomeView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    var existing: Income? = nil

    @Query(sort: \IncomeSource.createdAt) private var sources: [IncomeSource]
    @State private var entry = AmountEntry()
    @State private var selected: IncomeSource?
    @State private var note = ""
    @State private var date = Date()
    @State private var showNewPay = false
    @State private var confirmDelete = false
    @State private var filled = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                AmountDisplay(entry: entry)
                    .padding(.top, 4)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
                    chip(label: "💰 Other", on: selected == nil, color: Theme.mint, id: "inchip.Other") {
                        selected = nil
                    }
                    ForEach(sources) { source in
                        chip(label: "\(source.emoji) \(source.name)", on: selected == source,
                             color: Theme.color(source.colorIndex), id: "inchip.\(source.name)") {
                            selected = source
                            // A pay picked before typing fills in one paycheck, ready to adjust.
                            if entry.cents == 0, source.perPaycheck > 0 {
                                entry = AmountEntry(text: Money.plain(source.perPaycheck))
                            }
                        }
                    }
                    Button {
                        showNewPay = true
                    } label: {
                        Label("New pay", systemImage: "plus")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .padding(.horizontal, 6)
                            .background(Capsule().fill(Color.white))
                            .overlay(Capsule().strokeBorder(Theme.ink.opacity(0.25), style: StrokeStyle(lineWidth: 2, dash: [5, 4])))
                            .foregroundStyle(Theme.ink.opacity(0.75))
                    }
                    .buttonStyle(SquishyButtonStyle())
                    .accessibilityIdentifier("income.newPay")
                }

                HStack(spacing: 10) {
                    TextField("What was it? (optional)", text: $note)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .submitLabel(.done)
                        .bubbleField()
                        .accessibilityIdentifier("income.note")
                    DatePicker("When", selection: $date, in: ...Date(), displayedComponents: .date)
                        .labelsHidden()
                }

                Spacer(minLength: 0)
                Keypad { entry.press($0) }

                Button {
                    save()
                } label: {
                    Text(existing == nil ? "Add it!" : "Save changes")
                }
                .buttonStyle(BigButtonStyle(color: entry.cents > 0 ? Theme.mint : Theme.mint.opacity(0.45)))
                .disabled(entry.cents == 0)
                .accessibilityIdentifier("income.save")
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 10)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(existing == nil ? "Money in" : "Edit money in")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                if existing != nil {
                    ToolbarItem(placement: .destructiveAction) {
                        Button(role: .destructive) {
                            confirmDelete = true
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        .accessibilityIdentifier("income.delete")
                    }
                }
            }
            .sheet(isPresented: $showNewPay) { IncomeSourceEditorView(source: nil) }
            .confirmationDialog("Delete this money in?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if let existing {
                        context.delete(existing)
                        try? context.save()
                    }
                    dismiss()
                }
            }
            .onAppear(perform: fill)
        }
    }

    private func chip(label: String, on: Bool, color: Color, id: String, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { action() }
        } label: {
            Text(label)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .padding(.horizontal, 6)
                .background(Capsule().fill(on ? color : Color.white))
                .overlay(Capsule().stroke(color, lineWidth: 2))
                .foregroundStyle(Theme.ink)
        }
        .buttonStyle(SquishyButtonStyle())
        .accessibilityIdentifier(id)
    }

    private func fill() {
        guard !filled else { return }
        filled = true
        guard let existing else { return }
        entry = AmountEntry(text: String(format: "%d.%02d", existing.amount / 100, existing.amount % 100))
        selected = existing.source
        note = existing.note
        date = existing.date
    }

    private func save() {
        let cal = Calendar.current
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if let existing {
            existing.amount = entry.cents
            existing.note = trimmed
            existing.date = cal.isDate(date, inSameDayAs: existing.date) ? existing.date : date
            existing.source = selected
        } else {
            let income = Income(amount: entry.cents, note: trimmed, date: cal.isDateInToday(date) ? Date() : date)
            context.insert(income)
            income.source = selected
        }
        try? context.save()
        Haptics.success()
        dismiss()
    }
}
