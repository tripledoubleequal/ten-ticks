import SwiftUI
import AudioToolbox
import AVFoundation

struct TrainingTimerView: View {
    let plan: TrainingPlan
    let adjustment: PlanAdjustment
    let steps: [ExpandedStep]

    @Environment(\.presentationMode) var presentationMode
    @EnvironmentObject var profileStore: UserProfileStore

    @State private var currentIndex: Int = 0
    @State private var stepRemaining: Double
    @State private var isRunning: Bool = false
    @State private var stepEndDate: Date? = nil
    @State private var showEndConfirm = false
    @State private var showFinishAlert = false
    @State private var finishMessage = ""
    @State private var finishElapsed: Int = 0
    @State private var showShareSheet = false

    // 播报状态
    @State private var lastSpokenActionSecond: Int? = nil   // 动作倒数：3/2/1 已播报到第几秒
    @State private var hasAnnouncedRestEnd = false          // 本段休息是否已播报结束提示
    @State private var hasBeepedShortRest = false           // 短休息（<3 秒）是否已蜂鸣

    // 语音提前量补偿（秒）：让播报与屏幕秒数对齐
    private let speechLeadTime: TimeInterval = 0.25

    let timer = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()

    init(plan: TrainingPlan, adjustment: PlanAdjustment) {
        self.plan = plan
        self.adjustment = adjustment
        let expanded = plan.expandedSteps(adjustment: adjustment)
        self.steps = expanded
        _stepRemaining = State(initialValue: Double(expanded.first?.duration ?? 0))
    }

    var body: some View {
        ZStack {
            profileStore.currentTheme.background.ignoresSafeArea()

            if UIImage(named: "RockTexture") != nil {
                Image("RockTexture")
                    .resizable()
                    .scaledToFill()
                    .opacity(0.06)
                    .ignoresSafeArea()
            }

            VStack(spacing: 20) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(plan.name)
                            .font(.headline)
                            .foregroundColor(profileStore.currentTheme.textPrimary)
                        if let step = currentStep {
                            Text("第\(step.loopNumber)/\(step.totalLoops)循环 · 第\(step.groupNumber)组")
                                .font(.caption)
                                .foregroundColor(profileStore.currentTheme.textSecondary)
                        }
                    }
                    Spacer()
                    Button("结束训练") {
                        withAnimation(.easeOut(duration: 0.15)) {
                            showEndConfirm = true
                        }
                    }
                    .foregroundColor(profileStore.currentTheme.isDark ? Color(hex: 0xC96F5F) : Color(hex: 0xD94336))
                }
                .padding(.horizontal)

                Spacer()

                if let step = currentStep {
                    VStack(spacing: 6) {
                        Text(step.isRest ? "休息" : step.name)
                            .font(.title2)
                            .bold()
                            .foregroundColor(step.isRest ? profileStore.currentTheme.rest : profileStore.currentTheme.textPrimary)
                        Text(step.isRest ? "休息时间" : "当前训练项目")
                            .font(.caption)
                            .foregroundColor(profileStore.currentTheme.textSecondary)
                    }
                }

                if let step = currentStep {
                    TimerRingView(
                        progress: ringProgress(for: step),
                        remainingSeconds: Int(ceil(max(0, stepRemaining))),
                        isRunning: isRunning,
                        ringImageName: profileStore.currentTheme.isDark ? "TimerRingDark" : "TimerRingLight",
                        progressColor: profileStore.currentTheme.isDark
                            ? Color(hex: 0x5E5B56)
                            : Color(hex: 0xB9B1A6),
                        markerName: profileStore.currentTheme.isDark ? "RingMarkerLight" : "RingMarkerDark",
                        fallbackMarkerColor: profileStore.currentTheme.primary,
                        textPrimary: profileStore.currentTheme.textPrimary,
                        textSecondary: profileStore.currentTheme.textSecondary,
                        isDarkTheme: profileStore.currentTheme.isDark,
                        onToggle: toggleRunning
                    )
                }

                if let preview = nextPreviewText {
                    Text(preview)
                        .font(.footnote)
                        .foregroundColor(profileStore.currentTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(profileStore.currentTheme.card)
                        .cornerRadius(10)
                }

                if let step = currentStep {
                    VStack(spacing: 6) {
                        Text("总剩余：\(formatTime(totalRemainingSeconds))")
                            .font(.headline)
                            .foregroundColor(profileStore.currentTheme.textPrimary)
                        Text("当前第 \(step.loopNumber)/\(step.totalLoops) 循环")
                            .font(.subheadline)
                            .foregroundColor(profileStore.currentTheme.textSecondary)
                    }
                }

                Spacer()
            }
            .padding(.vertical)

