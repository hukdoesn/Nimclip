import AppKit
import SwiftUI
import Translation

struct ScreenshotTranslationView: View {
    @Bindable var state: TranslationPanelState
    @FocusState private var isSourceFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()
            languageBar

            VStack(spacing: 10) {
                if let banner = state.permissionBanner {
                    permissionCard(for: banner)
                }
                sourceCard
                resultCard
            }
            .padding(.horizontal, 12)
            .padding(.top, 2)
            .padding(.bottom, 12)
        }
        .ignoresSafeArea(.container, edges: .top)
        .frame(
            minWidth: TranslationPanelController.minimumPanelSize.width,
            minHeight: TranslationPanelController.minimumPanelSize.height
        )
        .background(Color.clipletCanvas)
        .environment(\.locale, state.language.locale)
        .preferredColorScheme(state.appearanceMode.colorScheme)
        .tint(Color.clipletSelection)
        .task {
            await state.loadSupportedLanguagesIfNeeded()
        }
        .onChange(of: state.focusSourceTextGeneration) { _, _ in
            DispatchQueue.main.async {
                isSourceFocused = true
            }
        }
        .onChange(of: state.sourceText) { _, newValue in
            if !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               state.permissionBanner == nil,
               state.statusMessage != nil {
                state.statusMessage = nil
            }
        }
        .onChange(of: state.sourceLanguageCode) { _, _ in
            Task { await state.refreshLanguagePairStatus() }
        }
        .onChange(of: state.targetLanguageCode) { _, _ in
            Task { await state.refreshLanguagePairStatus() }
        }
        .translationTask(
            state.configuration,
            action: TranslationPanelState.makeSessionAction(for: state)
        )
        .onKeyPress(keys: [.return]) { press in
            guard press.modifiers.isEmpty, !isSourceFocused else { return .ignored }
            state.triggerTranslation()
            return .handled
        }
    }

    private var headerBar: some View {
        HStack(spacing: 7) {
            Image("NimclipMark")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .foregroundStyle(.primary)
                .frame(width: 16, height: 16)
                .accessibilityHidden(true)

            Text(state.sourceMode.title(in: state.language))
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)

            Spacer(minLength: 8)

            HStack(spacing: 3) {
                Button(action: state.requestScreenshotTranslate) {
                    Image(systemName: "viewfinder")
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(ClipletIconButtonStyle())
                .help(state.language.localized("截图翻译"))
                .accessibilityLabel(state.language.localized("截图翻译"))

                Button(action: state.togglePinned) {
                    Image(systemName: state.isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 11, weight: .medium))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(ClipletIconButtonStyle(isActive: state.isPinned))
                .help(
                    state.language.localized(
                        state.isPinned ? "取消固定窗口" : "固定置顶窗口"
                    )
                )
                .accessibilityLabel(
                    state.language.localized(
                        state.isPinned ? "取消固定窗口" : "固定置顶窗口"
                    )
                )

                Button(action: state.close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .semibold))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(ClipletIconButtonStyle())
                .help(state.language.localized("关闭"))
                .accessibilityLabel(state.language.localized("关闭"))
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
        .background(Color.clipletSurface)
    }

    private var languageBar: some View {
        HStack(spacing: 8) {
            TranslationLanguageMenuButton(
                title: sourceLanguageDisplayTitle
            ) {
                Button {
                    state.selectSourceLanguage(TranslationLanguageOption.autoCode)
                } label: {
                    menuRowLabel(
                        state.language.localized("自动检测"),
                        isSelected: state.sourceLanguageCode == TranslationLanguageOption.autoCode
                    )
                }
                Divider()
                ForEach(state.availableLanguageOptions) { option in
                    Button {
                        state.selectSourceLanguage(option.code)
                    } label: {
                        menuRowLabel(
                            option.displayName(in: state.language),
                            isSelected: state.sourceLanguageCode == option.code
                        )
                    }
                }
            }

            Button(action: state.swapLanguages) {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 10.5, weight: .semibold))
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(ClipletIconButtonStyle())
            .help(state.language.localized("交换源语言和目标语言"))
            .accessibilityLabel(state.language.localized("交换源语言和目标语言"))

            TranslationLanguageMenuButton(
                title: targetLanguageDisplayTitle
            ) {
                Button {
                    state.selectTargetLanguage(TranslationLanguageOption.autoCode)
                } label: {
                    menuRowLabel(
                        TranslationLanguageOption.targetAutoDisplayName(
                            in: state.language,
                            primaryCode: state.primaryLanguageCode,
                            secondaryCode: state.secondaryLanguageCode
                        ),
                        isSelected: state.targetLanguageCode == TranslationLanguageOption.autoCode
                    )
                }
                Divider()
                ForEach(state.availableLanguageOptions) { option in
                    Button {
                        state.selectTargetLanguage(option.code)
                    } label: {
                        menuRowLabel(
                            option.displayName(in: state.language),
                            isSelected: state.targetLanguageCode == option.code
                        )
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color.clipletCanvas)
    }

    private func permissionCard(for banner: TranslationPermissionBanner) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.shield.fill")
                .font(.system(size: 15))
                .foregroundStyle(.orange)

            VStack(alignment: .leading, spacing: 2) {
                Text(
                    state.language.localized(
                        banner == .accessibility
                            ? "需要辅助功能权限"
                            : "需要屏幕录制权限"
                    )
                )
                .font(.system(size: 12, weight: .semibold))

                if let statusMessage = state.statusMessage {
                    Text(statusMessage)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 6)

            Button(action: state.openPermissionSettings) {
                Label("系统设置", systemImage: "arrow.up.forward.app")
                    .font(.system(size: 11, weight: .medium))
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(
            Color.orange.opacity(0.10),
            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(Color.orange.opacity(0.32), lineWidth: 0.7)
        }
    }

    private var sourceCard: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                if state.sourceText.isEmpty && !state.isRecognizingOCR {
                    Text(
                        state.language.localized(
                            "输入或粘贴要翻译的文字，按 Return 翻译…"
                        )
                    )
                    .font(.system(size: 13))
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .allowsHitTesting(false)
                }

                TextEditor(text: $state.sourceText)
                    .font(.system(size: 13))
                    .scrollContentBackground(.hidden)
                    .focused($isSourceFocused)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 5)
                    .frame(minHeight: 82, maxHeight: 138)
                    .onKeyPress(keys: [.return]) { press in
                        guard press.modifiers.isEmpty else { return .ignored }
                        if let textView = NSApp.keyWindow?.firstResponder as? NSTextView,
                           textView.hasMarkedText() {
                            return .ignored
                        }
                        state.triggerTranslation()
                        return .handled
                    }

                if state.isRecognizingOCR {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text("正在识别图片文字…")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.clipletSettingsSurface.opacity(0.92))
                }
            }

            Divider()
                .opacity(0.55)

            HStack(spacing: 6) {
                if state.canToggleOCRLineMerge {
                    Toggle(
                        isOn: Binding(
                            get: { state.mergeLineBreaks },
                            set: { state.setMergeLineBreaks($0) }
                        )
                    ) {
                        Text("合并换行")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                } else {
                    Text(
                        state.language.localizedFormat(
                            "%d 字",
                            state.sourceText.count
                        )
                    )
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(.tertiary)
                }

                Spacer(minLength: 4)

                if !state.sourceText.isEmpty {
                    Button(action: state.copySourceText) {
                        Image(
                            systemName: state.copiedKind == .source
                                ? "checkmark"
                                : "doc.on.doc"
                        )
                        .font(.system(size: 11, weight: .medium))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(ClipletQuietIconButtonStyle())
                    .help(state.language.localized("复制原文"))
                    .accessibilityLabel(state.language.localized("复制原文"))

                    Button(action: state.clearContent) {
                        Image(systemName: "xmark.circle")
                            .font(.system(size: 11.5, weight: .medium))
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(ClipletQuietIconButtonStyle())
                    .help(state.language.localized("清空"))
                    .accessibilityLabel(state.language.localized("清空"))
                }

                Button(action: state.triggerTranslation) {
                    HStack(spacing: 4) {
                        Text("翻译")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text("↩")
                            .font(.system(size: 10.5, weight: .medium, design: .rounded))
                            .opacity(0.75)
                    }
                    .foregroundStyle(Color.clipletSelectionForeground)
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .background(
                        Color.clipletSelection,
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
                .disabled(
                    state.isRecognizingOCR
                        || state.sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                )
                .opacity(
                    state.isRecognizingOCR
                        || state.sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? 0.45
                        : 1
                )
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
        }
        .background(
            Color.clipletSettingsSurface,
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(
                    isSourceFocused
                        ? Color.clipletSelection.opacity(0.55)
                        : Color.clipletBorder.opacity(0.6),
                    lineWidth: isSourceFocused ? 1 : 0.6
                )
        }
    }

    private var resultCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "globe")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)

                Text("Apple 系统翻译")
                    .font(.system(size: 11.5, weight: .semibold))

                if let directionSummary {
                    Text(directionSummary)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Color.primary.opacity(0.06),
                            in: Capsule()
                        )
                }

                Spacer(minLength: 4)

                Button(action: state.copyTranslatedText) {
                    HStack(spacing: 4) {
                        Image(
                            systemName: state.copiedKind == .translation
                                ? "checkmark"
                                : "doc.on.doc"
                        )
                        .font(.system(size: 10.5, weight: .medium))
                        Text(
                            state.language.localized(
                                state.copiedKind == .translation
                                    ? "已复制"
                                    : "复制译文"
                            )
                        )
                        .font(.system(size: 11, weight: .medium))
                    }
                    .padding(.horizontal, 7)
                    .frame(height: 23)
                    .contentShape(Rectangle())
                }
                .buttonStyle(ClipletIconButtonStyle())
                .disabled(
                    state.translatedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                )
                .opacity(
                    state.translatedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? 0.45
                        : 1
                )
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)

            Divider()
                .opacity(0.55)

            resultBody
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background(
            Color.clipletSettingsSurface,
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.clipletBorder.opacity(0.6), lineWidth: 0.6)
        }
    }

    @ViewBuilder
    private var resultBody: some View {
        if state.isTranslating {
            VStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("正在翻译…")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                if state.languagePairStatus == .supported {
                    Text("首次使用该语言时，系统会弹出离线语言包下载确认。")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage = state.errorMessage {
            VStack(alignment: .leading, spacing: 10) {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)

                Button("重试", action: state.triggerTranslation)
                    .controlSize(.small)
            }
            .padding(11)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else if !state.translatedText.isEmpty {
            ScrollView {
                Text(state.translatedText)
                    .font(.system(size: 13.5))
                    .lineSpacing(4)
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(11)
            }
        } else if let statusMessage = state.statusMessage, state.permissionBanner == nil {
            HStack(alignment: .top, spacing: 7) {
                Image(systemName: "info.circle")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.top, 1)
                Text(statusMessage)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(11)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            Text("译文将显示在这里")
                .font(.system(size: 12.5))
                .foregroundStyle(.tertiary)
                .padding(11)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func menuRowLabel(_ title: String, isSelected: Bool) -> some View {
        HStack {
            Text(title)
            if isSelected {
                Image(systemName: "checkmark")
            }
        }
    }

    private var sourceLanguageDisplayTitle: String {
        if state.sourceLanguageCode == TranslationLanguageOption.autoCode {
            if let detected = state.detectedSourceLanguageCode {
                let name = TranslationLanguageOption(code: detected)
                    .displayName(in: state.language)
                return state.language.localizedFormat("自动 · %@", name)
            }
            return state.language.localized("自动检测")
        }
        return TranslationLanguageOption(code: state.sourceLanguageCode)
            .displayName(in: state.language)
    }

    private var targetLanguageDisplayTitle: String {
        if state.targetLanguageCode == TranslationLanguageOption.autoCode {
            if let resolved = state.resolvedTargetLanguageCode {
                let name = TranslationLanguageOption(code: resolved)
                    .displayName(in: state.language)
                return state.language.localizedFormat("自动 · %@", name)
            }
            return state.language.localized("自动目标")
        }
        return TranslationLanguageOption(code: state.targetLanguageCode)
            .displayName(in: state.language)
    }

    private var directionSummary: String? {
        guard let targetCode = state.resolvedTargetLanguageCode else {
            return nil
        }
        let targetName = TranslationLanguageOption(code: targetCode)
            .displayName(in: state.language)
        if let sourceCode = state.detectedSourceLanguageCode
            ?? (state.sourceLanguageCode == TranslationLanguageOption.autoCode
                ? nil
                : state.sourceLanguageCode) {
            let sourceName = TranslationLanguageOption(code: sourceCode)
                .displayName(in: state.language)
            return "\(sourceName) → \(targetName)"
        }
        return "→ \(targetName)"
    }
}

private struct TranslationLanguageMenuButton<MenuContent: View>: View {
    let title: String
    @ViewBuilder let content: () -> MenuContent

    @State private var isHovered = false

    var body: some View {
        Menu {
            content()
        } label: {
            HStack(spacing: 5) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 2)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 28)
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(TranslationLanguagePillButtonStyle(isHovered: isHovered))
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.1)) {
                isHovered = hovering
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct TranslationLanguagePillButtonStyle: ButtonStyle {
    let isHovered: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                backgroundColor(isPressed: configuration.isPressed),
                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(Color.clipletBorder.opacity(0.68), lineWidth: 0.65)
            }
    }

    private func backgroundColor(isPressed: Bool) -> Color {
        if isPressed { return .clipletControlPressed }
        return isHovered ? .clipletControlHover : .clipletControlFill
    }
}
