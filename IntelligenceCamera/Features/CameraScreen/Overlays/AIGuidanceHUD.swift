import SwiftUI

struct AIGuidanceHUD: View {
    let guidance: GuidanceResult?
    let isAnalyzing: Bool
    let errorMessage: String?
    let autoControlSummary: String?
    let onApplyZoom: (Double) -> Void
    let onApplyEV: (Double) -> Void
    let onZoomToCropBox: (NormalizedRect) -> Void
    let onResetCameraControl: () -> Void
    let onDismissError: () -> Void

    @State private var isExpanded: Bool = false

    private var hasExtraActions: Bool {
        guard let guidance else { return false }
        let hasCropZoom = (guidance.bestCropBox?.impliedZoomMultiplier ?? 1.0) > 1.15
        let hasAction = guidance.cameraAction?.zoomFactor != nil || guidance.cameraAction?.evBias != nil
        return autoControlSummary != nil || hasCropZoom || hasAction || guidance.tilt.label != nil
    }

    var body: some View {
        VStack(spacing: 6) {
            if let errorMessage {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.yellow)
                    Text(errorMessage)
                        .font(.caption2)
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Button {
                        onDismissError()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.red.opacity(0.78), in: RoundedRectangle(cornerRadius: 10))
                .padding(.horizontal, 14)
            }

            if let guidance {
                // Collapsible extra action controls (hidden by default to keep viewfinder clean)
                if isExpanded {
                    VStack(spacing: 6) {
                        if let autoControlSummary {
                            HStack(spacing: 6) {
                                Image(systemName: "bolt.circle.fill")
                                    .font(.caption2)
                                    .foregroundStyle(.cyan)
                                Text(autoControlSummary)
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.white)
                                Button("重置") {
                                    onResetCameraControl()
                                }
                                .font(.caption2.bold())
                                .foregroundStyle(.yellow)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(.black.opacity(0.7), in: Capsule())
                        }

                        HStack(spacing: 6) {
                            if let tiltLabel = guidance.tilt.label {
                                Label(tiltLabel, systemImage: "level")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(.black.opacity(0.65), in: Capsule())
                            }

                            if let box = guidance.bestCropBox, box.impliedZoomMultiplier > 1.15 {
                                Button {
                                    onZoomToCropBox(box)
                                } label: {
                                    Label("对齐框选", systemImage: "viewfinder")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.black)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 5)
                                        .background(Color.cyan, in: Capsule())
                                }
                            }

                            if let zoom = guidance.cameraAction?.zoomFactor {
                                Button {
                                    onApplyZoom(zoom)
                                } label: {
                                    Text(String(format: "%.1fx", zoom))
                                        .font(.caption2.bold())
                                        .foregroundStyle(.black)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 5)
                                        .background(Color.white, in: Capsule())
                                }
                            }

                            if let ev = guidance.cameraAction?.evBias {
                                Button {
                                    onApplyEV(ev)
                                } label: {
                                    Text(String(format: "%+.1f EV", ev))
                                        .font(.caption2.bold())
                                        .foregroundStyle(.black)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 5)
                                        .background(Color.yellow, in: Capsule())
                                }
                            }
                        }
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                // Single ultra-compact main guidance pill (tap to expand/collapse extra chips)
                HStack(spacing: 8) {
                    scoreRing(score: guidance.score, ready: guidance.readyToShoot)

                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) {
                            if let label = guidance.direction.label {
                                Text(label)
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.yellow, in: Capsule())
                            }
                            Text(guidance.speechTip)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.white)
                                .lineLimit(isExpanded ? 3 : 1)
                        }
                    }

                    Spacer(minLength: 2)

                    if isAnalyzing {
                        ProgressView()
                            .tint(.yellow)
                            .scaleEffect(0.7)
                    } else if hasExtraActions {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.up")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.65))
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(
                    Capsule()
                        .stroke(guidance.readyToShoot ? Color.green.opacity(0.75) : Color.white.opacity(0.18), lineWidth: 1)
                )
                .padding(.horizontal, 14)
                .onTapGesture {
                    guard hasExtraActions else { return }
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        isExpanded.toggle()
                    }
                }
            } else if isAnalyzing {
                HStack(spacing: 6) {
                    ProgressView()
                        .tint(.yellow)
                        .scaleEffect(0.75)
                    Text("AI 分析中...")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.ultraThinMaterial, in: Capsule())
            }
        }
        .animation(.easeInOut(duration: 0.2), value: guidance)
        .animation(.easeInOut(duration: 0.2), value: isAnalyzing)
    }

    private func scoreRing(score: Int, ready: Bool) -> some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.2), lineWidth: 2.5)
            Circle()
                .trim(from: 0, to: CGFloat(score) / 100.0)
                .stroke(ready ? Color.green : Color.yellow, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(score)")
                .font(.system(size: 10, weight: .bold).monospacedDigit())
                .foregroundStyle(.white)
        }
        .frame(width: 26, height: 26)
    }
}
