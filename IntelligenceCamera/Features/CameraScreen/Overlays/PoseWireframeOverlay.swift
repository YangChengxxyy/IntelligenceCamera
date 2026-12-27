import SwiftUI

struct PoseWireframeOverlay: View {
    let poseID: PoseTemplateID
    let modelTip: String
    let anchorBox: NormalizedRect?
    let onNextPose: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height

            let box = anchorBox ?? defaultAnchorBox(for: poseID)
            let frameRect = CGRect(
                x: box.x * w,
                y: box.y * h,
                width: box.width * w,
                height: box.height * h
            )

            ZStack {
                // Crisp glowing dashed human pose silhouette
                PoseSilhouetteShape(poseID: poseID)
                    .stroke(
                        Color.white.opacity(0.88),
                        style: StrokeStyle(lineWidth: 2.3, lineCap: .round, lineJoin: .round, dash: [7, 5])
                    )
                    .shadow(color: .black.opacity(0.65), radius: 3, x: 0, y: 1)
                    .shadow(color: .yellow.opacity(0.35), radius: 6, x: 0, y: 0)
                    .frame(width: frameRect.width, height: frameRect.height)
                    .position(x: frameRect.midX, y: frameRect.midY)
                    .allowsHitTesting(false)

                // Compact floating pose label + quick cycle / dismiss controls
                VStack(spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: "figure.stand")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.yellow)
                        Text("模特动作 · \(poseID.displayName)")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)

                        Button {
                            onNextPose()
                        } label: {
                            HStack(spacing: 2) {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 9, weight: .bold))
                                Text("换姿势")
                                    .font(.system(size: 10, weight: .bold))
                            }
                            .foregroundStyle(.black)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color.yellow, in: Capsule())
                        }

                        Button {
                            onDismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white.opacity(0.75))
                                .frame(width: 18, height: 18)
                                .background(Color.white.opacity(0.16), in: Circle())
                        }
                    }

                    if !modelTip.isEmpty {
                        Text(modelTip)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.92))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(0.18), lineWidth: 0.8)
                )
                .position(
                    x: w / 2,
                    y: max(frameRect.minY - 22, 46)
                )
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.82), value: poseID)
            .animation(.spring(response: 0.35, dampingFraction: 0.82), value: anchorBox)
        }
    }

    private func defaultAnchorBox(for pose: PoseTemplateID) -> NormalizedRect {
        switch pose {
        case .halfBodyChin:
            return NormalizedRect(x: 0.16, y: 0.18, width: 0.68, height: 0.72)
        case .seatedCafe:
            return NormalizedRect(x: 0.14, y: 0.18, width: 0.72, height: 0.72)
        default:
            return NormalizedRect(x: 0.18, y: 0.15, width: 0.64, height: 0.76)
        }
    }
}

/// Vector silhouette / wireframe contours for each portrait pose template (normalized 0...1 coordinate space).
private struct PoseSilhouetteShape: Shape {
    let poseID: PoseTemplateID

    func path(in rect: CGRect) -> Path {
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }

        var path = Path()

