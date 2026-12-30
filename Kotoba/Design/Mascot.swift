import SwiftUI

/// The onigiri buddy. Blinks now and then; wears headphones in the podcast.
struct Onigiri: View {
    var size: CGFloat = 80
    var headphones = false
    var sleepy = false
    @State private var blinking = false

    var body: some View {
        Canvas { ctx, canvasSize in
            let s = canvasSize.width / 120
            ctx.scaleBy(x: s, y: s)
            draw(&ctx)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
        .task(id: sleepy) {
            guard !sleepy, !Still.isOn else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Double.random(in: 2.5...5.5)))
                blinking = true
                try? await Task.sleep(for: .milliseconds(140))
                blinking = false
            }
        }
    }

    private func draw(_ ctx: inout GraphicsContext) {
        // The same by day and by night: the rice stays white.
        let ink = Color(hex: 0x2B2440)
        // Rice
        var rice = Path()
        rice.move(to: CGPoint(x: 60, y: 14))
        rice.addCurve(to: CGPoint(x: 78, y: 27), control1: CGPoint(x: 68, y: 14), control2: CGPoint(x: 73, y: 19))
        rice.addLine(to: CGPoint(x: 98, y: 61))
        rice.addCurve(to: CGPoint(x: 78, y: 104), control1: CGPoint(x: 106, y: 75), control2: CGPoint(x: 100, y: 104))
        rice.addLine(to: CGPoint(x: 42, y: 104))
        rice.addCurve(to: CGPoint(x: 22, y: 61), control1: CGPoint(x: 20, y: 104), control2: CGPoint(x: 14, y: 75))
        rice.addLine(to: CGPoint(x: 42, y: 27))
        rice.addCurve(to: CGPoint(x: 60, y: 14), control1: CGPoint(x: 47, y: 19), control2: CGPoint(x: 52, y: 14))
        rice.closeSubpath()
        ctx.fill(rice, with: .radialGradient(
            Gradient(colors: [.white, Color(hex: 0xEDE3D3)]),
            center: CGPoint(x: 52, y: 44), startRadius: 0, endRadius: 70))
        ctx.stroke(rice, with: .color(ink), style: StrokeStyle(lineWidth: 3, lineJoin: .round))

        // Nori
        let nori = Path(roundedRect: CGRect(x: 40, y: 77, width: 40, height: 27), cornerRadius: 4)
        ctx.fill(nori, with: .linearGradient(
            Gradient(colors: [Color(hex: 0x3D4C45), Color(hex: 0x1E2823)]),
            startPoint: CGPoint(x: 60, y: 77), endPoint: CGPoint(x: 60, y: 104)))

        // Cheeks
        for x in [38.0, 82.0] {
            ctx.fill(Path(ellipseIn: CGRect(x: x - 5.5, y: 62, width: 11, height: 7)), with: .color(Color(hex: 0xFF8C7A).opacity(0.5)))
        }

        // Eyes
        for x in [48.0, 72.0] {
            if blinking || sleepy {
                var lid = Path()
                lid.move(to: CGPoint(x: x - 4.5, y: 57))
                lid.addQuadCurve(to: CGPoint(x: x + 4.5, y: 57), control: CGPoint(x: x, y: sleepy ? 61 : 58.5))
                ctx.stroke(lid, with: .color(ink), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
            } else {
                ctx.fill(Path(ellipseIn: CGRect(x: x - 4.6, y: 51.4, width: 9.2, height: 11.2)), with: .color(ink))
                ctx.fill(Path(ellipseIn: CGRect(x: x - 2.6, y: 52.6, width: 3.4, height: 3.4)), with: .color(.white))
            }
        }

        // Mouth
        var mouth = Path()
        mouth.move(to: CGPoint(x: 54, y: 64))
        mouth.addCurve(to: CGPoint(x: 66, y: 64), control1: CGPoint(x: 55.5, y: 70), control2: CGPoint(x: 64.5, y: 70))
        mouth.closeSubpath()
        ctx.fill(mouth, with: .color(ink))

        if headphones {
            var band = Path()
            band.move(to: CGPoint(x: 21, y: 66))
            band.addCurve(to: CGPoint(x: 99, y: 66), control1: CGPoint(x: 14, y: 2), control2: CGPoint(x: 106, y: 2))
            ctx.stroke(band, with: .color(Theme.ube), style: StrokeStyle(lineWidth: 6, lineCap: .round))
            for x in [12.0, 96.0] {
                let cup = Path(roundedRect: CGRect(x: x, y: 54, width: 13, height: 24), cornerRadius: 6)
                ctx.fill(cup, with: .color(Theme.ube))
            }
        }
    }
}

#Preview {
    HStack(spacing: 30) {
        Onigiri(size: 100)
        Onigiri(size: 100, headphones: true, sleepy: true)
    }
    .padding()
    .background(Theme.page)
}
