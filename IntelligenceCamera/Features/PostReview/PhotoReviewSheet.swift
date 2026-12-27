import SwiftUI
import UIKit

struct PhotoReviewSheet: View {
    let image: UIImage
    let guidance: GuidanceResult?
    let isReviewing: Bool
    let reviewModelDisplayName: String?
    let onRequestReview: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .frame(maxHeight: 420)

                    if isReviewing {
                        HStack(spacing: 10) {
                            ProgressView()
                                .tint(.yellow)
                            Text("AI 正在质检成片（构图/光线/清晰度）...")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding()
                    } else if let guidance {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Label("综合评分：\(guidance.score) / 100", systemImage: guidance.readyToShoot ? "checkmark.seal.fill" : "sparkles")
                                    .font(.headline)
                                    .foregroundStyle(guidance.readyToShoot ? .green : .yellow)
                                Spacer()
                                Text("\(guidance.latencyMs) ms")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Text(guidance.speechTip)
                                .font(.body)

                            if !guidance.issues.isEmpty {
                                Divider()
                                Text("改进建议")
                                    .font(.caption.bold())
                                    .foregroundStyle(.secondary)
                                ForEach(guidance.issues, id: \.self) { issue in
                                    Label(issue, systemImage: "info.circle")
                                        .font(.subheadline)
                                        .foregroundStyle(.primary)
                                }
                            }
                        }
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                    }

                    Button {
                        onRequestReview()
                    } label: {
                        Label(guidance == nil ? "AI 复盘这张照片" : "重新分析成片", systemImage: "wand.and.stars")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.yellow)
                    .foregroundStyle(.black)
                    .disabled(isReviewing || reviewModelDisplayName == nil)

                    if let reviewModelDisplayName {
                        Label("当前拍后复盘模型：\(reviewModelDisplayName)", systemImage: "sparkles")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("请先在设置中配置 OpenAI 或 Anthropic 接口以启用 AI 复盘。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding()
            }
            .navigationTitle("拍后复盘")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}
