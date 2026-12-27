import SwiftData
import SwiftUI

struct ProviderEditView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var existingProviders: [AIProviderConfig]

    let editingConfig: AIProviderConfig?

    @State private var name: String = ""
    @State private var protocolType: AIProtocolType = .openAI
    @State private var baseURL: String = AIProtocolType.openAI.defaultBaseURL
    @State private var modelName: String = AIProtocolType.openAI.defaultModelName
    @State private var apiKey: String = ""
    @State private var maxTokens: Int = 1024
    @State private var imageMaxDimension: Int = 512
    @State private var jpegQuality: Double = 0.65
    @State private var timeoutSeconds: Double = 15

    @State private var isTesting = false
    @State private var testStatusMessage: String?
    @State private var testSucceeded = false

    init(editingConfig: AIProviderConfig? = nil) {
        self.editingConfig = editingConfig
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("基础信息") {
                    TextField("配置名称（如：GPT-4o mini / Claude Haiku）", text: $name)

                    Picker("接口协议", selection: $protocolType) {
                        ForEach(AIProtocolType.allCases) { type in
                            Text(type.displayName).tag(type)
                        }
                    }
                    .onChange(of: protocolType) { oldVal, newVal in
                        if baseURL.isEmpty || baseURL == oldVal.defaultBaseURL {
                            baseURL = newVal.defaultBaseURL
                        }
                        if modelName.isEmpty || modelName == oldVal.defaultModelName {
                            modelName = newVal.defaultModelName
                        }
                    }
                }

                Section {
                    TextField("Base URL", text: $baseURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)

                    TextField("Model Name", text: $modelName)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    SecureField("API Key（安全存储于系统 Keychain）", text: $apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("接口连接")
                } footer: {
                    Text(protocolType.baseURLHint)
                }

                Section("图像压缩与性能") {
                    Picker("上传分辨率（长边）", selection: $imageMaxDimension) {
                        Text("384 px（极速省流）").tag(384)
                        Text("512 px（推荐平衡）").tag(512)
                        Text("768 px（高清细节）").tag(768)
                        Text("1024 px（精细分析）").tag(1024)
                    }

                    VStack(alignment: .leading) {
                        HStack {
                            Text("JPEG 压缩质量")
                            Spacer()
                            Text("\(Int(jpegQuality * 100))%")
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $jpegQuality, in: 0.4...0.9, step: 0.05)
                    }

                    Stepper("Max Tokens：\(maxTokens)", value: $maxTokens, in: 256...4096, step: 128)
                    Stepper("超时时间：\(Int(timeoutSeconds)) 秒", value: $timeoutSeconds, in: 5...60, step: 5)
                }

                Section("连通性与视觉能力测试") {
                    Button {
                        Task { await runConnectionTest() }
                    } label: {
                        HStack {
                            if isTesting {
                                ProgressView()
                                    .padding(.trailing, 6)
                            }
                            Text(isTesting ? "正在发送测试图验证..." : "测试接口（含视觉多模态检测）")
                        }
                    }
                    .disabled(isTesting || baseURL.isEmpty || modelName.isEmpty)

                    if let testStatusMessage {
                        Text(testStatusMessage)
                            .font(.caption)
                            .foregroundStyle(testSucceeded ? .green : .red)
                    }
                }
            }
            .navigationTitle(editingConfig == nil ? "添加 AI 接口" : "编辑 AI 接口")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { saveConfig() }
                        .disabled(baseURL.trimmingCharacters(in: .whitespaces).isEmpty || modelName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                loadInitialValues()
            }
        }
    }

    private func loadInitialValues() {
        guard let config = editingConfig else { return }
        name = config.name
        protocolType = config.protocolType
        baseURL = config.baseURL
        modelName = config.modelName
        apiKey = KeychainStore.read(for: config.id)
        maxTokens = config.maxTokens
        imageMaxDimension = config.imageMaxDimension
        jpegQuality = config.jpegQuality
        timeoutSeconds = config.timeoutSeconds
    }

    private func makeCurrentSnapshot() -> AIProviderSnapshot {
        AIProviderSnapshot(
            id: editingConfig?.id ?? UUID(),
            name: name.isEmpty ? modelName : name,
            protocolType: protocolType,
            baseURL: baseURL.trimmingCharacters(in: .whitespacesAndNewlines),
            modelName: modelName.trimmingCharacters(in: .whitespacesAndNewlines),
            apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines),
            maxTokens: maxTokens,
            imageMaxDimension: imageMaxDimension,
            jpegQuality: jpegQuality,
            timeoutSeconds: timeoutSeconds
        )
    }

    private func runConnectionTest() async {
        isTesting = true
        testStatusMessage = nil
        let provider = AIProviderFactory.makeProvider(for: makeCurrentSnapshot())
        do {
            let reply = try await provider.testConnection()
            testSucceeded = true
            testStatusMessage = reply
        } catch {
            testSucceeded = false
            testStatusMessage = error.localizedDescription
        }
        isTesting = false
    }

    private func saveConfig() {
        let finalName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = finalName.isEmpty ? modelName.trimmingCharacters(in: .whitespacesAndNewlines) : finalName

        if let existing = editingConfig {
            existing.name = resolvedName
            existing.protocolType = protocolType
            existing.baseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            existing.modelName = modelName.trimmingCharacters(in: .whitespacesAndNewlines)
            existing.maxTokens = maxTokens
            existing.imageMaxDimension = imageMaxDimension
            existing.jpegQuality = jpegQuality
            existing.timeoutSeconds = timeoutSeconds
            try? KeychainStore.save(apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines), for: existing.id)
        } else {
            let shouldActivate = existingProviders.isEmpty
            let newConfig = AIProviderConfig(
                name: resolvedName,
                protocolType: protocolType,
                baseURL: baseURL.trimmingCharacters(in: .whitespacesAndNewlines),
                modelName: modelName.trimmingCharacters(in: .whitespacesAndNewlines),
                maxTokens: maxTokens,
                imageMaxDimension: imageMaxDimension,
                jpegQuality: jpegQuality,
                timeoutSeconds: timeoutSeconds,
                isActive: shouldActivate,
                isReviewDefault: shouldActivate
            )
            modelContext.insert(newConfig)
            try? KeychainStore.save(apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines), for: newConfig.id)
        }

        try? modelContext.save()
        dismiss()
    }
}