            // 自定义弹窗层
            if showEndConfirm {
                customModal(
                    title: "结束训练",
                    message: "确定要结束本次训练吗？已完成的时长会保存。",
                    primaryTitle: "结束并保存",
                    primaryAction: {
                        showEndConfirm = false
                        finishSession(natural: false)
                    },
                    secondaryTitle: "继续训练",
                    secondaryAction: {
                        showEndConfirm = false
                    }
                )
            }

            if showFinishAlert {
                customModal(
                    title: "训练结果",
                    message: finishMessage,
                    primaryTitle: "分享（占位）",
                    primaryAction: {
                        showFinishAlert = false
                        showShareSheet = true
                    },
                    secondaryTitle: "好的",
                    secondaryAction: {
                        showFinishAlert = false
                        presentationMode.wrappedValue.dismiss()
                    }
                )
            }
        }
        .onReceive(timer) { now in
            handleTimerTick(now: now)
        }
        .sheet(isPresented: $showShareSheet) {
            SharePlaceholderView(
                text: "我刚完成了 Ten Ticks 的「\(plan.name)」，本次训练 \(finishElapsed / 10) tt！"
            )
        }
        .onDisappear {
            SpeechManager.shared.stop()
        }
    }

    // MARK: - 自定义弹窗

    @ViewBuilder
    private func customModal(
        title: String,
        message: String,
        primaryTitle: String,
        primaryAction: @escaping () -> Void,
        secondaryTitle: String,
        secondaryAction: @escaping () -> Void
    ) -> some View {
        ZStack {
            Color.black.opacity(0.5)
                .ignoresSafeArea()

            VStack(spacing: 14) {
                Text(title)
                    .font(.headline)
                    .foregroundColor(profileStore.currentTheme.textPrimary)

                Text(message)
                    .font(.subheadline)
                    .foregroundColor(profileStore.currentTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Divider()
                    .background(profileStore.currentTheme.textSecondary.opacity(0.25))

                HStack(spacing: 0) {
                    Button(secondaryTitle) {
                        secondaryAction()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .foregroundColor(profileStore.currentTheme.primary)

                    Divider()
                        .frame(height: 20)
                        .background(profileStore.currentTheme.textSecondary.opacity(0.25))

                    Button(primaryTitle) {
                        primaryAction()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .foregroundColor(profileStore.currentTheme.primary)
                }
                .font(.subheadline)
            }
            .padding()
            .frame(maxWidth: 300)
            .background(profileStore.currentTheme.card)
            .cornerRadius(16)
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(profileStore.currentTheme.textSecondary.opacity(0.15), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.35), radius: 16, x: 0, y: 8)
        }
    }

    // MARK: - 计算与逻辑

    private var currentStep: ExpandedStep? {
        guard !steps.isEmpty, currentIndex < steps.count else { return nil }
        return steps[currentIndex]
    }

    private var nextPreviewText: String? {
        guard !steps.isEmpty, currentIndex < steps.count else { return nil }

        if currentIndex + 1 >= steps.count {
            return "这是最后一步，即将完成训练"
        }

        for i in (currentIndex + 1)..<steps.count {
            let step = steps[i]
            if step.name == "循环间休息" {
                return "本循环即将结束，请适当补充水分，准备下个循环的训练吧~"
            }
            if !step.isRest {
                return "下一动作：\(step.name)"
            }
        }

        return "这是最后一步，即将完成训练"
    }

    private var totalPlannedSeconds: Int {
        steps.reduce(0) { $0 + $1.duration }
    }

    private var totalRemainingSeconds: Int {
        guard !steps.isEmpty, currentIndex < steps.count else { return 0 }
        let currentRemain = Int(ceil(max(0, stepRemaining)))
        var future = 0
        if currentIndex + 1 < steps.count {
            for i in (currentIndex + 1)..<steps.count {
                future += steps[i].duration
            }
        }
        return currentRemain + future
    }

    private func ringProgress(for step: ExpandedStep) -> CGFloat {
        let total = Double(max(1, step.duration))
        let ratio = max(0, min(1, stepRemaining / total))
        return CGFloat(ratio)
    }

    private func toggleRunning() {
        if isRunning {
            if let endDate = stepEndDate {
                stepRemaining = max(0, endDate.timeIntervalSinceNow)
            }
            isRunning = false
            stepEndDate = nil
        } else {
            guard stepRemaining > 0 else { return }
            stepEndDate = Date().addingTimeInterval(stepRemaining)
            isRunning = true
        }
    }

    private func handleTimerTick(now: Date) {
        guard isRunning, let endDate = stepEndDate else { return }
        let remaining = endDate.timeIntervalSince(now)

        if remaining <= 0 {
            advanceStepOrFinish()
        } else {
            stepRemaining = remaining
            announceIfNeeded(remaining: remaining)
        }
    }

    // MARK: - 语音 / 蜂鸣播报

    private func announceIfNeeded(remaining: TimeInterval) {
        guard let step = currentStep else { return }
        let rawLeft = Int(ceil(max(0, remaining)))
        let voicedLeft = Int(ceil(max(0, remaining + speechLeadTime)))
        guard rawLeft >= 1 else { return }

        if step.isRest {
            if step.duration < 3 {
                // 休息不足 3 秒：不语音，最后一秒蜂鸣 + 震动一次
                if rawLeft <= 1, !hasBeepedShortRest {
                    hasBeepedShortRest = true
                    playBeepAndVibrate()
                }
            } else {
                // 剩余 3 秒：播报一次「休息即将结束，开始训练」
                if voicedLeft <= 3, !hasAnnouncedRestEnd {
                    hasAnnouncedRestEnd = true
                    SpeechManager.shared.speak("休息即将结束，开始训练")
                }
            }
        } else {
            // 动作最后 3 秒：语音倒数 三、二、一
            if voicedLeft >= 1 && voicedLeft <= 3 {
                if lastSpokenActionSecond != voicedLeft {
                    lastSpokenActionSecond = voicedLeft
                    SpeechManager.shared.speak(countdownWord(voicedLeft))
                }
            }
        }
    }

    private func countdownWord(_ seconds: Int) -> String {
        switch seconds {
        case 3: return "三"
        case 2: return "二"
        case 1: return "一"
        default: return "\(seconds)"
        }
    }

    private func playBeepAndVibrate() {
        AudioServicesPlaySystemSound(1005)
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
    }

    private func advanceStepOrFinish() {
        let finishedStep = currentStep
        let wasRest = finishedStep?.isRest ?? false

        if currentIndex + 1 < steps.count {
            currentIndex += 1
            let newStep = steps[currentIndex]
            let newDuration = Double(newStep.duration)
            stepRemaining = newDuration
            stepEndDate = Date().addingTimeInterval(newDuration)

            lastSpokenActionSecond = nil
            hasAnnouncedRestEnd = false
            hasBeepedShortRest = false

            // 动作结束、进入休息：播报「休息」（补完 三二一休息）
            if !wasRest && newStep.isRest {
                SpeechManager.shared.speak("休息")
            }

            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } else {
            stepRemaining = 0
            isRunning = false
            stepEndDate = nil
            SpeechManager.shared.stop()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            finishSession(natural: true)
        }
    }

    private func finishSession(natural: Bool) {
        isRunning = false
        stepEndDate = nil
        SpeechManager.shared.stop()

        let elapsed = max(0, totalPlannedSeconds - totalRemainingSeconds)
        finishElapsed = elapsed
        profileStore.addTrainingSession(elapsedSeconds: elapsed)

        let counted = elapsed > 10

        if natural {
            if counted {
                finishMessage = "恭喜完成训练！\n本次训练时长：\(formatTime(elapsed))\n已自动保存到累计数据。"
            } else {
                finishMessage = "训练完成，但本次时长不足 10 秒（未满 1tt），未计入累计数据。\n本次时长：\(formatTime(elapsed))"
            }
        } else {
            if counted {
                finishMessage = "训练已结束。\n本次实际训练时长：\(formatTime(elapsed))\n已自动保存到累计数据。"
            } else {
                finishMessage = "训练已结束。\n本次实际训练时长：\(formatTime(elapsed))\n不足 10 秒（未满 1tt），未计入累计数据。"
            }
        }
        withAnimation(.easeOut(duration: 0.15)) {
            showFinishAlert = true
        }
    }

    private func formatTime(_ seconds: Int) -> String {
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%d分%02d秒", m, s)
    }
}

struct TimerRingView: View {
    let progress: CGFloat
    let remainingSeconds: Int
    let isRunning: Bool
    let ringImageName: String
    let progressColor: Color
    let markerName: String
    let fallbackMarkerColor: Color
    let textPrimary: Color
    let textSecondary: Color
    let isDarkTheme: Bool
    let onToggle: () -> Void

    private let ringSize: CGFloat = 320
    private let progressLineWidth: CGFloat = 12

    var body: some View {
        ZStack {
            if UIImage(named: ringImageName) != nil {
                Image(ringImageName)
                    .resizable()
                    .scaledToFill()
                    .frame(width: ringSize, height: ringSize)
                    .clipShape(Circle())
            } else {
                Circle()
                    .stroke(Color.gray.opacity(0.2), lineWidth: progressLineWidth)
                    .frame(width: ringSize, height: ringSize)
            }

            Circle()
                .trim(from: 0, to: max(0.001, progress))
                .stroke(progressColor, style: StrokeStyle(lineWidth: progressLineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: ringSize - 6, height: ringSize - 6)

            let radius = (ringSize - 6) / 2
            let angle = Double(progress) * 2 * Double.pi - Double.pi / 2
            markerView
                .offset(
                    x: CGFloat(cos(angle)) * radius,
                    y: CGFloat(sin(angle)) * radius
                )

            VStack(spacing: 2) {
                Text("\(remainingSeconds)")
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(textPrimary)

                Text("秒")
                    .font(.caption2)
                    .foregroundColor(textSecondary)
            }
            .offset(y: -58)

            Button(action: onToggle) {
                Image(systemName: isRunning ? "pause.fill" : "play.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(isDarkTheme ? Color(hex: 0x121614) : Color(hex: 0xF3EDE3))
                    .frame(width: 58, height: 58)
                    .background(
                        Circle()
                            .fill(isDarkTheme ? Color(hex: 0xD8D1C5) : Color(hex: 0x3D3A36))
                    )
                    .overlay(
                        Circle()
                            .stroke(Color.white.opacity(isDarkTheme ? 0.2 : 0.1), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
        }
        .frame(width: ringSize, height: ringSize)
    }

    @ViewBuilder
    private var markerView: some View {
        if UIImage(named: markerName) != nil {
            Image(markerName)
                .resizable()
                .scaledToFit()
                .frame(width: 36, height: 36)
        } else {
            ZStack {
                Circle()
                    .fill(fallbackMarkerColor)
                    .frame(width: 26, height: 26)
                Circle()
                    .stroke(Color.white.opacity(0.9), lineWidth: 3)
                    .frame(width: 26, height: 26)
                Circle()
                    .fill(Color.white.opacity(0.95))
                    .frame(width: 8, height: 8)
            }
        }
    }
}

// MARK: - 语音播报管理器

final class SpeechManager {
    static let shared = SpeechManager()
    private let synthesizer = AVSpeechSynthesizer()

    private init() {
        configureAudioSession()
        warmUp()
    }

    private func configureAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try session.setActive(true)
        } catch {
            print("音频会话配置失败: \(error.localizedDescription)")
        }
    }

    /// 启动时预热合成器，消除第一次播报的延迟
    private func warmUp() {
        let utterance = AVSpeechUtterance(string: " ")
        utterance.volume = 0
        utterance.rate = AVSpeechUtteranceMaximumSpeechRate
        synthesizer.speak(utterance)
    }

    /// 优先选「优质 / 增强」中文语音，找不到再退回默认
    private var chineseVoice: AVSpeechSynthesisVoice? {
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("zh-CN") }
        if #available(iOS 16.0, *) {
            if let premium = voices.first(where: { $0.quality == .premium }) {
                return premium
            }
        }
        if let enhanced = voices.first(where: { $0.quality == .enhanced }) {
            return enhanced
        }
        return AVSpeechSynthesisVoice(language: "zh-CN")
    }

    /// interrupt = true：打断当前播报，立刻说这句
    /// interrupt = false：排队，等上一条说完再接着播（默认，避免把字切碎）
    func speak(_ text: String, interrupt: Bool = false) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = chineseVoice
        utterance.rate = 0.52
        utterance.pitchMultiplier = 1.0
        utterance.volume = 1.0
        utterance.preUtteranceDelay = 0
        utterance.postUtteranceDelay = 0
        if interrupt {
            synthesizer.stopSpeaking(at: .immediate)
        }
        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }
}
