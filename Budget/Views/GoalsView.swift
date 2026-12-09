import UIKit
import SwiftUI
import SwiftData

struct GoalsView: View {
    let goals: [SavingsGoal]
    @State private var showNew = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        BudgeyView(mood: goals.isEmpty ? .happy : .proud, size: 70)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Saved in jars")
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundStyle(Theme.ink.opacity(0.5))
                            Text(Money.string(goals.reduce(0) { $0 + $1.saved }))
                                .font(.system(size: 30, weight: .heavy, design: .rounded))
                            Text("Every deposit earns \(GameEngine.xpPerDeposit) XP. A full jar earns \(GameEngine.xpPerJarFilled).")
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundStyle(Theme.ink.opacity(0.55))
                        }
                    }
                    .card(padding: 14)

                    if goals.isEmpty {
                        VStack(spacing: 10) {
                            Text("No jars yet")
                                .font(.system(size: 20, weight: .heavy, design: .rounded))
                            Text("Make a jar for something fun you're saving up for, then drop money in and watch it fill.")
                                .font(.system(size: 15, weight: .medium, design: .rounded))
                                .multilineTextAlignment(.center)
                                .foregroundStyle(Theme.ink.opacity(0.6))
                            Button {
                                showNew = true
                            } label: {
                                Text("Make my first jar")
                            }
                            .buttonStyle(BigButtonStyle(color: Theme.mint))
                            .padding(.top, 4)
                        }
                        .card()
                    }

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                        ForEach(goals) { goal in
                            NavigationLink(value: goal) {
                                JarCard(goal: goal)
                            }
                            .buttonStyle(SquishyButtonStyle())
                            .accessibilityIdentifier("jar.\(goal.name)")
                        }
                    }
                }
                .padding(18)
                .padding(.bottom, 30)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Jars")
            .navigationDestination(for: SavingsGoal.self) { goal in
                GoalDetailView(goal: goal)
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showNew = true
                    } label: {
                        Image(systemName: "plus.circle.fill").font(.title2)
                    }
                    .accessibilityLabel("New jar")
                    .accessibilityIdentifier("jars.new")
                }
            }
            .sheet(isPresented: $showNew) { GoalEditorView(goal: nil) }
        }
    }
}

struct JarCard: View {
    let goal: SavingsGoal

    var body: some View {
        VStack(spacing: 8) {
            JarView(progress: goal.progress, color: Theme.color(goal.colorIndex), emoji: goal.emoji)
                .frame(width: 100, height: 128)
            Text(goal.name)
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .lineLimit(1)
            Text(goal.isComplete ? "Full! 🎉" : "\(Money.short(goal.saved)) of \(Money.short(goal.target))")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.ink.opacity(0.55))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity)
        .card(padding: 14)
    }
}

struct JarView: View {
    var progress: Double
    var color: Color
    var emoji: String
    @State private var phase: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let radius = w * 0.24
            VStack(spacing: 0) {
                Capsule()
                    .fill(color)
                    .frame(width: w * 0.66, height: h * 0.09)
                    .zIndex(1)
                ZStack {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(color.opacity(0.13))
                    Wave(progress: min(1, max(0, progress)), phase: phase)
                        .fill(LinearGradient(colors: [color.opacity(0.65), color], startPoint: .top, endPoint: .bottom))
                        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .stroke(color.opacity(0.7), lineWidth: 3)
                    Capsule()
                        .fill(Color.white.opacity(0.55))
                        .frame(width: w * 0.07, height: h * 0.35)
                        .offset(x: -w * 0.3, y: -h * 0.12)
                    Text(emoji).font(.system(size: w * 0.34))
                }
                .padding(.top, -h * 0.02)
            }
        }
        .animation(.spring(response: 0.8, dampingFraction: 0.75), value: progress)
        .onAppear {
            guard !AppFlags.uiTesting else { return }
            withAnimation(.linear(duration: 2.4).repeatForever(autoreverses: false)) { phase = .pi * 2 }
        }
    }
}

struct Wave: Shape {
    var progress: Double
    var phase: CGFloat

