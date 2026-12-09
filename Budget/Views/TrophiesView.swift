import SwiftUI

struct TrophiesView: View {
    let game: GameState

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    levelCard
                    HStack(spacing: 10) {
                        tile("🔥", "\(game.streak)", "day streak")
                        tile("🏅", "\(game.bestStreak)", "best streak")
                        tile("📒", "\(game.spendsLogged)", "spends logged")
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle(text: "Badges  \(game.badges.filter(\.unlocked).count)/\(game.badges.count)")
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                            ForEach(game.badges) { badge in
                                BadgeTile(badge: badge)
                            }
                        }
                    }
                    howToEarn
                }
                .padding(18)
                .padding(.bottom, 20)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Trophies")
        }
    }

    private var levelCard: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Theme.lemon, Theme.peach], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 112, height: 112)
                    .shadow(color: Theme.peach.opacity(0.5), radius: 12, y: 6)
                VStack(spacing: -4) {
                    Text("LEVEL")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                    Text("\(game.level)")
                        .font(.system(size: 50, weight: .heavy, design: .rounded))
                }
                .foregroundStyle(.white)
            }
            Text(game.title)
                .font(.system(size: 24, weight: .heavy, design: .rounded))
            XPBar(progress: game.levelProgress, height: 16)
            Text("\(game.nextLevelXP - game.xp) XP to level \(game.level + 1) · \(game.xp) XP total")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.ink.opacity(0.55))
        }
        .frame(maxWidth: .infinity)
        .card()
    }

    private func tile(_ emoji: String, _ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(emoji).font(.system(size: 24))
            Text(value).font(.system(size: 24, weight: .heavy, design: .rounded))
            Text(label)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.ink.opacity(0.5))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white)
            .shadow(color: Theme.ink.opacity(0.08), radius: 10, y: 5))
    }

    private var howToEarn: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "How to earn XP")
            rule("📝", "Log a spend", GameEngine.xpPerSpend, "up to 5 a day")
            rule("🌙", "Claim a no-spend day", GameEngine.xpPerZenDay, nil)
            rule("🎯", "Finish a day on pace", GameEngine.xpPerOnTrackDay, "month so far under budget")
            rule("🪙", "Drop money in a jar", GameEngine.xpPerDeposit, "up to 3 a day")
            rule("🏆", "Fill a jar", GameEngine.xpPerJarFilled, nil)
            rule("🎖️", "Unlock a badge", GameEngine.xpPerBadge, nil)
        }
        .card()
    }

    private func rule(_ emoji: String, _ text: String, _ xp: Int, _ note: String?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(emoji)
            VStack(alignment: .leading, spacing: 0) {
                Text(text).font(.system(size: 15, weight: .semibold, design: .rounded))
                if let note {
                    Text(note)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.ink.opacity(0.5))
                }
            }
            Spacer()
            Text("+\(xp)").font(.system(size: 15, weight: .heavy, design: .rounded))
        }
    }
}

struct BadgeTile: View {
    let badge: Badge

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(badge.unlocked ? Theme.lemon.opacity(0.55) : Theme.ink.opacity(0.06))
                if !badge.unlocked {
                    Circle()
                        .trim(from: 0, to: CGFloat(badge.progress))
                        .stroke(Theme.pink, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                Text(badge.emoji)
                    .font(.system(size: 30))
                    .grayscale(badge.unlocked ? 0 : 1)
                    .opacity(badge.unlocked ? 1 : 0.45)
            }
            .frame(width: 60, height: 60)
            Text(badge.title)
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(badge.detail)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.ink.opacity(0.5))
                .multilineTextAlignment(.center)
                .lineLimit(2, reservesSpace: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white)
            .shadow(color: Theme.ink.opacity(0.07), radius: 8, y: 4))
        .accessibilityElement(children: .combine)
    }
}
