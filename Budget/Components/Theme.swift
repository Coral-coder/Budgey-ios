import SwiftUI
import UIKit

enum Theme {
    static let pink = Color(red: 1.0, green: 0.56, blue: 0.69)
    static let mint = Color(red: 0.49, green: 0.84, blue: 0.76)
    static let lemon = Color(red: 1.0, green: 0.84, blue: 0.42)
    static let lavender = Color(red: 0.73, green: 0.65, blue: 1.0)
    static let sky = Color(red: 0.56, green: 0.79, blue: 1.0)
    static let peach = Color(red: 1.0, green: 0.70, blue: 0.54)
    static let coral = Color(red: 1.0, green: 0.42, blue: 0.45)
    static let ink = Color(red: 0.24, green: 0.20, blue: 0.30)

    static let palette: [Color] = [pink, mint, lemon, lavender, sky, peach]

    static func color(_ index: Int) -> Color {
        palette[((index % palette.count) + palette.count) % palette.count]
    }

    static let background = LinearGradient(
        colors: [Color(red: 1.0, green: 0.97, blue: 0.94), Color(red: 0.99, green: 0.92, blue: 0.95)],
        startPoint: .top, endPoint: .bottom)
}

extension View {
    func card(padding: CGFloat = 18) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(Color.white)
                    .shadow(color: Theme.ink.opacity(0.08), radius: 12, y: 6))
    }

    func bubbleField() -> some View {
        self.padding(14)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.ink.opacity(0.08), lineWidth: 1))
    }
}

struct SquishyButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.55), value: configuration.isPressed)
    }
}

struct BigButtonStyle: ButtonStyle {
    var color: Color = Theme.pink

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 19, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
            .padding(.vertical, 16)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(color)
                    .shadow(color: color.opacity(0.45), radius: configuration.isPressed ? 2 : 10, y: configuration.isPressed ? 1 : 6))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

struct Pill: View {
    let text: String
    let systemImage: String
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: systemImage)
            Text(text)
        }
        .font(.system(size: 14, weight: .heavy, design: .rounded))
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Capsule().fill(color.opacity(0.5)))
    }
}

struct EmojiBubble: View {
    let emoji: String
    let color: Color
    var size: CGFloat = 44

    var body: some View {
        Text(emoji)
            .font(.system(size: size * 0.5))
            .frame(width: size, height: size)
            .background(Circle().fill(color.opacity(0.35)))
    }
}

struct XPBar: View {
    var progress: Double
    var colors: [Color] = [Theme.lemon, Theme.peach]
    var height: CGFloat = 14

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.ink.opacity(0.08))
                Capsule()
                    .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(height, geo.size.width * CGFloat(min(1, max(0, progress)))))
            }
        }
        .frame(height: height)
        .animation(.spring(response: 0.6, dampingFraction: 0.8), value: progress)
    }
}

struct SectionTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 21, weight: .heavy, design: .rounded))
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct FieldLabel: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.caption.weight(.heavy))
            .foregroundStyle(Theme.ink.opacity(0.5))
    }
}

struct SpeechBubble: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 15, weight: .semibold, design: .rounded))
            .fixedSize(horizontal: false, vertical: true)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.lavender.opacity(0.22)))
    }
}

struct Keypad: View {
    var onKey: (String) -> Void
    private let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", ".", "0", "⌫"]

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
            ForEach(keys, id: \.self) { key in
                Button {
                    onKey(key)
                } label: {
                    Group {
                        if key == "⌫" {
                            Image(systemName: "delete.left.fill")
                        } else {
                            Text(key)
                        }
                    }
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white))
                    .shadow(color: Theme.ink.opacity(0.06), radius: 4, y: 2)
                }
                .buttonStyle(SquishyButtonStyle())
                .accessibilityIdentifier("key." + (key == "⌫" ? "del" : (key == "." ? "dot" : key)))
            }
        }
    }
}

struct AmountDisplay: View {
    let entry: AmountEntry

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(Money.symbol)
                .font(.system(size: 30, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.ink.opacity(0.4))
            Text(entry.display)
                .font(.system(size: 56, weight: .heavy, design: .rounded))
                .contentTransition(.numericText())
                .animation(.snappy, value: entry.text)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("amount.display")
    }
}

struct EmojiGrid: View {
    @Binding var selection: String
    let emojis: [String]

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 8) {
            ForEach(emojis, id: \.self) { emoji in
                Button {
                    selection = emoji
                } label: {
                    Text(emoji)
                        .font(.system(size: 26))
                        .frame(width: 46, height: 46)
                        .background(Circle().fill(selection == emoji ? Theme.lemon.opacity(0.7) : Color.clear))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("emoji.\(emoji)")
            }
        }
    }
}

struct ColorRow: View {
    @Binding var selection: Int

    var body: some View {
        HStack(spacing: 12) {
            ForEach(Theme.palette.indices, id: \.self) { index in
                Button {
                    selection = index
                } label: {
                    Circle()
                        .fill(Theme.color(index))
                        .frame(width: 36, height: 36)
                        .overlay(Circle().stroke(Theme.ink, lineWidth: selection == index ? 3 : 0))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

enum Haptics {
    static func success() {
        #if !targetEnvironment(macCatalyst)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }
}
