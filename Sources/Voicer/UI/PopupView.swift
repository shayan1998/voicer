import SwiftUI

public struct PopupView: View {
    @ObservedObject var controller: AppController
    @State private var glowRotation: Double = 0

    private let aiGradientColors: [Color] = [
        Color(red: 0.06, green: 0.73, blue: 0.51), // Emerald
        Color(red: 0.05, green: 0.46, blue: 0.43), // Dark Cedar / Pine Teal
        Color(red: 0.22, green: 0.20, blue: 0.65), // Deep Indigo
        Color(red: 0.11, green: 0.35, blue: 0.78), // Deep Ocean Blue
        Color(red: 0.06, green: 0.73, blue: 0.51)  // Loop back to Emerald
    ]

    private var isPersianText: Bool {
        if let detected = controller.detectedLanguage {
            return detected == "fa"
        }
        if controller.languageMode == .persian { return true }
        if controller.languageMode == .english { return false }
        return controller.text.unicodeScalars.contains { scalar in
            (0x0600...0x06FF).contains(scalar.value) || (0xFB50...0xFDFF).contains(scalar.value)
        }
    }

    public var body: some View {
        ZStack {
            VStack(spacing: 12) {
                headerBar
                if let errorMessage = controller.errorMessage {
                    errorBanner(errorMessage)
                }
                transcriptBox
                footerBar
            }
            .padding(16)
            .frame(width: 540)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.04, green: 0.09, blue: 0.10).opacity(0.56),
                                    Color(red: 0.05, green: 0.07, blue: 0.14).opacity(0.64)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(
                        controller.isRecording
                            ? AnyShapeStyle(
                                AngularGradient(
                                    gradient: Gradient(colors: aiGradientColors),
                                    center: .center,
                                    angle: .degrees(glowRotation)
                                )
                            )
                            : AnyShapeStyle(Color.white.opacity(0.16)),
                        lineWidth: controller.isRecording ? 2.0 : 1.0
                    )
            )
            .shadow(
                color: controller.isRecording
                    ? Color(red: 0.06, green: 0.62, blue: 0.48).opacity(0.28)
                    : Color.black.opacity(0.30),
                radius: controller.isRecording ? 18 : 14,
                x: 0,
                y: 8
            )
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .padding(10)
        .onChange(of: controller.isRecording) { recording in
            updateGlowAnimation(active: recording && controller.isPanelVisible)
        }
        .onChange(of: controller.isPanelVisible) { visible in
            updateGlowAnimation(active: visible && controller.isRecording)
        }
        .onAppear {
            updateGlowAnimation(active: controller.isRecording && controller.isPanelVisible)
        }
    }

    private func updateGlowAnimation(active: Bool) {
        if active {
            glowRotation = 0
            withAnimation(.linear(duration: 4.5).repeatForever(autoreverses: false)) {
                glowRotation = 360
            }
        } else {
            withAnimation(.easeOut(duration: 0.3)) {
                glowRotation = 0
            }
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 12) {
            // Glowing AI Voice Orb Button
            Button(action: { controller.toggleRecording() }) {
                ZStack {
                    if controller.isRecording {
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [
                                        Color(red: 0.06, green: 0.73, blue: 0.51).opacity(0.45),
                                        Color(red: 0.05, green: 0.46, blue: 0.43).opacity(0.0)
                                    ],
                                    center: .center,
                                    startRadius: 8,
                                    endRadius: 22 + CGFloat(controller.audioLevel) * 8
                                )
                            )
                            .frame(width: 44, height: 44)
                            .animation(.easeOut(duration: 0.08), value: controller.audioLevel)
                    }

                    Circle()
                        .fill(
                            controller.isRecording
                                ? LinearGradient(
                                    colors: [
                                        Color(red: 0.06, green: 0.70, blue: 0.50),
                                        Color(red: 0.06, green: 0.44, blue: 0.44),
                                        Color(red: 0.20, green: 0.22, blue: 0.62)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                                : LinearGradient(
                                    colors: [
                                        Color.white.opacity(0.16),
                                        Color.white.opacity(0.08)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                        )
                        .frame(width: 34, height: 34)
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(0.25), lineWidth: 0.8)
                        )

                    Image(systemName: controller.isRecording ? "stop.fill" : "mic.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                }
                .frame(width: 42, height: 42)
            }
            .buttonStyle(.plain)
            .help(controller.isRecording ? "توقف ضبط" : "شروع ضبط")

            // Status + Organic AI Waveform
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(controller.statusText)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.95))

                    if controller.languageMode == .auto, let detected = controller.detectedLanguage {
                        HStack(spacing: 3) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 9))
                            Text(detected == "fa" ? "فارسی" : "English")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(
                            Capsule()
                                .fill(Color(red: 0.06, green: 0.73, blue: 0.51).opacity(0.20))
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(Color(red: 0.06, green: 0.73, blue: 0.51).opacity(0.45), lineWidth: 0.6)
                        )
                        .foregroundColor(Color(red: 0.43, green: 0.91, blue: 0.72))
                    }
                }

                AIFluidWaveform(level: controller.isRecording ? controller.audioLevel : 0, isRecording: controller.isRecording)
                    .frame(width: 92, height: 14)
            }

            Spacer()

            // Sleek Pill Language Switcher
            HStack(spacing: 2) {
                ForEach(LanguageMode.allCases) { mode in
                    let selected = controller.languageMode == mode
                    Button(action: {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                            controller.languageMode = mode
                            controller.onLanguageModeChanged(mode)
                        }
                    }) {
                        Text(mode.label)
                            .font(.system(size: 11, weight: selected ? .semibold : .medium))
                            .foregroundColor(selected ? .white : .white.opacity(0.62))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                Group {
                                    if selected {
                                        Capsule()
                                            .fill(
                                                LinearGradient(
                                                    colors: [
                                                        Color(red: 0.05, green: 0.52, blue: 0.44).opacity(0.92),
                                                        Color(red: 0.20, green: 0.22, blue: 0.62).opacity(0.92)
                                                    ],
                                                    startPoint: .leading,
                                                    endPoint: .trailing
                                                )
                                            )
                                    }
                                }
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(Capsule().fill(Color.white.opacity(0.08)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.7))

            // Voice Commands Toggle Button
            Button(action: {
                withAnimation(.easeInOut(duration: 0.2)) {
                    controller.toggleVoiceCommands()
                }
            }) {
                Image(systemName: "sparkles")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(controller.voiceCommandsEnabled ? Color(red: 0.43, green: 0.91, blue: 0.72) : .white.opacity(0.4))
                    .frame(width: 28, height: 28)
                    .background(
                        Circle()
                            .fill(controller.voiceCommandsEnabled ? Color(red: 0.06, green: 0.55, blue: 0.46).opacity(0.26) : Color.white.opacity(0.06))
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(
                                controller.voiceCommandsEnabled ? Color(red: 0.16, green: 0.78, blue: 0.58).opacity(0.5) : Color.white.opacity(0.1),
                                lineWidth: 0.8
                            )
                    )
            }
            .buttonStyle(.plain)
            .help(controller.voiceCommandsEnabled ? "فرمان‌های صوتی فعال (بفرست، پاک کن، خط جدید، لغو کن)" : "فرمان‌های صوتی غیرفعال")

            // Close button
            Button(action: { controller.cancel() }) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white.opacity(0.6))
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .help("بستن (Esc)")
        }
    }

    // MARK: - Error Banner

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
            Text(message)
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.9))
                .lineLimit(2)
            Spacer()
            if !PermissionManager.isMicrophoneGranted {
                Button("تنظیمات میکروفون") {
                    PermissionManager.openMicrophoneSettings()
                }
                .font(.system(size: 11, weight: .medium))
            } else if !PermissionManager.isAccessibilityGranted {
                Button("تنظیمات دسترسی") {
                    PermissionManager.openAccessibilitySettings()
                }
                .font(.system(size: 11, weight: .medium))
            }
        }
        .padding(9)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.orange.opacity(0.18)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.orange.opacity(0.35), lineWidth: 0.8))
    }

    // MARK: - Transcript Editor

    private var transcriptBox: some View {
        ZStack(alignment: .bottom) {
            ZStack(alignment: isPersianText ? .topTrailing : .topLeading) {
                if controller.isPreviewMode {
                    Text(controller.text)
                        .font(.system(size: 15.5, weight: .regular))
                        .lineSpacing(5)
                        .foregroundColor(.white.opacity(0.95))
                        .environment(\.layoutDirection, isPersianText ? .rightToLeft : .leftToRight)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 100, maxHeight: 165, alignment: .topLeading)
                        .padding(14)
                } else {
                    TextEditor(text: $controller.text)
                        .font(.system(size: 15.5, weight: .regular))
                        .foregroundColor(.white.opacity(0.95))
                        .scrollContentBackground(.hidden)
                        .environment(\.layoutDirection, isPersianText ? .rightToLeft : .leftToRight)
                        .multilineTextAlignment(isPersianText ? .trailing : .leading)
                        .padding(10)
                        .frame(minHeight: 100, maxHeight: 165)
                }

                if controller.text.isEmpty {
                    Text(controller.isModelLoaded
                         ? (controller.isRecording ? "در حال گوش دادن... صحبت کنید" : "برای شروع ضبط دکمه میکروفون را بزنید")
                         : "در حال بارگذاری مدل‌های TinyASR...")
                        .font(.system(size: 14.5))
                        .foregroundColor(.white.opacity(0.42))
                        .padding(.horizontal, 15)
                        .padding(.vertical, 12)
                        .allowsHitTesting(false)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.black.opacity(0.28))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
            )

            // Voice command toast badge
            if let toast = controller.commandToast {
                Text(toast)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.05, green: 0.52, blue: 0.44).opacity(0.95),
                                        Color(red: 0.20, green: 0.22, blue: 0.62).opacity(0.95)
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                    )
                    .shadow(color: Color.black.opacity(0.25), radius: 6, y: 2)
                    .padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.82), value: controller.commandToast)
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: 8) {
            if controller.voiceCommandsEnabled {
                HStack(spacing: 5) {
                    CommandChip("بفرست")
                    CommandChip("پاک کن")
                    CommandChip("خط جدید")
                    CommandChip("لغو کن")
                }
            } else {
                Text("Enter: درج  ·  Shift+Enter: خط جدید  ·  Esc: لغو")
                    .font(.system(size: 10.5))
                    .foregroundColor(.white.opacity(0.5))
            }

            Spacer()

            if !controller.text.isEmpty {
                Button(action: { controller.clearText() }) {
                    Text("پاک کردن")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.78))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.white.opacity(0.10)))
                }
                .buttonStyle(.plain)
            }

            let isEmpty = controller.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            Button(action: { controller.confirmAndPaste() }) {
                HStack(spacing: 5) {
                    Text("تأیید و درج")
                        .font(.system(size: 12, weight: .semibold))
                    Image(systemName: "return")
                        .font(.system(size: 10.5, weight: .bold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(
                    Capsule()
                        .fill(
                            isEmpty
                                ? LinearGradient(
                                    colors: [Color.white.opacity(0.14), Color.white.opacity(0.10)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                                : LinearGradient(
                                    colors: [
                                        Color(red: 0.05, green: 0.62, blue: 0.46),
                                        Color(red: 0.16, green: 0.28, blue: 0.66)
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                        )
                )
                .shadow(
                    color: isEmpty ? .clear : Color(red: 0.06, green: 0.55, blue: 0.45).opacity(0.42),
                    radius: 8,
                    y: 3
                )
            }
            .buttonStyle(.plain)
            .disabled(isEmpty)
        }
    }
}

private struct CommandChip: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text("«\(title)»")
            .font(.system(size: 10, weight: .medium))
            .foregroundColor(.white.opacity(0.68))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(Color.white.opacity(0.07)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5))
    }
}

private struct AIFluidWaveform: View {
    let level: Float
    let isRecording: Bool
    private let weights: [CGFloat] = [0.35, 0.58, 0.82, 0.96, 1.0, 0.96, 0.82, 0.58, 0.35]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<weights.count, id: \.self) { i in
                let amp = CGFloat(level) * weights[i]
                let barHeight = isRecording ? max(3.5, 4.0 + amp * 11.0) : 3.0
                Capsule()
                    .fill(
                        isRecording
                            ? LinearGradient(
                                colors: [
                                    Color(red: 0.20, green: 0.24, blue: 0.68),
                                    Color(red: 0.06, green: 0.73, blue: 0.51)
                                ],
                                startPoint: .bottom,
                                endPoint: .top
                            )
                            : LinearGradient(
                                colors: [Color.white.opacity(0.22), Color.white.opacity(0.22)],
                                startPoint: .bottom,
                                endPoint: .top
                            )
                    )
                    .frame(width: 4, height: barHeight)
            }
        }
        .animation(.spring(response: 0.14, dampingFraction: 0.65), value: level)
    }
}
