import SwiftUI
import SwiftData

struct OnboardingView: View {
    @Environment(\.modelContext) private var context
    @State private var page = 0
    @State private var name = ""
    @State private var entry = AmountEntry()
    @State private var picks: [String] = []
    @FocusState private var nameFocused: Bool

    static let starters: [(name: String, emoji: String)] = [
        ("Groceries", "🛒"), ("Eating out", "🍜"), ("Transport", "🚗"), ("Fun", "🎮"), ("Shopping", "🛍️"),
        ("Bills", "💡"), ("Coffee", "☕"), ("Pets", "🐾"), ("Health", "💊"), ("Gifts", "🎁"),
        ("Other necessities", "🧺"),
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { i in
                    Capsule()
                        .fill(i <= page ? Theme.pink : Theme.ink.opacity(0.12))
                        .frame(width: i == page ? 28 : 10, height: 10)
                }
            }
            .animation(.spring, value: page)
            .padding(.top, 12)

            Group {
                switch page {
                case 0: hello
                case 1: budget
                default: envelopes
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.horizontal, 24)
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .move(edge: .leading).combined(with: .opacity)))
            .id(page)

            footer
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
        }
        .background(Theme.background.ignoresSafeArea())
    }

    private var hello: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 20)
            BudgeyView(mood: .excited, size: 170)
            Text("Hi! I'm Budgey")
                .font(.system(size: 36, weight: .heavy, design: .rounded))
            Text("I'll help you stick to your budget, and you'll level up, earn badges and keep streaks going while you do it.")
                .font(.system(size: 17, weight: .medium, design: .rounded))
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.ink.opacity(0.65))
            TextField("What should I call you?", text: $name)
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .textInputAutocapitalization(.words)
                .submitLabel(.next)
                .focused($nameFocused)
                .onSubmit { go(to: 1) }
                .bubbleField()
                .accessibilityIdentifier("onb.name")
                .padding(.top, 8)
            Spacer()
        }
    }

    private var budget: some View {
        VStack(spacing: 14) {
            BudgeyView(mood: .happy, size: 90).padding(.top, 16)
            Text("How much do you want to spend each month?")
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .multilineTextAlignment(.center)
            Text("Rent and savings aside, this is your play money for everything else.")
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.ink.opacity(0.6))
            AmountDisplay(entry: entry)
            Spacer(minLength: 0)
            Keypad { entry.press($0) }
        }
    }

    private var envelopes: some View {
        VStack(spacing: 14) {
            Text("Pick your envelopes")
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .padding(.top, 20)
            Text("Each envelope holds one kind of spending. I'll split your budget evenly between them, and you can change it any time.")
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.ink.opacity(0.6))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(Array(Self.starters.enumerated()), id: \.offset) { index, starter in
                    let on = picks.contains(starter.name)
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                            if on { picks.removeAll { $0 == starter.name } } else { picks.append(starter.name) }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Text(starter.emoji).font(.system(size: 22))
                            Text(starter.name).font(.system(size: 16, weight: .bold, design: .rounded))
                                .lineLimit(1).minimumScaleFactor(0.75)
                            Spacer(minLength: 0)
                            Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(on ? Theme.ink : Theme.ink.opacity(0.25))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(on ? Theme.color(index).opacity(0.55) : Color.white))
                        .foregroundStyle(Theme.ink)
                    }
                    .buttonStyle(SquishyButtonStyle())
                    .accessibilityIdentifier("starter.\(starter.name)")
                }
            }
            if !picks.isEmpty {
                Text("\(Money.short(perEnvelope)) a month each")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.6))
            }
        }
    }

    private var perEnvelope: Int {
        picks.isEmpty ? 0 : (entry.cents / picks.count) / 100 * 100
    }

    private var footer: some View {
        Button {
            if page < 2 { go(to: page + 1) } else { finish() }
        } label: {
            Text(page < 2 ? "Next" : "Let's go!")
        }
        .buttonStyle(BigButtonStyle(color: Theme.pink))
        .disabled(page == 1 && entry.cents == 0)
        .opacity(page == 1 && entry.cents == 0 ? 0.5 : 1)
        .accessibilityIdentifier(page < 2 ? "onb.next" : "onb.done")
    }

    private func go(to newPage: Int) {
        nameFocused = false
        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { page = newPage }
    }

    private func finish() {
        let profile = Profile(name: name.trimmingCharacters(in: .whitespacesAndNewlines), monthlyBudget: entry.cents)
        let each = perEnvelope
        for (index, starter) in Self.starters.enumerated() where picks.contains(starter.name) {
            let category = BudgetCategory(name: starter.name, emoji: starter.emoji, colorIndex: index, monthlyLimit: each)
            category.createdAt = Date().addingTimeInterval(Double(index) * 0.01)
            context.insert(category)
        }
        context.insert(profile)
        try? context.save()
    }
}
