import SwiftData
import SwiftUI

@main
struct IntelligenceCameraApp: App {
    let modelContainer: ModelContainer

    init() {
        do {
            let schema = Schema([
                AIProviderConfig.self,
                PromptPreset.self
            ])
            let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
            modelContainer = try ModelContainer(for: schema, configurations: [config])
            Self.seedInitialDataIfNeeded(context: modelContainer.mainContext)
        } catch {
            fatalError("Failed to initialize SwiftData ModelContainer: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            CameraView()
                .preferredColorScheme(.dark)
        }
        .modelContainer(modelContainer)
    }

    @MainActor
    private static func seedInitialDataIfNeeded(context: ModelContext) {
        let descriptor = FetchDescriptor<PromptPreset>(sortBy: [SortDescriptor(\.sortOrder)])
        let existing = (try? context.fetch(descriptor)) ?? []
        if existing.isEmpty {
            for preset in PromptPreset.defaultPresets {
                context.insert(preset)
            }
            try? context.save()
            return
        }

        // Sync built-in presets with latest professional prompts while preserving user custom presets.
        var didChange = false
        let renameMap: [String: String] = [
            "人像显瘦/显高": "人像",
            "美食探店": "美食",
            "风景与建筑": "风景",
            "日常通用构图": "通用"
        ]
        let latestBuiltInByName = Dictionary(uniqueKeysWithValues: PromptPreset.defaultPresets.map { ($0.name, $0) })

        for item in existing where item.isBuiltIn {
            if let shortName = renameMap[item.name] {
                item.name = shortName
                didChange = true
            }
            if let latest = latestBuiltInByName[item.name],
               item.systemPrompt != latest.systemPrompt {
                item.systemPrompt = latest.systemPrompt
                item.sortOrder = latest.sortOrder
                didChange = true
            }
        }
        if !existing.contains(where: { $0.name == "智能" }) {
            let autoPreset = PromptPreset.defaultPresets[0]
            autoPreset.sortOrder = 0
            context.insert(autoPreset)
            didChange = true
        }
        if didChange {
            try? context.save()
        }

        // Upgrade legacy provider configs whose maxTokens/timeout were too small for reasoning VLMs.
        let providerDescriptor = FetchDescriptor<AIProviderConfig>()
        if let providers = try? context.fetch(providerDescriptor) {
            var providerUpdated = false
            for provider in providers {
                if provider.maxTokens < 1024 {
                    provider.maxTokens = 1024
                    providerUpdated = true
                }
                if provider.timeoutSeconds < 25 {
                    provider.timeoutSeconds = 30
                    providerUpdated = true
                }
            }
            if providerUpdated {
                try? context.save()
            }
        }
    }
}
