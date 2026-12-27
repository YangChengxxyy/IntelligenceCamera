import PhotosUI
import SwiftData
import SwiftUI

struct CameraView: View {
    @Query(sort: \AIProviderConfig.createdAt) private var providers: [AIProviderConfig]
    @Query(sort: \PromptPreset.sortOrder) private var presets: [PromptPreset]

    @State private var viewModel = CameraViewModel()
    @State private var selectedPresetID: UUID?
    @State private var isSettingsPresented = false
    @State private var isToolsExpanded = false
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
                    .padding(.top, 6)
                    .padding(.bottom, 8)

                viewfinderArea
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .padding(.horizontal, 4)

                bottomControls
                    .padding(.top, 10)
                    .padding(.bottom, 12)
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

    // Minimalist 3-item top bar; secondary controls live in the collapsible tools drawer
    private var topBar: some View {
        HStack {
            // Left: Live AI Mode Toggle
            Button {
                viewModel.toggleLiveAIMode(provider: activeProvider, preset: activePreset)
            } label: {
                HStack(spacing: 5) {
                    Circle()
                        .fill(viewModel.isLiveAIModeEnabled ? Color.green : Color.gray)
                        .frame(width: 6, height: 6)
                    Text(viewModel.isLiveAIModeEnabled ? "AI 实时" : "AI 手动")
                        .font(.caption2.weight(.semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    viewModel.isLiveAIModeEnabled ? Color.green.opacity(0.28) : Color.white.opacity(0.14),
                    in: Capsule()
                )
            }

            Spacer()

            // Center: Collapsible Tools Drawer Toggle
            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    isToolsExpanded.toggle()
                }
                HapticService.lightTap()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: isToolsExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                    Text("参数")
                        .font(.caption2.weight(.semibold))
                    if abs(viewModel.evBias) > 0.05 || viewModel.referenceImage != nil {
                        Circle()
                            .fill(Color.yellow)
                            .frame(width: 5, height: 5)
                    }
                }
                .foregroundStyle(isToolsExpanded ? .black : .white.opacity(0.85))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(isToolsExpanded ? Color.yellow : Color.white.opacity(0.14), in: Capsule())
            }

            Spacer()

            // Right: Settings button
            Button {
                isSettingsPresented = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.caption)
                    .foregroundStyle(activeProvider == nil ? .yellow : .white.opacity(0.85))
                    .frame(width: 30, height: 30)
                    .background(Color.white.opacity(0.14), in: Circle())
            }
        }
    }

    // Collapsible floating parameter drawer tucked neatly inside top of viewfinder
    private var collapsibleToolsDrawer: some View {
        let hasReferenceImage = viewModel.referenceImage != nil
        return VStack(spacing: 10) {
            HStack(spacing: 12) {
                toolToggleButton(
                    title: "AI 控镜",
                    icon: viewModel.isAIAutoControlEnabled ? "wand.and.stars.inverse" : "wand.and.stars",
                    isActive: viewModel.isAIAutoControlEnabled,
                    activeColor: .cyan
                ) {
                    viewModel.isAIAutoControlEnabled.toggle()
                    HapticService.lightTap()
                }

                toolToggleButton(
                    title: "姿势框",
                    icon: "figure.stand",
                    isActive: viewModel.isPoseWireframeEnabled,
                    activeColor: .yellow
                ) {
                    viewModel.togglePoseWireframeFeature()
                }

                toolToggleButton(
                    title: "语音",
                    icon: viewModel.isVoiceEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill",
                    isActive: viewModel.isVoiceEnabled,
                    activeColor: .yellow
                ) {
                    viewModel.isVoiceEnabled.toggle()
                    HapticService.lightTap()
                }

                toolToggleButton(
                    title: "网格",
                    icon: "grid",
                    isActive: viewModel.showGrid,
                    activeColor: .yellow
                ) {
                    viewModel.showGrid.toggle()
                    HapticService.lightTap()
                }

                PhotosPicker(selection: $selectedReferenceItem, matching: .images) {
                    VStack(spacing: 4) {
                        Image(systemName: hasReferenceImage ? "photo.fill.on.rectangle.fill" : "photo.on.rectangle.angled")
                            .font(.subheadline)
                            .foregroundStyle(hasReferenceImage ? .black : .white)
                            .frame(width: 36, height: 36)
                            .background(hasReferenceImage ? Color.yellow : Color.white.opacity(0.15), in: Circle())
                        Text("参考图")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }
            }

            // Compact EV exposure slider
            HStack(spacing: 8) {
                Image(systemName: "sun.max")
                    .font(.caption2)
                    .foregroundStyle(abs(viewModel.evBias) > 0.05 ? .yellow : .white.opacity(0.7))
                Text(String(format: "%+.1f EV", viewModel.evBias))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.white)
                    .frame(width: 48, alignment: .leading)
                Slider(
                    value: Binding(
                        get: { viewModel.evBias },
                        set: { viewModel.setEVBias($0) }
                    ),
                    in: -2.0...2.0,
                    step: 0.1
                )
                .tint(.yellow)
                if abs(viewModel.evBias) > 0.05 {
                    Button("归零") {
                        viewModel.setEVBias(0.0)
                    }
                    .font(.caption2.bold())
                    .foregroundStyle(.yellow)
                }
            }
            .padding(.horizontal, 4)

            // Reference image opacity slider when active
            if viewModel.referenceImage != nil {
                HStack(spacing: 8) {
                    Text("参考图透明度")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.85))
                    Slider(value: $viewModel.referenceOpacity, in: 0.1...0.65)
                        .tint(.yellow)
                    Button("清除") {
                        selectedReferenceItem = nil
                        viewModel.clearReferenceImage()
                    }
                    .font(.caption2.bold())
                    .foregroundStyle(.red)
                }
                .padding(.horizontal, 4)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.white.opacity(0.14), lineWidth: 1)
        )
        .padding(.horizontal, 12)
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    private func toolToggleButton(
        title: String,
        icon: String,
        isActive: Bool,
        activeColor: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.subheadline)
                    .foregroundStyle(isActive ? .black : .white)
                    .frame(width: 36, height: 36)
                    .background(isActive ? activeColor : Color.white.opacity(0.15), in: Circle())
                Text(title)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
        .buttonStyle(.plain)
    }

    private var viewfinderArea: some View {
        ZStack {
            switch viewModel.authorizationState {
            case .authorized:
                CameraPreviewRepresentable(session: viewModel.cameraService.session) { devicePoint, viewPoint in
                    if isToolsExpanded {
                        withAnimation(.easeOut(duration: 0.2)) {
                            isToolsExpanded = false
                        }
                    }
                    viewModel.focus(devicePoint: devicePoint, viewPoint: viewPoint)
                }
            case .unavailable:
                VStack(spacing: 10) {
                    Image(systemName: "camera.viewfinder")
                        .font(.system(size: 46))
                        .foregroundStyle(.white.opacity(0.4))
                    Text("模拟器预览模式")
                        .font(.subheadline.bold())
                        .foregroundStyle(.white.opacity(0.8))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(white: 0.12))
            case .denied:
                VStack(spacing: 10) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 40))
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

            // Model pose wireframe overlay (auto-triggers when person detected or AI recommends pose)
            if viewModel.isPoseWireframeEnabled && viewModel.activePoseID != .none {
                PoseWireframeOverlay(
                    poseID: viewModel.activePoseID,
                    modelTip: viewModel.activePoseModelTip,
                    anchorBox: viewModel.activePoseAnchorBox,
                    onNextPose: { viewModel.cycleNextPose() },
                    onDismiss: { viewModel.dismissPoseWireframe() }
                )
            }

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
                    .frame(width: 60, height: 60)
                    .position(point)
                    .allowsHitTesting(false)
            }

            // Capture flash overlay
            Color.white
                .opacity(viewModel.captureFlashOpacity)
                .allowsHitTesting(false)

            // Top overlay: Setup prompt OR Collapsible Tools Drawer
            VStack(spacing: 8) {
                if activeProvider == nil {
                    Button {
                        isSettingsPresented = true
                    } label: {
                        Label("点此配置 OpenAI / Anthropic 接口", systemImage: "sparkles")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.yellow, in: Capsule())
                    }
                }

                if isToolsExpanded {
                    collapsibleToolsDrawer
                }

                Spacer()
            }
            .padding(.top, 10)

            // Compact AI Guidance HUD pinned to bottom of viewfinder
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
                .padding(.bottom, 10)
            }
        }
    }

    private var bottomControls: some View {
        VStack(spacing: 10) {
            // Compact Zoom + Ask AI row
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    ForEach([0.5, 1.0, 2.0, 3.0], id: \.self) { factor in
                        let isSelected = abs(viewModel.zoomFactor - factor) < 0.15
                        Button {
                            viewModel.setZoom(factor)
                        } label: {
                            Text(factor == 0.5 ? ".5" : "\(Int(factor))x")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(isSelected ? .yellow : .white.opacity(0.8))
                                .frame(width: 28, height: 28)
                                .background(
                                    isSelected ? Color.white.opacity(0.22) : Color.clear,
                                    in: Circle()
                                )
                        }
                    }
                }
                .padding(.horizontal, 5)
                .padding(.vertical, 3)
                .background(Color.white.opacity(0.1), in: Capsule())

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

            // Native-style lightweight scene mode text strip
            presetStrip

            // Primary shutter row
            HStack {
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
                                        .font(.subheadline)
                                        .foregroundStyle(.white.opacity(0.45))
                                )
                        }
                    }
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9)
                            .stroke(Color.white.opacity(0.22), lineWidth: 1)
                    )
                }

                Spacer()

                Button {
                    Task { await viewModel.capturePhoto() }
                } label: {
                    ZStack {
                        Circle()
                            .stroke(
                                viewModel.latestGuidance?.readyToShoot == true ? Color.green : Color.white,
                                lineWidth: 3.5
                            )
                            .frame(width: 68, height: 68)
                        Circle()
                            .fill(Color.white)
                            .frame(width: 56, height: 56)
                    }
                }

                Spacer()

                Button {
                    Task { await viewModel.switchCamera() }
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath.camera.fill")
                        .font(.body)
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(Color.white.opacity(0.14), in: Circle())
                }
            }
            .padding(.horizontal, 30)
        }
    }

    private var presetStrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 18) {
                    ForEach(presets) { preset in
                        let isSelected = (preset.id == activePreset?.id)
                        Button {
                            selectedPresetID = preset.id
                            HapticService.lightTap()
                            withAnimation(.easeInOut(duration: 0.2)) {
                                proxy.scrollTo(preset.id, anchor: .center)
                            }
                        } label: {
                            VStack(spacing: 3) {
                                Text(preset.name)
                                    .font(.caption.weight(isSelected ? .bold : .medium))
                                    .foregroundStyle(isSelected ? .yellow : .white.opacity(0.65))
                                Circle()
                                    .fill(isSelected ? Color.yellow : Color.clear)
                                    .frame(width: 4, height: 4)
                            }
                            .padding(.vertical, 2)
                            .padding(.horizontal, 4)
                        }
                        .buttonStyle(.plain)
                        .id(preset.id)
                    }
                }
                .padding(.horizontal, 24)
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