        switch poseID {
        case .none:
            break

        case .standingSlim:
            // Head oval
            path.addEllipse(in: CGRect(
                x: rect.minX + 0.42 * rect.width,
                y: rect.minY + 0.04 * rect.height,
                width: 0.16 * rect.width,
                height: 0.11 * rect.height
            ))
            // Neck & shoulders
            path.move(to: pt(0.47, 0.15))
            path.addLine(to: pt(0.45, 0.19))
            path.addQuadCurve(to: pt(0.32, 0.23), control: pt(0.38, 0.19))
            // Left arm hand-on-hip
            path.addQuadCurve(to: pt(0.24, 0.36), control: pt(0.25, 0.29))
            path.addQuadCurve(to: pt(0.39, 0.44), control: pt(0.27, 0.42))
            // Right shoulder & relaxed arm
            path.move(to: pt(0.53, 0.15))
            path.addLine(to: pt(0.55, 0.19))
            path.addQuadCurve(to: pt(0.67, 0.24), control: pt(0.62, 0.20))
            path.addQuadCurve(to: pt(0.69, 0.50), control: pt(0.71, 0.37))
            // Torso waist & hips
            path.move(to: pt(0.37, 0.27))
            path.addQuadCurve(to: pt(0.40, 0.44), control: pt(0.41, 0.36))
            path.addQuadCurve(to: pt(0.36, 0.56), control: pt(0.35, 0.50))
            path.move(to: pt(0.62, 0.28))
            path.addQuadCurve(to: pt(0.59, 0.44), control: pt(0.59, 0.36))
            path.addQuadCurve(to: pt(0.62, 0.56), control: pt(0.63, 0.50))
            // Supporting back leg (left)
            path.move(to: pt(0.36, 0.56))
            path.addQuadCurve(to: pt(0.41, 0.94), control: pt(0.38, 0.76))
            path.move(to: pt(0.48, 0.57))
            path.addQuadCurve(to: pt(0.47, 0.94), control: pt(0.48, 0.76))
            // Extended front leg (right, toe pointed forward for longer legs)
            path.move(to: pt(0.62, 0.56))
            path.addQuadCurve(to: pt(0.68, 0.96), control: pt(0.65, 0.75))
            path.move(to: pt(0.51, 0.57))
            path.addQuadCurve(to: pt(0.60, 0.96), control: pt(0.56, 0.77))

        case .lookBack:
            // Head turned slightly back over shoulder
            path.addEllipse(in: CGRect(
                x: rect.minX + 0.45 * rect.width,
                y: rect.minY + 0.05 * rect.height,
                width: 0.16 * rect.width,
                height: 0.11 * rect.height
            ))
            // Angled 45° shoulder line
            path.move(to: pt(0.48, 0.16))
            path.addQuadCurve(to: pt(0.33, 0.24), control: pt(0.40, 0.19))
            path.addQuadCurve(to: pt(0.30, 0.48), control: pt(0.28, 0.36))
            // Front shoulder & arm gently touching hair/collar
            path.move(to: pt(0.56, 0.16))
            path.addQuadCurve(to: pt(0.68, 0.25), control: pt(0.63, 0.20))
            path.addQuadCurve(to: pt(0.62, 0.38), control: pt(0.72, 0.34))
            path.addLine(to: pt(0.54, 0.24))
            // Curved S-line torso
            path.move(to: pt(0.38, 0.27))
            path.addQuadCurve(to: pt(0.42, 0.48), control: pt(0.36, 0.38))
            path.addQuadCurve(to: pt(0.37, 0.58), control: pt(0.37, 0.53))
            path.move(to: pt(0.61, 0.29))
            path.addQuadCurve(to: pt(0.57, 0.47), control: pt(0.60, 0.39))
            path.addQuadCurve(to: pt(0.60, 0.58), control: pt(0.62, 0.53))
            // Legs
            path.move(to: pt(0.37, 0.58))
            path.addQuadCurve(to: pt(0.40, 0.95), control: pt(0.36, 0.78))
            path.move(to: pt(0.60, 0.58))
            path.addQuadCurve(to: pt(0.57, 0.95), control: pt(0.61, 0.78))
            path.move(to: pt(0.49, 0.60))
            path.addLine(to: pt(0.49, 0.95))

        case .leanWall:
            // Vertical wall guide line on right
            path.move(to: pt(0.76, 0.06))
            path.addLine(to: pt(0.76, 0.94))
            // Head leaning gently toward wall
            path.addEllipse(in: CGRect(
                x: rect.minX + 0.50 * rect.width,
                y: rect.minY + 0.06 * rect.height,
                width: 0.16 * rect.width,
                height: 0.11 * rect.height
            ))
            // Torso angled comfortably against wall
            path.move(to: pt(0.55, 0.17))
            path.addQuadCurve(to: pt(0.41, 0.24), control: pt(0.46, 0.19))
            path.addQuadCurve(to: pt(0.38, 0.52), control: pt(0.36, 0.39))
            path.move(to: pt(0.62, 0.17))
            path.addQuadCurve(to: pt(0.73, 0.25), control: pt(0.69, 0.20))
            path.addLine(to: pt(0.70, 0.55))
            // Crossed relaxed legs
            path.move(to: pt(0.43, 0.54))
            path.addQuadCurve(to: pt(0.58, 0.94), control: pt(0.48, 0.75))
            path.move(to: pt(0.68, 0.55))
            path.addQuadCurve(to: pt(0.42, 0.93), control: pt(0.56, 0.74))

        case .seatedCafe:
            // Head
            path.addEllipse(in: CGRect(
                x: rect.minX + 0.46 * rect.width,
                y: rect.minY + 0.07 * rect.height,
                width: 0.17 * rect.width,
                height: 0.12 * rect.height
            ))
            // Shoulders & leaning arm resting on table
            path.move(to: pt(0.50, 0.19))
            path.addQuadCurve(to: pt(0.33, 0.27), control: pt(0.40, 0.22))
            path.addQuadCurve(to: pt(0.24, 0.47), control: pt(0.25, 0.38))
            path.addLine(to: pt(0.40, 0.48))
            path.move(to: pt(0.59, 0.19))
            path.addQuadCurve(to: pt(0.72, 0.28), control: pt(0.67, 0.22))
            path.addQuadCurve(to: pt(0.68, 0.56), control: pt(0.74, 0.42))
            // Seated torso & angled extended legs toward bottom-left
            path.move(to: pt(0.38, 0.31))
            path.addLine(to: pt(0.42, 0.57))
            path.addQuadCurve(to: pt(0.26, 0.68), control: pt(0.31, 0.60))
            path.addQuadCurve(to: pt(0.32, 0.94), control: pt(0.24, 0.82))
            path.move(to: pt(0.65, 0.56))
            path.addQuadCurve(to: pt(0.44, 0.70), control: pt(0.55, 0.63))
            path.addQuadCurve(to: pt(0.46, 0.94), control: pt(0.41, 0.83))
            // Subtle seat line
            path.move(to: pt(0.52, 0.64))
            path.addLine(to: pt(0.82, 0.64))

        case .halfBodyChin:
            // Larger close-up head tilted slightly
            path.addEllipse(in: CGRect(
                x: rect.minX + 0.36 * rect.width,
                y: rect.minY + 0.08 * rect.height,
                width: 0.28 * rect.width,
                height: 0.26 * rect.height
            ))
            // Subtle eye-line guide across upper face
            path.move(to: pt(0.40, 0.20))
            path.addLine(to: pt(0.60, 0.20))
            // Neck & broad graceful shoulders
            path.move(to: pt(0.44, 0.34))
            path.addLine(to: pt(0.42, 0.42))
            path.addQuadCurve(to: pt(0.16, 0.55), control: pt(0.26, 0.44))
            path.addLine(to: pt(0.12, 0.92))
            path.move(to: pt(0.56, 0.34))
            path.addLine(to: pt(0.58, 0.42))
            path.addQuadCurve(to: pt(0.84, 0.55), control: pt(0.74, 0.44))
            path.addLine(to: pt(0.88, 0.92))
            // Raised hand gently framing chin
            path.move(to: pt(0.26, 0.90))
            path.addQuadCurve(to: pt(0.32, 0.56), control: pt(0.22, 0.72))
            path.addQuadCurve(to: pt(0.43, 0.34), control: pt(0.36, 0.44))

        case .walkingCandid:
            // Head
            path.addEllipse(in: CGRect(
                x: rect.minX + 0.43 * rect.width,
                y: rect.minY + 0.04 * rect.height,
                width: 0.16 * rect.width,
                height: 0.11 * rect.height
            ))
            // Shoulders & natural swinging arms
            path.move(to: pt(0.48, 0.15))
            path.addQuadCurve(to: pt(0.33, 0.23), control: pt(0.39, 0.18))
            path.addQuadCurve(to: pt(0.23, 0.46), control: pt(0.27, 0.35))
            path.move(to: pt(0.55, 0.15))
            path.addQuadCurve(to: pt(0.68, 0.24), control: pt(0.63, 0.19))
            path.addQuadCurve(to: pt(0.76, 0.47), control: pt(0.74, 0.36))
            // Torso
            path.move(to: pt(0.39, 0.27))
            path.addLine(to: pt(0.41, 0.54))
            path.move(to: pt(0.62, 0.28))
            path.addLine(to: pt(0.59, 0.54))
            // Dynamic stride legs
            path.move(to: pt(0.41, 0.54))
            path.addQuadCurve(to: pt(0.29, 0.94), control: pt(0.34, 0.74))
            path.move(to: pt(0.59, 0.54))
            path.addQuadCurve(to: pt(0.71, 0.94), control: pt(0.66, 0.74))
            path.move(to: pt(0.50, 0.56))
            path.addLine(to: pt(0.40, 0.94))
            path.move(to: pt(0.50, 0.56))
            path.addLine(to: pt(0.60, 0.94))
        }

        return path
    }
}
