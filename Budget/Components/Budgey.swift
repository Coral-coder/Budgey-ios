import SwiftUI

enum Mood {
    case happy, proud, worried, sad, sleepy, excited

    func line(leftToday: String) -> String {
        switch self {
        case .sleepy: return "Yawn... log a spend or claim a no-spend day to wake me up!"
        case .proud: return "We're under pace this month. I'm so proud of us! 💖"
        case .happy: return "You've still got \(leftToday) to play with today. Tweet tweet!"
        case .worried: return "Eek, today went a little over. We'll bounce back tomorrow!"
        case .sad: return "We went over this month. Let's start fresh and keep that streak alive."
        case .excited: return "Woohoo! Look at you go!"
        }
    }
}

/// Budgey, the budgie (a little parakeet) mascot, drawn in code.
struct BudgeyView: View {
    var mood: Mood = .happy
    var size: CGFloat = 140

    @State private var bob = false
    @State private var blink = false
    @State private var flap = false

    private let bodyTop = Color(red: 0.70, green: 0.92, blue: 0.48)
    private let bodyBottom = Color(red: 0.45, green: 0.80, blue: 0.40)
    private let wing = Color(red: 0.36, green: 0.68, blue: 0.34)
    private let face = Color(red: 1.0, green: 0.93, blue: 0.56)
    private let tail = Color(red: 0.38, green: 0.64, blue: 0.90)
    private let cere = Color(red: 0.58, green: 0.74, blue: 1.0)
    private let beak = Color(red: 1.0, green: 0.74, blue: 0.32)
    private let beakDark = Color(red: 0.93, green: 0.55, blue: 0.22)
    private let cheek = Color(red: 0.56, green: 0.50, blue: 0.92)

