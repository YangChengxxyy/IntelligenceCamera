import SwiftData
import SwiftUI

struct PromptPresetListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \PromptPreset.sortOrder) private var presets: [PromptPreset]

    @State private var isAdding = false
    @State private var editingPreset: PromptPreset?

    var body: some View {
        List {
            ForEach(presets) { preset in
                Button {
                    editingPreset = preset
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: preset.icon)
                            .foregroundStyle(.yellow)
                            .frame(width: 26)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(preset.name)
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text(preset.systemPrompt)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            .onDelete(perform: deletePresets)
        }
        .navigationTitle("拍摄场景模板")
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
            PromptPresetEditView(preset: nil, nextOrder: (presets.last?.sortOrder ?? 0) + 1)
        }
        .sheet(item: $editingPreset) { preset in
            PromptPresetEditView(preset: preset, nextOrder: preset.sortOrder)
        }
    }

    private func deletePresets(at offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(presets[index])
        }
        try? modelContext.save()
    }
}

private struct PromptPresetEditView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let preset: PromptPreset?
    let nextOrder: Int

    @State private var name: String = ""
    @State private var icon: String = "sparkles"
    @State private var systemPrompt: String = ""

    private let iconOptions = [
        "sparkles", "person.crop.rectangle", "fork.knife",
        "building.2", "camera.viewfinder", "moon.stars", "pawprint", "car"
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("模板名称与图标") {
                    TextField("例如：夜景人像 / 宠物抓拍", text: $name)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(iconOptions, id: \.self) { item in
                                Button {
                                    icon = item
                                } label: {
                                    Image(systemName: item)
                                        .font(.title3)
                                        .foregroundStyle(icon == item ? .black : .white)
                                        .frame(width: 38, height: 38)
                                        .background(icon == item ? Color.yellow : Color.white.opacity(0.14), in: Circle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section {
                    TextEditor(text: $systemPrompt)
                        .frame(minHeight: 160)
                } header: {
                    Text("System Prompt（指导风格）")
                } footer: {
                    Text("应用会自动追加结构化 JSON 输出格式约束，您只需专注于描述摄影风格与构图关注点。")
                }
            }
            .navigationTitle(preset == nil ? "新建场景模板" : "编辑场景模板")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        save()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || systemPrompt.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let preset {
                    name = preset.name
                    icon = preset.icon
                    systemPrompt = preset.systemPrompt
                }
            }
        }
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPrompt = systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if let preset {
            preset.name = trimmedName
            preset.icon = icon
            preset.systemPrompt = trimmedPrompt
        } else {
            let newPreset = PromptPreset(
                name: trimmedName,
                icon: icon,
                systemPrompt: trimmedPrompt,
                isBuiltIn: false,
                sortOrder: nextOrder
            )
            modelContext.insert(newPreset)
        }
        try? modelContext.save()
        dismiss()
    }
}
