import SwiftData
import SwiftUI

struct ProviderListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \AIProviderConfig.createdAt) private var providers: [AIProviderConfig]

    @State private var isAdding = false
    @State private var editingConfig: AIProviderConfig?

    private var liveProviderID: UUID? {
        (providers.first(where: \.isActive) ?? providers.first)?.id
    }

    private var reviewProviderID: UUID? {
        (providers.first(where: \.isReviewDefault) ?? providers.first(where: \.isActive) ?? providers.first)?.id
    }

    var body: some View {
        List {
            if providers.isEmpty {
                ContentUnavailableView(
                    "尚未添加 AI 接口",
                    systemImage: "network.slash",
                    description: Text("支持任意 OpenAI 兼容接口（含本地 Ollama/vLLM）或 Anthropic 原生接口。可分别指定高速实时模型与旗舰拍后复盘模型。")
                )
            } else {
                Section {
                    ForEach(providers) { provider in
                        let isLive = (provider.id == liveProviderID)
                        let isReview = (provider.id == reviewProviderID)

                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(provider.name)
                                            .font(.headline)
                                        Text(provider.protocolType == .openAI ? "OpenAI" : "Anthropic")
                                            .font(.caption2.bold())
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.white.opacity(0.14), in: Capsule())
                                            .foregroundStyle(.secondary)
                                    }
                                    Text(provider.modelName)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Text(provider.baseURL)
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                Button("编辑") {
                                    editingConfig = provider
                                }
                                .font(.caption)
                                .buttonStyle(.bordered)
                            }

                            // Dual-model role assignment buttons
                            HStack(spacing: 8) {
                                Button {
                                    setLiveProvider(provider)
                                } label: {
                                    Label(isLive ? "实时指导（当前）" : "设为实时指导", systemImage: isLive ? "bolt.fill" : "bolt")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(isLive ? .black : .yellow)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(isLive ? Color.yellow : Color.yellow.opacity(0.15), in: Capsule())
                                }
                                .buttonStyle(.plain)

                                Button {
                                    setReviewProvider(provider)
                                } label: {
                                    Label(isReview ? "拍后复盘（当前）" : "设为拍后复盘", systemImage: isReview ? "sparkles" : "wand.and.stars")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(isReview ? .white : .purple)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(isReview ? Color.purple : Color.purple.opacity(0.18), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .onDelete(perform: deleteProviders)
                } footer: {
                    Text("推荐分工：实时指导使用低延迟高性价比模型（如 gpt-4o-mini / claude-3-5-haiku），拍后复盘使用高精旗舰模型（如 gpt-4o / claude-sonnet-4）。")
                }
            }
        }
        .navigationTitle("自定义 AI 接口")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    isAdding = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(isPresented: $isAdding) {
            ProviderEditView()
        }
        .sheet(item: $editingConfig) { config in
            ProviderEditView(editingConfig: config)
        }
    }

    private func setLiveProvider(_ target: AIProviderConfig) {
        for item in providers {
            item.isActive = (item.id == target.id)
        }
        try? modelContext.save()
    }

    private func setReviewProvider(_ target: AIProviderConfig) {
        for item in providers {
            item.isReviewDefault = (item.id == target.id)
        }
        try? modelContext.save()
    }

    private func deleteProviders(at offsets: IndexSet) {
        for index in offsets {
            let item = providers[index]
            KeychainStore.delete(for: item.id)
            modelContext.delete(item)
        }
        let remaining = providers.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
        if let first = remaining.first {
            if !remaining.contains(where: \.isActive) {
                first.isActive = true
            }
            if !remaining.contains(where: \.isReviewDefault) {
                first.isReviewDefault = true
            }
        }
        try? modelContext.save()
    }
}
