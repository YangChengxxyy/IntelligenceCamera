import SwiftData
import SwiftUI

struct ProviderListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \AIProviderConfig.createdAt) private var providers: [AIProviderConfig]

    @State private var isAdding = false
    @State private var editingConfig: AIProviderConfig?

    var body: some View {
        List {
            if providers.isEmpty {
                ContentUnavailableView(
                    "尚未添加 AI 接口",
                    systemImage: "network.slash",
                    description: Text("支持任意 OpenAI 兼容接口（含本地 Ollama/vLLM）或 Anthropic 原生接口。")
                )
            } else {
                ForEach(providers) { provider in
                    HStack(spacing: 12) {
                        Button {
                            activate(provider)
                        } label: {
                            Image(systemName: provider.isActive ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(provider.isActive ? .yellow : .secondary)
                        }
                        .buttonStyle(.plain)

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(provider.name)
                                    .font(.headline)
                                Text(provider.protocolType == .openAI ? "OpenAI" : "Anthropic")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.yellow.opacity(0.2), in: Capsule())
                                    .foregroundStyle(.yellow)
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
                    .padding(.vertical, 4)
                }
                .onDelete(perform: deleteProviders)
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

    private func activate(_ target: AIProviderConfig) {
        for item in providers {
            item.isActive = (item.id == target.id)
        }
        try? modelContext.save()
    }

    private func deleteProviders(at offsets: IndexSet) {
        for index in offsets {
            let item = providers[index]
            KeychainStore.delete(for: item.id)
            modelContext.delete(item)
        }
        if let first = providers.first, !providers.contains(where: \.isActive) {
            first.isActive = true
        }
        try? modelContext.save()
    }
}
