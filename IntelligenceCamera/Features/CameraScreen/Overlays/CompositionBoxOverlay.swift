import SwiftUI

struct CompositionBoxOverlay: View {
    let cropBox: NormalizedRect?
    let focusPoint: NormalizedPoint?
    let readyToShoot: Bool

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height

            ZStack {
                if let box = cropBox {
                    let rect = CGRect(
                        x: box.x * w,
                        y: box.y * h,
                        width: box.width * w,
                        height: box.height * h
                    )
                    let accent = readyToShoot ? Color.green : Color.yellow

                    // Subtle outer dim only when box is meaningfully tighter than full frame
                    if box.width < 0.88 || box.height < 0.88 {
                        Path { path in
                            path.addRect(CGRect(x: 0, y: 0, width: w, height: h))
                            path.addRoundedRect(in: rect, cornerSize: CGSize(width: 10, height: 10))
                        }
                        .fill(Color.black.opacity(0.32), style: FillStyle(eoFill: true))
                    }

                    // Thin dashed border + glowing corner brackets
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(accent.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)

                    CornerBracketsShape(cornerLength: min(22, min(rect.width, rect.height) * 0.25))
                        .stroke(accent, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)

                    // Tag label at top-left of recommended framing box
                    HStack(spacing: 4) {
                        Image(systemName: readyToShoot ? "checkmark.circle.fill" : "viewfinder")
                            .font(.system(size: 10, weight: .bold))
                        Text(readyToShoot ? "最佳构图就绪" : "AI 推荐构图")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .foregroundStyle(.black)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(accent, in: Capsule())
                    .position(
                        x: min(max(rect.minX + 46, 52), w - 52),
                        y: max(rect.minY - 12, 16)
                    )
                }

                // AI recommended focus & exposure target point
                if let focus = focusPoint {
                    let fx = focus.x * w
                    let fy = focus.y * h

                    ZStack {
                        Circle()
                            .stroke(Color.cyan.opacity(0.85), lineWidth: 1.5)
                            .frame(width: 34, height: 34)
                        Circle()
                            .fill(Color.cyan)
                            .frame(width: 6, height: 6)
                    }
                    .position(x: fx, y: fy)
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: cropBox)
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: focusPoint)
        }
        .allowsHitTesting(false)
    }
}

private struct CornerBracketsShape: Shape {
    let cornerLength: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let l = cornerLength

        // Top-left
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + l))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + l, y: rect.minY))

        // Top-right
        path.move(to: CGPoint(x: rect.maxX - l, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + l))

        // Bottom-right
        path.move(to: CGPoint(x: rect.maxX, y: rect.maxY - l))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - l, y: rect.maxY))

        // Bottom-left
        path.move(to: CGPoint(x: rect.minX + l, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - l))

        return path
    }
}
