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
        let descriptor = FetchDescriptor<PromptPreset>()
        let existingCount = (try? context.fetchCount(descriptor)) ?? 0
        if existingCount == 0 {
            for preset in PromptPreset.defaultPresets {
                context.insert(preset)
            }
            try? context.save()
        }
    }
}
