import SwiftUI

struct GridAndLevelOverlay: View {
    let showGrid: Bool
    let rollDegrees: Double
    let isLevel: Bool

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height

            ZStack {
                if showGrid {
                    Path { path in
                        // Vertical thirds
                        path.move(to: CGPoint(x: w / 3, y: 0))
                        path.addLine(to: CGPoint(x: w / 3, y: h))
                        path.move(to: CGPoint(x: 2 * w / 3, y: 0))
                        path.addLine(to: CGPoint(x: 2 * w / 3, y: h))
                        // Horizontal thirds
                        path.move(to: CGPoint(x: 0, y: h / 3))
                        path.addLine(to: CGPoint(x: w, y: h / 3))
                        path.move(to: CGPoint(x: 0, y: 2 * h / 3))
                        path.addLine(to: CGPoint(x: w, y: 2 * h / 3))
                    }
                    .stroke(Color.white.opacity(0.28), lineWidth: 0.7)
                }

                // Dynamic horizon level bar
                if abs(rollDegrees) < 25 {
                    HStack(spacing: 12) {
                        Capsule()
                            .frame(width: 24, height: 1.5)
                        Capsule()
                            .frame(width: 66, height: 2)
                            .rotationEffect(.degrees(-rollDegrees))
                        Capsule()
                            .frame(width: 24, height: 1.5)
                    }
                    .foregroundStyle(isLevel ? Color.yellow : Color.white.opacity(0.65))
                    .animation(.easeOut(duration: 0.08), value: rollDegrees)
                }
            }
        }
        .allowsHitTesting(false)
    }
}
