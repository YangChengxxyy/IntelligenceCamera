import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \AIProviderConfig.createdAt) private var providers: [AIProviderConfig]

    @Binding var autoIntervalSeconds: Double
    @Binding var maxAutoRequests: Int

    private var liveProvider: AIProviderConfig? {
        providers.first(where: \.isActive) ?? providers.first
    }

    private var reviewProvider: AIProviderConfig? {
        providers.first(where: \.isReviewDefault) ?? liveProvider
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink {
                        ProviderListView()
                    } label: {
                        HStack {
                            Label("自定义接口配置", systemImage: "cpu")
                            Spacer()
                            Text(providers.isEmpty ? "未配置" : "\(providers.count) 个接口")
                                .foregroundStyle(providers.isEmpty ? .yellow : .secondary)
                        }
                    }

                    if let live = liveProvider {
                        HStack {
                            Label("实时指导（高速）", systemImage: "bolt.fill")
                                .foregroundStyle(.yellow)
                            Spacer()
                            Text("\(live.name) · \(live.modelName)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }

                    if let review = reviewProvider {
                        HStack {
                            Label("拍后复盘（旗舰）", systemImage: "sparkles")
                                .foregroundStyle(.purple)
                            Spacer()
                            Text("\(review.name) · \(review.modelName)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }

                    NavigationLink {
                        PromptPresetListView()
                    } label: {
                        Label("拍摄场景 Prompt 模板", systemImage: "text.bubble")
                    }
                } header: {
                    Text("AI 接口与双模型分工")
                } footer: {
                    Text("可在“自定义接口配置”中分别为实时构图与拍后复盘指定不同的 OpenAI 或 Anthropic 模型。")
                }

                Section {
                    VStack(alignment: .leading) {
                        HStack {
                            Text("实时指导触发间隔")
                            Spacer()
                            Text("\(Int(autoIntervalSeconds)) 秒")
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $autoIntervalSeconds, in: 2...10, step: 1)
                    }

                    Stepper("单次会话自动分析上限：\(maxAutoRequests) 次", value: $maxAutoRequests, in: 5...100, step: 5)
                } header: {
                    Text("实时辅助与成本保护")
                } footer: {
                    Text("开启“AI 实时指导”时，仅在手机手持稳定且达到间隔时间后才会发送低分辨率预览帧，防止无谓消耗 Token。")
                }

                Section("隐私说明") {
                    Text("您的 API Key 仅加密保存在本机 iOS Keychain 中；取景画面仅在您主动触发或开启 AI 实时指导时直接发送至您自行配置的接口地址，本应用不包含任何中转服务器。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}