    var body: some View {
        let s = size
        ZStack {
            // tail feathers
            ForEach([-12.0, 0.0, 12.0], id: \.self) { angle in
                Capsule().fill(tail)
                    .frame(width: s * 0.11, height: s * 0.34)
                    .rotationEffect(.degrees(angle))
                    .offset(x: CGFloat(angle) * s * 0.006, y: s * 0.42)
            }

            // feet
            HStack(spacing: s * 0.16) {
                ForEach(0..<2, id: \.self) { _ in
                    HStack(spacing: s * 0.012) {
                        ForEach(0..<3, id: \.self) { _ in
                            Capsule().fill(beakDark).frame(width: s * 0.03, height: s * 0.075)
                        }
                    }
                }
            }
            .offset(y: s * 0.44)

            // wings, flapping a little when happy
            ForEach([-1.0, 1.0], id: \.self) { side in
                wingShape(s)
                    .rotationEffect(.degrees(flap && mood == .excited ? -38 : -12), anchor: .top)
                    .scaleEffect(x: CGFloat(side), y: 1)
                    .offset(x: CGFloat(side) * s * 0.4, y: s * 0.1)
            }

            // round body
            Ellipse()
                .fill(LinearGradient(colors: [bodyTop, bodyBottom], startPoint: .top, endPoint: .bottom))
                .frame(width: s * 0.9, height: s * 0.9)

            // yellow face mask with little head bars
            Ellipse().fill(face)
                .frame(width: s * 0.7, height: s * 0.6)
                .offset(y: -s * 0.13)
            ForEach(0..<3, id: \.self) { i in
                Smile(curve: 0.8)
                    .stroke(Theme.ink.opacity(0.16), style: StrokeStyle(lineWidth: s * 0.014, lineCap: .round))
                    .frame(width: s * (0.22 - CGFloat(i) * 0.04), height: s * 0.03)
                    .offset(y: -s * (0.38 - CGFloat(i) * 0.045))
            }

            // crest tuft
            ForEach([-22.0, 0.0, 22.0], id: \.self) { angle in
                Capsule().fill(face)
                    .frame(width: s * 0.06, height: s * 0.16)
                    .rotationEffect(.degrees(angle), anchor: .bottom)
                    .offset(y: -s * 0.48)
            }

            // shine
            Ellipse()
                .fill(Color.white.opacity(0.5))
                .frame(width: s * 0.2, height: s * 0.09)
                .rotationEffect(.degrees(-25))
                .offset(x: -s * 0.2, y: -s * 0.3)

            eyes(s).offset(y: -s * 0.14)

            // violet cheek patches and a pink blush
            HStack(spacing: s * 0.38) {
                ForEach(0..<2, id: \.self) { _ in
                    ZStack {
                        Ellipse().fill(Color(red: 1.0, green: 0.55, blue: 0.65).opacity(0.45))
                            .frame(width: s * 0.15, height: s * 0.08)
                        Circle().fill(cheek)
                            .frame(width: s * 0.07, height: s * 0.07)
                            .offset(y: s * 0.06)
                    }
                }
            }
            .offset(y: s * 0.0)

            // throat spots
            HStack(spacing: s * 0.07) {
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(Theme.ink.opacity(0.8))
                        .frame(width: s * 0.045, height: s * 0.045)
                        .offset(y: i == 1 ? s * 0.015 : 0)
                }
            }
            .offset(y: s * 0.16)

            // cere (the little blue nose) and beak
            Capsule().fill(cere)
                .frame(width: s * 0.12, height: s * 0.05)
                .offset(y: -s * 0.045)
            beakView(s).offset(y: s * 0.03)

            if mood == .sleepy {
                Text("z z")
                    .font(.system(size: s * 0.15, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.lavender)
                    .offset(x: s * 0.46, y: -s * 0.44)
            }
            if mood == .excited || mood == .proud {
                Text("✨")
                    .font(.system(size: s * 0.2))
                    .offset(x: -s * 0.5, y: -s * 0.42)
            }
            if mood == .happy || mood == .excited {
                Text("♪")
                    .font(.system(size: s * 0.17, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.pink)
                    .offset(x: s * 0.5, y: -s * 0.36)
            }
        }
        .frame(width: s * 1.2, height: s * 1.1)
        .offset(y: bob ? -s * 0.03 : s * 0.03)
        .onAppear {
            guard !AppFlags.uiTesting else { return }
            withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) { bob = true }
            withAnimation(.easeInOut(duration: 0.22).repeatForever(autoreverses: true)) { flap = true }
        }
        .task {
            guard !AppFlags.uiTesting else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 3_200_000_000)
                withAnimation(.easeInOut(duration: 0.08)) { blink = true }
                try? await Task.sleep(nanoseconds: 150_000_000)
                withAnimation(.easeInOut(duration: 0.08)) { blink = false }
            }
        }
        .accessibilityHidden(true)
    }

    private func wingShape(_ s: CGFloat) -> some View {
        ZStack {
            Ellipse().fill(wing)
                .frame(width: s * 0.3, height: s * 0.52)
            VStack(spacing: s * 0.06) {
                ForEach(0..<3, id: \.self) { _ in
                    Smile(curve: 0.9)
                        .stroke(Theme.ink.opacity(0.28), style: StrokeStyle(lineWidth: s * 0.016, lineCap: .round))
                        .frame(width: s * 0.17, height: s * 0.04)
                }
            }
            .offset(y: -s * 0.02)
        }
    }

    @ViewBuilder
    private func eyes(_ s: CGFloat) -> some View {
        HStack(spacing: s * 0.24) {
            ForEach(0..<2, id: \.self) { index in
                if mood == .sleepy || blink {
                    Smile(curve: 1)
                        .stroke(Theme.ink, style: StrokeStyle(lineWidth: s * 0.028, lineCap: .round))
                        .frame(width: s * 0.11, height: s * 0.05)
                } else if mood == .excited {
                    Smile(curve: -1.2)
                        .stroke(Theme.ink, style: StrokeStyle(lineWidth: s * 0.03, lineCap: .round))
                        .frame(width: s * 0.11, height: s * 0.06)
                } else {
                    ZStack {
                        Circle().fill(Theme.ink).frame(width: s * 0.11, height: s * 0.11)
                        Circle().fill(Color.white).frame(width: s * 0.04, height: s * 0.04)
                            .offset(x: -s * 0.017, y: -s * 0.02)
                    }
                    .overlay(alignment: .top) {
                        if mood == .worried || mood == .sad {
                            Capsule().fill(Theme.ink)
                                .frame(width: s * 0.1, height: s * 0.022)
                                .rotationEffect(.degrees(index == 0 ? -18 : 18))
                                .offset(y: -s * 0.065)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func beakView(_ s: CGFloat) -> some View {
        if mood == .excited {
            VStack(spacing: s * 0.025) {
                Beak().fill(beak).frame(width: s * 0.13, height: s * 0.08)
                Beak().fill(beakDark).frame(width: s * 0.09, height: s * 0.05)
                    .scaleEffect(x: 1, y: -1)
            }
        } else {
            Beak().fill(beak)
                .frame(width: s * 0.13, height: s * 0.11)
                .overlay(alignment: .top) {
                    Capsule().fill(beakDark.opacity(mood == .sad || mood == .worried ? 0.7 : 0.35))
                        .frame(width: s * 0.06, height: s * 0.015)
                        .offset(y: s * 0.06)
                }
        }
    }
}

/// A short, rounded beak that hooks down to a point.
struct Beak: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.2))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.2),
                          control: CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.25))
        path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.maxY),
                          control: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.75))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.2),
                          control: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.75))
        path.closeSubpath()
        return path
    }
}

struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// A curved line: positive curve smiles, negative frowns.
struct Smile: Shape {
    var curve: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.midY),
                          control: CGPoint(x: rect.midX, y: rect.midY + curve * rect.height))
        return path
    }
}