    var animatableData: AnimatablePair<Double, CGFloat> {
        get { AnimatablePair(progress, phase) }
        set {
            progress = newValue.first
            phase = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let level = rect.maxY - rect.height * CGFloat(progress)
        let amplitude: CGFloat = (progress <= 0 || progress >= 1) ? 0 : 5
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        var x = rect.minX
        while x <= rect.maxX {
            let relative = (x - rect.minX) / max(rect.width, 1)
            path.addLine(to: CGPoint(x: x, y: level + sin(relative * .pi * 2 + phase) * amplitude))
            x += 2
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: level + sin(.pi * 2 + phase) * amplitude))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

struct GoalDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Bindable var goal: SavingsGoal
    @State private var showDeposit = false
    @State private var showEdit = false
    @State private var confirmDelete = false

    var body: some View {
        let color = Theme.color(goal.colorIndex)
        ScrollView {
            VStack(spacing: 16) {
                JarView(progress: goal.progress, color: color, emoji: goal.emoji)
                    .frame(width: 180, height: 228)
                    .padding(.top, 6)
                Text(goal.name)
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .multilineTextAlignment(.center)
                Text("\(Money.string(goal.saved)) of \(Money.string(goal.target))")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.55))
                XPBar(progress: goal.progress, colors: [color.opacity(0.7), color], height: 16)
                    .padding(.horizontal, 10)
                Text(goal.isComplete
                     ? "You did it! This jar is full. 🎉"
                     : "\(Money.string(max(0, goal.target - goal.saved))) to go. You've got this!")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                Button {
                    showDeposit = true
                } label: {
                    Label("Add to jar", systemImage: "plus")
                }
                .buttonStyle(BigButtonStyle(color: color))
                .accessibilityIdentifier("jar.add")

                if !goal.deposits.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        FieldLabel(text: "Deposits")
                        ForEach(goal.deposits.sorted { $0.date > $1.date }) { deposit in
                            HStack {
                                Text("🪙")
                                Text(deposit.date.formatted(date: .abbreviated, time: .omitted))
                                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                                Spacer()
                                Text("+\(Money.string(deposit.amount))")
                                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                            }
                            .contextMenu {
                                Button(role: .destructive) {
                                    context.delete(deposit)
                                    try? context.save()
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .card()
                }
            }
            .padding(18)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Edit jar") { showEdit = true }
                    Button("Delete jar", role: .destructive) { confirmDelete = true }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showDeposit) { DepositView(goal: goal) }
        .sheet(isPresented: $showEdit) { GoalEditorView(goal: goal) }
        .confirmationDialog("Delete this jar?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete jar", role: .destructive) {
                let target = goal
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    context.delete(target)
                    try? context.save()
                }
            }
        } message: {
            Text("Its deposits go with it.")
        }
    }
}

struct DepositView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let goal: SavingsGoal
    @State private var entry = AmountEntry()

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("\(goal.emoji) \(goal.name)")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                AmountDisplay(entry: entry)
                Spacer(minLength: 0)
                Keypad { entry.press($0) }
                Button {
                    let deposit = Deposit(amount: entry.cents, date: Date())
                    context.insert(deposit)
                    deposit.goal = goal
                    try? context.save()
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    dismiss()
                } label: {
                    Text("Drop it in!  +\(GameEngine.xpPerDeposit) XP")
                }
                .buttonStyle(BigButtonStyle(color: entry.cents > 0 ? Theme.color(goal.colorIndex) : Theme.ink.opacity(0.25)))
                .disabled(entry.cents == 0)
                .accessibilityIdentifier("deposit.save")
            }
            .padding(18)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Add to jar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

struct GoalEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let goal: SavingsGoal?

    @State private var name = ""
    @State private var emoji = "✈️"
    @State private var colorIndex = 4
    @State private var targetText = ""

    static let emojis = ["✈️", "🏖️", "🎮", "📱", "🚗", "🏠", "🎓", "💍", "🐶", "🎸", "🛋️", "🎁",
                         "💻", "🎟️", "🌴", "🧳", "🚲", "🎨"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    JarView(progress: 0.35, color: Theme.color(colorIndex), emoji: emoji)
                        .frame(width: 96, height: 120)
                        .padding(.top, 6)
                    VStack(alignment: .leading, spacing: 8) {
                        FieldLabel(text: "Saving up for")
                        TextField("A trip, a treat, a rainy day...", text: $name)
                            .font(.system(size: 17, weight: .semibold, design: .rounded))
                            .submitLabel(.done)
                            .bubbleField()
                            .accessibilityIdentifier("goal.name")
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        FieldLabel(text: "Emoji")
                        EmojiGrid(selection: $emoji, emojis: Self.emojis)
                    }
                    .card(padding: 14)
                    VStack(alignment: .leading, spacing: 8) {
                        FieldLabel(text: "Goal amount")
                        TextField("How much?", text: $targetText)
                            .keyboardType(.decimalPad)
                            .font(.system(size: 17, weight: .semibold, design: .rounded))
                            .bubbleField()
                            .accessibilityIdentifier("goal.target")
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        FieldLabel(text: "Color")
                        ColorRow(selection: $colorIndex)
                    }
                    .card(padding: 14)
                }
                .padding(18)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(goal == nil ? "New jar" : "Edit jar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || Money.parse(targetText) == 0)
                        .accessibilityIdentifier("goal.save")
                }
            }
            .onAppear {
                if let goal {
                    name = goal.name
                    emoji = goal.emoji
                    colorIndex = goal.colorIndex
                    targetText = Money.plain(goal.target)
                }
            }
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let target = Money.parse(targetText)
        if let goal {
            goal.name = trimmed
            goal.emoji = emoji
            goal.colorIndex = colorIndex
            goal.target = target
        } else {
            context.insert(SavingsGoal(name: trimmed, emoji: emoji, colorIndex: colorIndex, target: target))
        }
        try? context.save()
        dismiss()
    }
}
