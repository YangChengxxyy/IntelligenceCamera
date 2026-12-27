import PhotosUI
import SwiftData
import SwiftUI

struct CameraView: View {
    @Query(sort: \AIProviderConfig.createdAt) private var providers: [AIProviderConfig]
    @Query(sort: \PromptPreset.sortOrder) private var presets: [PromptPreset]

    @State private var viewModel = CameraViewModel()
    @State private var selectedPresetID: UUID?
    @State private var isSettingsPresented = false
    @State private var selectedReferenceItem: PhotosPickerItem?

    private var activeProvider: AIProviderConfig? {
        providers.first(where: \.isActive) ?? providers.first
    }

    private var reviewProvider: AIProviderConfig? {
        providers.first(where: \.isReviewDefault) ?? activeProvider
    }

    private var activePreset: PromptPreset? {
        if let id = selectedPresetID, let matched = presets.first(where: { $0.id == id }) {
            return matched
        }
        return presets.first
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 14)
                    .padding(.top, 8)
                    .padding(.bottom, 10)

                viewfinderArea
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .padding(.horizontal, 6)

                bottomControls
                    .padding(.top, 14)
                    .padding(.bottom, 16)
            }
        }
        .task {
            await viewModel.onAppear()
            viewModel.updateExtractionOptions(from: activeProvider)
        }
        .onDisappear {
            viewModel.onDisappear()
        }
        .onChange(of: activeProvider?.id) { _, _ in
            viewModel.updateExtractionOptions(from: activeProvider)
            viewModel.syncAutoLoop(provider: activeProvider, preset: activePreset)
        }
        .onChange(of: selectedPresetID) { _, _ in
            viewModel.syncAutoLoop(provider: activeProvider, preset: activePreset)
        }
        .onChange(of: selectedReferenceItem) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    viewModel.setReferenceImage(image)
                }
            }
        }
        .onChange(of: viewModel.voiceInputService.transcript) { _, newText in
            if !newText.isEmpty {
                viewModel.customQuestion = newText
            }
        }
        .sheet(isPresented: $isSettingsPresented) {
            SettingsView(
                autoIntervalSeconds: $viewModel.autoIntervalSeconds,
                maxAutoRequests: $viewModel.maxAutoRequestsPerSession
            )
        }
        .sheet(isPresented: $viewModel.isReviewSheetPresented) {
            if let image = viewModel.lastCapturedImage {
                PhotoReviewSheet(
                    image: image,
                    guidance: viewModel.postReviewGuidance,
                    isReviewing: viewModel.isReviewingPhoto,
                    reviewModelDisplayName: reviewProvider.map { "\($0.name) (\($0.modelName))" },
                    onRequestReview: {
                        Task {
                            await viewModel.reviewLastPhoto(provider: reviewProvider, preset: activePreset)
                        }
                    }
                )
            }
        }
        .sheet(isPresented: $viewModel.isAskSheetPresented) {
            askAISheet
                .presentationDetents([.height(290)])
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            // Live AI Mode Toggle
            Button {
                viewModel.toggleLiveAIMode(provider: activeProvider, preset: activePreset)
            } label: {
                HStack(spacing: 5) {
                    Circle()
                        .fill(viewModel.isLiveAIModeEnabled ? Color.green : Color.gray)
                        .frame(width: 7, height: 7)
                    Text(viewModel.isLiveAIModeEnabled ? "AI 实时指导" : "AI 手动")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(
                    viewModel.isLiveAIModeEnabled ? Color.green.opacity(0.28) : Color.white.opacity(0.14),
                    in: Capsule()
                )
            }

            Spacer()

            // Reference shot picker
            let hasReferenceImage = viewModel.referenceImage != nil
            PhotosPicker(selection: $selectedReferenceItem, matching: .images) {
                Image(systemName: hasReferenceImage ? "photo.fill.on.rectangle.fill" : "photo.on.rectangle.angled")
                    .font(.subheadline)
                    .foregroundStyle(hasReferenceImage ? .yellow : .white.opacity(0.75))
                    .frame(width: 34, height: 34)
                    .background(Color.white.opacity(0.12), in: Circle())
            }

            // AI Auto-Control toggle (zoom, EV, focus)
            Button {
                viewModel.isAIAutoControlEnabled.toggle()
                HapticService.lightTap()
            } label: {
                Image(systemName: viewModel.isAIAutoControlEnabled ? "wand.and.stars.inverse" : "wand.and.stars")
                    .font(.subheadline)
                    .foregroundStyle(viewModel.isAIAutoControlEnabled ? .cyan : .white.opacity(0.55))
                    .frame(width: 34, height: 34)
                    .background(
                        viewModel.isAIAutoControlEnabled ? Color.cyan.opacity(0.22) : Color.white.opacity(0.12),
                        in: Circle()
                    )
            }

            // Voice toggle
            Button {
                viewModel.isVoiceEnabled.toggle()
            } label: {
                Image(systemName: viewModel.isVoiceEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .font(.subheadline)
                    .foregroundStyle(viewModel.isVoiceEnabled ? .yellow : .white.opacity(0.6))
                    .frame(width: 34, height: 34)
                    .background(Color.white.opacity(0.12), in: Circle())
            }

            // Grid toggle
            Button {
                viewModel.showGrid.toggle()
            } label: {
                Image(systemName: "grid")
                    .font(.subheadline)
                    .foregroundStyle(viewModel.showGrid ? .yellow : .white.opacity(0.6))
                    .frame(width: 34, height: 34)
                    .background(Color.white.opacity(0.12), in: Circle())
            }

            // Settings button
            Button {
                isSettingsPresented = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.subheadline)
                    .foregroundStyle(activeProvider == nil ? .yellow : .white)
                    .frame(width: 34, height: 34)
                    .background(Color.white.opacity(0.12), in: Circle())
            }
        }
    }

    private var viewfinderArea: some View {
        ZStack {
            switch viewModel.authorizationState {
            case .authorized:
                CameraPreviewRepresentable(session: viewModel.cameraService.session) { devicePoint, viewPoint in
                    viewModel.focus(devicePoint: devicePoint, viewPoint: viewPoint)
                }
            case .unavailable:
                VStack(spacing: 12) {
                    Image(systemName: "camera.viewfinder")
                        .font(.system(size: 52))
                        .foregroundStyle(.white.opacity(0.4))
                    Text("模拟器预览模式")
                        .font(.headline)
                        .foregroundStyle(.white.opacity(0.8))
                    Text("真机运行将自动启用 AVFoundation 实时相机\n当前仍可测试 AI 接口配置与分析流程")
                        .font(.caption)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white.opacity(0.5))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(white: 0.12))
            case .denied:
                VStack(spacing: 12) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(.yellow)
                    Text("未授予相机权限")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("请在 iOS 系统设置中允许“智拍相机”访问相机。")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(white: 0.1))
            case .notDetermined:
                ProgressView()
                    .tint(.yellow)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black)
            }

            GridAndLevelOverlay(
                showGrid: viewModel.showGrid,
                rollDegrees: viewModel.motionMonitor.rollDegrees,
                isLevel: viewModel.motionMonitor.isLevel
            )

            // AI visual composition framing box & subject focus target
            CompositionBoxOverlay(
                cropBox: viewModel.latestGuidance?.bestCropBox,
                focusPoint: viewModel.latestGuidance?.focusPoint,
                readyToShoot: viewModel.latestGuidance?.readyToShoot ?? false
            )

            // Reference image translucent overlay for shot imitation
            if let refImage = viewModel.referenceImage {
                Image(uiImage: refImage)
                    .resizable()
                    .scaledToFill()
                    .opacity(viewModel.referenceOpacity)
                    .allowsHitTesting(false)
            }

            if let point = viewModel.focusIndicatorPoint {
                RoundedRectangle(cornerRadius: 4)
                    .stroke(Color.yellow, lineWidth: 1.5)
                    .frame(width: 68, height: 68)
                    .position(point)
                    .allowsHitTesting(false)
            }

            // Capture flash overlay
            Color.white
                .opacity(viewModel.captureFlashOpacity)
                .allowsHitTesting(false)

            // Provider setup banner / Reference opacity bar at top of viewfinder
            VStack(spacing: 8) {
                if activeProvider == nil {
                    Button {
                        isSettingsPresented = true
                    } label: {
                        Label("尚未配置 AI 接口，点此添加 OpenAI / Anthropic", systemImage: "sparkles")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Color.yellow, in: Capsule())
                    }
                }

                if viewModel.referenceImage != nil {
                    HStack(spacing: 10) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.caption)
                            .foregroundStyle(.yellow)
                        Text("参考图")
                            .font(.caption2.bold())
                            .foregroundStyle(.white)
                        Slider(value: $viewModel.referenceOpacity, in: 0.1...0.65)
                            .tint(.yellow)
                        Button {
                            selectedReferenceItem = nil
                            viewModel.clearReferenceImage()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.white.opacity(0.8))
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.horizontal, 16)
                }

                Spacer()
            }
            .padding(.top, 12)

            // AI Guidance HUD pinned to bottom of viewfinder
            VStack {
                Spacer()
                AIGuidanceHUD(
                    guidance: viewModel.latestGuidance,
                    isAnalyzing: viewModel.isAnalyzing,
                    errorMessage: viewModel.errorMessage,
                    autoControlSummary: viewModel.lastAutoControlSummary,
                    onApplyZoom: { viewModel.setZoom($0) },
                    onApplyEV: { viewModel.setEVBias($0) },
                    onZoomToCropBox: { viewModel.zoomToCropBox($0) },
                    onResetCameraControl: { viewModel.resetCameraControl() },
                    onDismissError: { viewModel.errorMessage = nil }
                )
                .padding(.bottom, 14)
            }
        }
    }

    private var bottomControls: some View {
        VStack(spacing: 12) {
            // Thumb-friendly horizontal scene mode selector (like native iOS Camera)
            presetStrip

            // Zoom & EV controls
            HStack(spacing: 10) {
                ForEach([0.5, 1.0, 2.0, 3.0], id: \.self) { factor in
                    let isSelected = abs(viewModel.zoomFactor - factor) < 0.15
                    Button {
                        viewModel.setZoom(factor)
                    } label: {
                        Text(factor == 0.5 ? ".5x" : "\(Int(factor))x")
                            .font(.caption.bold())
                            .foregroundStyle(isSelected ? .yellow : .white)
                            .frame(width: 34, height: 34)
                            .background(
                                isSelected ? Color.white.opacity(0.24) : Color.white.opacity(0.1),
                                in: Circle()
                            )
                    }
                }

                Divider()
                    .frame(height: 18)
                    .background(Color.white.opacity(0.25))

                Button {
                    withAnimation {
                        viewModel.showEVSlider.toggle()
                    }
                } label: {
                    Label(String(format: "%+.1f", viewModel.evBias), systemImage: "sun.max")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(viewModel.showEVSlider || abs(viewModel.evBias) > 0.05 ? .yellow : .white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Color.white.opacity(0.12), in: Capsule())
                }

                Button {
                    viewModel.isAskSheetPresented = true
                } label: {
                    Label("问 AI", systemImage: "sparkles")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color.yellow, in: Capsule())
                }
            }

            if viewModel.showEVSlider {
                HStack(spacing: 10) {
                    Text("-2 EV")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.6))
                    Slider(
                        value: Binding(
                            get: { viewModel.evBias },
                            set: { viewModel.setEVBias($0) }
                        ),
                        in: -2.0...2.0,
                        step: 0.1
                    )
                    .tint(.yellow)
                    Text("+2 EV")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.6))
                }
                .padding(.horizontal, 26)
            }

            // Primary shutter row
            HStack {
                // Last photo thumbnail (tap to open post-shot AI review)
                Button {
                    if viewModel.lastCapturedImage != nil {
                        viewModel.isReviewSheetPresented = true
                    }
                } label: {
                    Group {
                        if let thumb = viewModel.lastCapturedImage {
                            Image(uiImage: thumb)
                                .resizable()
                                .scaledToFill()
                        } else {
                            Color.white.opacity(0.12)
                                .overlay(
                                    Image(systemName: "photo")
                                        .foregroundStyle(.white.opacity(0.45))
                                )
                        }
                    }
                    .frame(width: 50, height: 50)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(Color.white.opacity(0.25), lineWidth: 1)
                    )
                }

                Spacer()

                // Shutter button (glows green when AI says readyToShoot)
                Button {
                    Task { await viewModel.capturePhoto() }
                } label: {
                    ZStack {
                        Circle()
                            .stroke(
                                viewModel.latestGuidance?.readyToShoot == true ? Color.green : Color.white,
                                lineWidth: 4
                            )
                            .frame(width: 74, height: 74)
                        Circle()
                            .fill(Color.white)
                            .frame(width: 62, height: 62)
                    }
                }

                Spacer()

                // Flip camera
                Button {
                    Task { await viewModel.switchCamera() }
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath.camera.fill")
                        .font(.title3)
                        .foregroundStyle(.white)
                        .frame(width: 50, height: 50)
                        .background(Color.white.opacity(0.14), in: Circle())
                }
            }
            .padding(.horizontal, 28)
        }
    }

    private var presetStrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(presets) { preset in
                        let isSelected = (preset.id == activePreset?.id)
                        Button {
                            selectedPresetID = preset.id
                            HapticService.lightTap()
                            withAnimation(.easeInOut(duration: 0.2)) {
                                proxy.scrollTo(preset.id, anchor: .center)
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: preset.icon)
                                    .font(.caption)
                                Text(preset.name)
                                    .font(.subheadline.weight(isSelected ? .bold : .medium))
                            }
                            .foregroundStyle(isSelected ? .black : .white.opacity(0.8))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(
                                isSelected ? Color.yellow : Color.white.opacity(0.12),
                                in: Capsule()
                            )
                        }
                        .buttonStyle(.plain)
                        .id(preset.id)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private var askAISheet: some View {
        NavigationStack {
            VStack(spacing: 14) {
                HStack(spacing: 8) {
                    TextField("可选：输入或语音说出问题（如“怎么拍显腿长？”）", text: $viewModel.customQuestion)
                        .textFieldStyle(.roundedBorder)

                    Button {
                        Task {
                            await viewModel.voiceInputService.toggleRecording()
                        }
                    } label: {
                        Image(systemName: viewModel.voiceInputService.isRecording ? "stop.circle.fill" : "mic.circle.fill")
                            .font(.title2)
                            .foregroundStyle(viewModel.voiceInputService.isRecording ? .red : .yellow)
                    }
                }

                if viewModel.voiceInputService.isRecording {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(.red)
                            .frame(width: 8, height: 8)
                        Text("正在聆听中，说完点击红色停止...")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                } else if let voiceError = viewModel.voiceInputService.errorMessage {
                    Text(voiceError)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if viewModel.referenceImage != nil {
                    Label("已启用参考图对比模式，将结合参考图给出复刻指导", systemImage: "photo.fill.on.rectangle.fill")
                        .font(.caption)
                        .foregroundStyle(.yellow)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                HStack(spacing: 10) {
                    Button("直接分析当前构图") {
                        viewModel.voiceInputService.stopRecording()
                        viewModel.isAskSheetPresented = false
                        Task {
                            await viewModel.analyzeOnce(provider: activeProvider, preset: activePreset, question: nil)
                        }
                    }
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity)

                    Button("带问题分析") {
                        viewModel.voiceInputService.stopRecording()
                        let q = viewModel.customQuestion
                        viewModel.customQuestion = ""
                        viewModel.isAskSheetPresented = false
                        Task {
                            await viewModel.analyzeOnce(provider: activeProvider, preset: activePreset, question: q)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.yellow)
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                }
            }
            .padding()
            .navigationTitle("AI 拍摄指导")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") {
                        viewModel.voiceInputService.stopRecording()
                        viewModel.isAskSheetPresented = false
                    }
                }
            }
        }
    }
}
