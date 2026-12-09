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

/// Budgey, the budgie mascot. The body comes from BudgeyArt; the face changes with the mood.
struct BudgeyView: View {
    var mood: Mood = .happy
    var size: CGFloat = 140

    var body: some View {
        let s = size
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: AppFlags.uiTesting)) { context in
            let t = AppFlags.uiTesting ? 0 : context.date.timeIntervalSinceReferenceDate
            let excited = mood == .excited
            let wing = excited ? -14 - 16 * abs(sin(t * 7)) : -2 * (0.5 + 0.5 * sin(t * 1.3))
            let tail = (excited ? 5 : 2.5) * sin(t * (excited ? 6 : 1.8))
            let blinking = t.truncatingRemainder(dividingBy: 3.6) < 0.14
            let bob = AppFlags.uiTesting ? 0 : sin(t * 2.2) * s * 0.025
            Canvas { ctx, canvasSize in
                BudgeyArt.draw(&ctx, in: canvasSize, wingAngle: wing, tailAngle: tail)
                drawFace(&ctx, canvasSize, closed: blinking || mood == .sleepy)
            }
            .frame(width: s * 1.15, height: s * 1.15)
            .overlay(alignment: .topTrailing) {
                if mood == .sleepy {
                    Text("z z")
                        .font(.system(size: s * 0.15, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.lavender)
                }
            }
            .overlay(alignment: .topLeading) {
                if mood == .excited || mood == .proud {
                    Text("✨").font(.system(size: s * 0.2))
                }
            }
            .overlay(alignment: .topTrailing) {
                if mood == .happy || mood == .excited {
                    Text("♪")
                        .font(.system(size: s * 0.18, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.pink)
                        .offset(x: -s * 0.12, y: s * 0.02)
                }
            }
            .offset(y: bob)
        }
        .frame(width: s * 1.15, height: s * 1.15)
        .accessibilityHidden(true)
    }

    private func drawFace(_ ctx: inout GraphicsContext, _ size: CGSize, closed: Bool) {
        let k = min(size.width, size.height) / 200
        let ox = (size.width - 200 * k) / 2
        let oy = (size.height - 200 * k) / 2
        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * k, y: oy + y * k) }
        func oval(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: ox + (cx - rx) * k, y: oy + (cy - ry) * k, width: 2 * rx * k, height: 2 * ry * k))
        }
        let ink = Color(hex: 0x2E2640)
        let line = StrokeStyle(lineWidth: 3.2 * k, lineCap: .round)

        if mood == .excited {
            var eye = Path()
            eye.move(to: P(53, 53)); eye.addQuadCurve(to: P(67, 53), control: P(60, 42))
            ctx.stroke(eye, with: .color(ink), style: line)
            ctx.fill(oval(45.5, 76, 3.6, 3.2), with: .color(ink))
            ctx.fill(oval(45.5, 77.4, 2.2, 1.6), with: .color(Color(hex: 0xFF7B92)))
        } else if closed {
            var eye = Path()
            eye.move(to: P(53, 50)); eye.addQuadCurve(to: P(67, 50), control: P(60, 56))
            ctx.stroke(eye, with: .color(ink), style: line)
        } else {
            ctx.fill(oval(60, 50, 8.5, 9), with: .color(.white))
            ctx.fill(oval(60, 50, 6.5, 7.5), with: .color(ink))
            ctx.fill(oval(57.5, 46.5, 2.4, 2.4), with: .color(.white))
        }
        if mood == .worried || mood == .sad {
            var brow = Path()
            brow.move(to: P(52, 37)); brow.addLine(to: P(67, mood == .sad ? 42 : 40))
            ctx.stroke(brow, with: .color(ink), style: line)
        }
        if mood == .sad {
            ctx.fill(oval(66, 64, 2.2, 3.2), with: .color(Color(hex: 0x8EC5FF)))
        }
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
