import SwiftUI

private struct ConfettiPiece {
    var x: CGFloat
    var delay: CGFloat
    var speed: CGFloat
    var sway: CGFloat
    var spin: CGFloat
    var width: CGFloat
    var height: CGFloat
    var color: Int
    var kind: Int  // 0 round, 1 square, 2 feather

    static func random() -> ConfettiPiece {
        ConfettiPiece(x: .random(in: 0...1), delay: .random(in: 0...0.8), speed: .random(in: 0.7...1.3),
                      sway: .random(in: 1.5...4), spin: .random(in: 2...8), width: .random(in: 7...12),
                      height: .random(in: 10...18), color: .random(in: 0..<6), kind: .random(in: 0...2))
    }
}

struct ConfettiView: View {
    @State private var start = Date()
    @State private var pieces: [ConfettiPiece] = (0..<80).map { _ in ConfettiPiece.random() }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: AppFlags.uiTesting)) { context in
            Canvas { gc, size in
                let elapsed = AppFlags.uiTesting ? 1.3 : context.date.timeIntervalSince(start)
                let t = CGFloat(elapsed)
                for p in pieces {
                    let tt = t - p.delay
                    guard tt > 0 else { continue }
                    let y = -20 + tt * p.speed * size.height / 2.2
                    guard y < size.height + 20 else { continue }
                    let x = p.x * size.width + sin(tt * p.sway) * 24
                    var g = gc
                    g.translateBy(x: x, y: y)
                    if p.kind != 2 { g.rotate(by: .radians(Double(tt * p.spin))) }
                    if p.kind == 2 {
                        // a little feather that drifts and rocks instead of spinning
                        g.rotate(by: .radians(Double(sin(tt * p.sway) * 0.6 + 0.4)))
                        let h = p.height * 1.6, w = p.width * 0.9
                        g.fill(Feather.path(width: w, height: h), with: .color(Feather.colors[p.color % Feather.colors.count]))
                        var quill = Path()
                        quill.move(to: CGPoint(x: 0, y: -h / 2))
                        quill.addLine(to: CGPoint(x: 0, y: h / 2 + 3))
                        g.stroke(quill, with: .color(.white.opacity(0.7)), lineWidth: 1.2)
                    } else {
                        let rect = CGRect(x: -p.width / 2, y: -p.height / 2, width: p.width, height: p.height)
                        let shape = p.kind == 0 ? Path(ellipseIn: rect) : Path(roundedRect: rect, cornerRadius: 2)
                        g.fill(shape, with: .color(Theme.color(p.color)))
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}

struct Celebration: Equatable {
    var emoji: String
    var title: String
    var subtitle: String
    var isLevelUp: Bool
}

struct CelebrationView: View {
    let celebration: Celebration
    let onDone: () -> Void
    @State private var appear = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
                .onTapGesture { onDone() }
            ConfettiView().ignoresSafeArea()
            VStack(spacing: 14) {
                if celebration.isLevelUp {
                    BudgeyView(mood: .excited, size: 120)
                } else {
                    Text(celebration.emoji).font(.system(size: 84))
                }
                Text(celebration.title)
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("celebrate.title")
                Text(celebration.subtitle)
                    .font(.system(size: 17, weight: .medium, design: .rounded))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.ink.opacity(0.65))
                Button {
                    onDone()
                } label: {
                    Text("Yay!")
                }
                .buttonStyle(BigButtonStyle(color: Theme.pink))
                .accessibilityIdentifier("celebrate.ok")
                .padding(.top, 6)
            }
            .padding(28)
            .background(RoundedRectangle(cornerRadius: 34, style: .continuous).fill(Color.white))
            .padding(32)
            .scaleEffect(appear ? 1 : 0.6)
            .opacity(appear ? 1 : 0)
        }
        .onAppear {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { appear = true }
        }
        .sensoryFeedback(.success, trigger: appear)
    }
}

/// Budgie feathers for the confetti: green, yellow, sky blue and lavender.
enum Feather {
    static let colors: [Color] = [
        Color(red: 0.55, green: 0.85, blue: 0.42),
        Color(red: 1.0, green: 0.86, blue: 0.36),
        Color(red: 0.45, green: 0.70, blue: 0.95),
        Color(red: 0.72, green: 0.62, blue: 0.95),
        Color(red: 0.55, green: 0.85, blue: 0.42),
        Color(red: 1.0, green: 0.86, blue: 0.36),
    ]

    static func path(width w: CGFloat, height h: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: -h / 2))
        p.addQuadCurve(to: CGPoint(x: 0, y: h / 2), control: CGPoint(x: w, y: 0))
        p.addQuadCurve(to: CGPoint(x: 0, y: -h / 2), control: CGPoint(x: -w, y: 0))
        p.closeSubpath()
        return p
    }
}
