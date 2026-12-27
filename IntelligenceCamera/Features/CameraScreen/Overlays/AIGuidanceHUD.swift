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

    var body: some View {
        VStack(spacing: 10) {
            if let errorMessage {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.yellow)
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Button {
                        onDismissError()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption2.bold())
                            .foregroundStyle(.white.opacity(0.8))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.red.opacity(0.75), in: RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal, 16)
            }

            if let guidance {
                // Direction & Tilt badges
                HStack(spacing: 8) {
                    if let symbol = guidance.direction.symbolName,
                       let label = guidance.direction.label {
                        Label(label, systemImage: symbol)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.yellow, in: Capsule())
                    }

                    if let tiltLabel = guidance.tilt.label {
                        Label(tiltLabel, systemImage: "level")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(.black.opacity(0.65), in: Capsule())
                    }
                }
                .transition(.scale.combined(with: .opacity))

                // Main guidance pill
                HStack(spacing: 10) {
                    scoreRing(score: guidance.score, ready: guidance.readyToShoot)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(guidance.speechTip)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: 8) {
                            if guidance.readyToShoot {
                                Text("可以拍了")
                                    .font(.caption2.bold())
                                    .foregroundStyle(.green)
                            }
                            Text("\(guidance.latencyMs) ms")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.55))
                        }
                    }

                    if isAnalyzing {
                        Spacer(minLength: 4)
                        ProgressView()
                            .tint(.yellow)
                            .scaleEffect(0.8)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(guidance.readyToShoot ? Color.green.opacity(0.75) : Color.white.opacity(0.18), lineWidth: 1)
                )
                .padding(.horizontal, 16)

                // Auto-control execution badge
                if let autoControlSummary {
                    HStack(spacing: 6) {
                        Image(systemName: "bolt.circle.fill")
                            .foregroundStyle(.cyan)
                        Text(autoControlSummary)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white)
                        Button("重置") {
                            onResetCameraControl()
                        }
                        .font(.caption2.bold())
                        .foregroundStyle(.yellow)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.black.opacity(0.68), in: Capsule())
                }

                // Quick camera action chips
                HStack(spacing: 8) {
                    if let box = guidance.bestCropBox, box.impliedZoomMultiplier > 1.15 {
                        Button {
                            onZoomToCropBox(box)
                        } label: {
                            Label("缩放到框选", systemImage: "viewfinder")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background(Color.cyan, in: Capsule())
                        }
                    }

                    if let zoom = guidance.cameraAction?.zoomFactor {
                        Button {
                            onApplyZoom(zoom)
                        } label: {
                            Label(String(format: "切换 %.1fx", zoom), systemImage: "camera.metering.center.weighted")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background(Color.white, in: Capsule())
                        }
                    }

                    if let ev = guidance.cameraAction?.evBias {
                        Button {
                            onApplyEV(ev)
                        } label: {
                            Label(String(format: "曝光 %+.1f EV", ev), systemImage: "sun.max.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background(Color.yellow, in: Capsule())
                        }
                    }
                }
            } else if isAnalyzing {
                HStack(spacing: 8) {
                    ProgressView()
                        .tint(.yellow)
                        .scaleEffect(0.85)
                    Text("AI 正在分析构图...")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial, in: Capsule())
            }
        }
        .animation(.easeInOut(duration: 0.22), value: guidance)
        .animation(.easeInOut(duration: 0.2), value: isAnalyzing)
    }

    private func scoreRing(score: Int, ready: Bool) -> some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.2), lineWidth: 3)
            Circle()
                .trim(from: 0, to: CGFloat(score) / 100.0)
                .stroke(ready ? Color.green : Color.yellow, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(score)")
                .font(.caption2.bold().monospacedDigit())
                .foregroundStyle(.white)
        }
        .frame(width: 34, height: 34)
    }
}
