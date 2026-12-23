import Foundation
import Observation
import Translation

private enum TranslationAvailabilityQuery {
    static func supportedLanguages() async -> [Locale.Language] {
        await LanguageAvailability().supportedLanguages
    }

    static func status(
        from source: Locale.Language,
        to target: Locale.Language?
    ) async -> LanguageAvailability.Status {
        await LanguageAvailability().status(from: source, to: target)
    }
}

@MainActor
@Observable
final class TranslationPanelState {
    enum CopiedKind: Equatable {
        case translation
        case source
    }

    var language: NimclipLanguage
    var appearanceMode: NimclipAppearanceMode
    var sourceMode: TranslationSourceMode = .input
    var sourceText = ""
    var translatedText = ""
    private(set) var rawOCRText: String?
    private(set) var mergedOCRText: String?
    var mergeLineBreaks: Bool
    var sourceLanguageCode = TranslationLanguageOption.autoCode
    var targetLanguageCode = TranslationLanguageOption.autoCode
    var primaryLanguageCode: String
    var secondaryLanguageCode: String
    var detectedSourceLanguageCode: String?
    var resolvedTargetLanguageCode: String?
    var isRecognizingOCR = false
    var isTranslating = false
    var isPinned = false
    var errorMessage: String?
    var statusMessage: String?
    var permissionBanner: TranslationPermissionBanner?
    var copiedKind: CopiedKind?
    var supportedLanguages: [Locale.Language] = []
    var languagePairStatus: LanguageAvailability.Status?
    var configuration: TranslationSession.Configuration?
    private(set) var activeRequestID = 0
    var focusSourceTextGeneration = 0

    @ObservationIgnored var onRequestScreenshotTranslate: (() -> Void)?
    @ObservationIgnored var onCopyText: ((String) -> Void)?
    @ObservationIgnored var onOpenAccessibilitySettings: (() -> Void)?
    @ObservationIgnored var onOpenScreenRecordingSettings: (() -> Void)?
    @ObservationIgnored var onCloseRequested: (() -> Void)?
    @ObservationIgnored var onPinnedChanged: ((Bool) -> Void)?
    @ObservationIgnored var onMergeLineBreaksChanged: ((Bool) -> Void)?

    @ObservationIgnored private var copiedFeedbackTask: Task<Void, Never>?
    @ObservationIgnored private var hasLoadedSupportedLanguages = false

    init(
        language: NimclipLanguage = .defaultLanguage,
        appearanceMode: NimclipAppearanceMode = .defaultMode,
        primaryLanguageCode: String = AppSettings.defaultTranslationPrimaryLanguageCode,
        secondaryLanguageCode: String = AppSettings.defaultTranslationSecondaryLanguageCode,
        mergeLineBreaks: Bool = true
    ) {
        self.language = language
        self.appearanceMode = appearanceMode
        self.primaryLanguageCode = primaryLanguageCode
        self.secondaryLanguageCode = secondaryLanguageCode
        self.mergeLineBreaks = mergeLineBreaks
    }

    var availableLanguageOptions: [TranslationLanguageOption] {
        TranslationLanguageOption.availableOptions(from: supportedLanguages)
    }

    var canToggleOCRLineMerge: Bool {
        guard let rawOCRText, let mergedOCRText else { return false }
        return rawOCRText != mergedOCRText
    }

    var isBusy: Bool {
        isRecognizingOCR || isTranslating
    }

    func updatePreferences(
        primaryLanguageCode: String,
        secondaryLanguageCode: String,
        mergeLineBreaks: Bool
    ) {
        self.primaryLanguageCode = primaryLanguageCode
        self.secondaryLanguageCode = secondaryLanguageCode
        self.mergeLineBreaks = mergeLineBreaks
    }

    func loadSupportedLanguagesIfNeeded() async {
        guard !hasLoadedSupportedLanguages else { return }
        hasLoadedSupportedLanguages = true
        let languages = await TranslationAvailabilityQuery.supportedLanguages()
        if !languages.isEmpty {
            supportedLanguages = languages
        }
        await refreshLanguagePairStatus()
    }

    func refreshLanguagePairStatus() async {
        let trimmed = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        let pair = TranslationLanguageResolver.resolvePair(
            for: trimmed,
            selectedSourceCode: sourceLanguageCode,
            selectedTargetCode: targetLanguageCode,
            primaryLanguageCode: primaryLanguageCode,
            secondaryLanguageCode: secondaryLanguageCode,
            supportedLanguages: supportedLanguages
        )
        guard let sourceLanguage = pair.sourceLanguage else {
            languagePairStatus = nil
            return
        }
        languagePairStatus = await TranslationAvailabilityQuery.status(
            from: sourceLanguage,
            to: pair.targetLanguage
        )
    }

    func prepareForInput(clearExisting: Bool = false) {
        sourceMode = .input
        isRecognizingOCR = false
        permissionBanner = nil
        errorMessage = nil
        statusMessage = nil
        if clearExisting {
            sourceText = ""
            translatedText = ""
            rawOCRText = nil
            mergedOCRText = nil
            detectedSourceLanguageCode = nil
            resolvedTargetLanguageCode = nil
            isTranslating = false
            activeRequestID &+= 1
        }
        focusSourceTextGeneration &+= 1
    }

    func prepareForOCR(mode: TranslationSourceMode) {
        sourceMode = mode
        isRecognizingOCR = true
        isTranslating = false
        permissionBanner = nil
        errorMessage = nil
        statusMessage = nil
        sourceText = ""
        translatedText = ""
        rawOCRText = nil
        mergedOCRText = nil
        detectedSourceLanguageCode = nil
        resolvedTargetLanguageCode = nil
        activeRequestID &+= 1
    }

    func presentOCRResult(
        _ result: ClipboardOCRTranslationResult,
        mode: TranslationSourceMode
    ) {
        sourceMode = mode
        isRecognizingOCR = false
        permissionBanner = nil
        errorMessage = nil
        rawOCRText = result.rawText
        mergedOCRText = result.mergedText

        let selectedText = result.text(mergingLineBreaks: mergeLineBreaks)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        sourceText = selectedText

        guard !selectedText.isEmpty else {
            translatedText = ""
            isTranslating = false
            statusMessage = language.localized("未在图片中识别到文字")
            focusSourceTextGeneration &+= 1
            return
        }

        statusMessage = nil
        triggerTranslation()
    }

    func presentText(_ text: String, mode: TranslationSourceMode) {
        sourceMode = mode
        isRecognizingOCR = false
        permissionBanner = nil
        errorMessage = nil
        statusMessage = nil
        rawOCRText = nil
        mergedOCRText = nil
        sourceText = text
        triggerTranslation()
    }

    func presentPermissionPrompt(
        _ banner: TranslationPermissionBanner,
        mode: TranslationSourceMode,
        message: String
    ) {
        sourceMode = mode
        isRecognizingOCR = false
        isTranslating = false
        permissionBanner = banner
        errorMessage = nil
        statusMessage = message
        activeRequestID &+= 1
    }

    func presentStatusMessage(
        _ message: String,
        mode: TranslationSourceMode,
        clearTranslation: Bool = false
    ) {
        sourceMode = mode
        isRecognizingOCR = false
        isTranslating = false
        permissionBanner = nil
        errorMessage = nil
        statusMessage = message
        if clearTranslation {
            translatedText = ""
        }
        activeRequestID &+= 1
        focusSourceTextGeneration &+= 1
    }

    func clearContent() {
        sourceText = ""
        translatedText = ""
        rawOCRText = nil
        mergedOCRText = nil
        detectedSourceLanguageCode = nil
        resolvedTargetLanguageCode = nil
        errorMessage = nil
        statusMessage = nil
        permissionBanner = nil
        isRecognizingOCR = false
        isTranslating = false
        activeRequestID &+= 1
        focusSourceTextGeneration &+= 1
    }

    func setPinned(_ pinned: Bool) {
        guard isPinned != pinned else { return }
        isPinned = pinned
        onPinnedChanged?(pinned)
    }

    func togglePinned() {
        setPinned(!isPinned)
    }

    func setMergeLineBreaks(_ enabled: Bool) {
        guard mergeLineBreaks != enabled else { return }
        let previousExpected = enabled ? rawOCRText : mergedOCRText
        mergeLineBreaks = enabled
        onMergeLineBreaksChanged?(enabled)

        guard let rawOCRText, let mergedOCRText else { return }
        let nextText = enabled ? mergedOCRText : rawOCRText
        if previousExpected == nil || sourceText == previousExpected {
            sourceText = nextText
            triggerTranslation()
        }
    }

    func selectSourceLanguage(_ code: String) {
        guard sourceLanguageCode != code else { return }
        sourceLanguageCode = code
        if !sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            triggerTranslation()
        }
    }

    func selectTargetLanguage(_ code: String) {
        guard targetLanguageCode != code else { return }
        targetLanguageCode = code
        if !sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            triggerTranslation()
        }
    }

    func swapLanguages() {
        let currentSource = sourceLanguageCode == TranslationLanguageOption.autoCode
            ? (detectedSourceLanguageCode ?? primaryLanguageCode)
            : sourceLanguageCode
        let currentTarget = targetLanguageCode == TranslationLanguageOption.autoCode
            ? (resolvedTargetLanguageCode ?? secondaryLanguageCode)
            : targetLanguageCode

        guard currentSource != currentTarget else { return }
        sourceLanguageCode = currentTarget
        targetLanguageCode = currentSource

        if !sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            triggerTranslation()
        }
    }

    func triggerTranslation() {
        activeRequestID &+= 1
        let trimmed = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            translatedText = ""
            errorMessage = nil
            isTranslating = false
            return
        }

        let pair = TranslationLanguageResolver.resolvePair(
            for: trimmed,
            selectedSourceCode: sourceLanguageCode,
            selectedTargetCode: targetLanguageCode,
            primaryLanguageCode: primaryLanguageCode,
            secondaryLanguageCode: secondaryLanguageCode,
            supportedLanguages: supportedLanguages
        )

        detectedSourceLanguageCode = pair.detectedSourceCode
        resolvedTargetLanguageCode = pair.targetCode
        errorMessage = nil
        statusMessage = nil
        permissionBanner = nil
        isTranslating = true

        if var existing = configuration,
           existing.source == pair.sourceLanguage,
           existing.target == pair.targetLanguage {
            existing.invalidate()
            configuration = existing
        } else {
            configuration = TranslationSession.Configuration(
                source: pair.sourceLanguage,
                target: pair.targetLanguage
            )
        }
    }

    struct TranslationExecutionJob: Sendable {
        let requestID: Int
        let plan: TranslationParagraphSplitter.Plan
    }

    struct TranslationExecutionOutput: Sendable {
        let translatedText: String
        let detectedSourceLanguageCode: String?
        let resolvedTargetLanguageCode: String?
    }

    func beginExecution() -> TranslationExecutionJob? {
        let requestID = activeRequestID
        let textToTranslate = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !textToTranslate.isEmpty else {
            isTranslating = false
            return nil
        }

        let plan = TranslationParagraphSplitter.makePlan(from: textToTranslate)
        guard !plan.segments.isEmpty else {
            translatedText = ""
            isTranslating = false
            return nil
        }

        return TranslationExecutionJob(requestID: requestID, plan: plan)
    }

    func finishExecution(
        requestID: Int,
        output: TranslationExecutionOutput
    ) {
        guard requestID == activeRequestID else { return }
        translatedText = output.translatedText
        if let sourceCode = output.detectedSourceLanguageCode {
            detectedSourceLanguageCode = sourceCode
        }
        if let targetCode = output.resolvedTargetLanguageCode {
            resolvedTargetLanguageCode = targetCode
        }
        languagePairStatus = .installed
        errorMessage = nil
        isTranslating = false
    }

    func finishExecutionCancelled(requestID: Int) {
        guard requestID == activeRequestID else { return }
        isTranslating = false
    }

    func finishExecutionFailed(requestID: Int, error: Error) {
        guard requestID == activeRequestID else { return }
        isTranslating = false
        errorMessage = localizedErrorDescription(for: error)
    }

    nonisolated static func makeSessionAction(
        for state: TranslationPanelState
    ) -> (TranslationSession) async -> Void {
        { session in
            guard let job = await state.beginExecution() else { return }

            do {
                try await session.prepareTranslation()
                guard !Task.isCancelled else {
                    await state.finishExecutionCancelled(requestID: job.requestID)
                    return
                }

                var translatedByIndex: [Int: String] = [:]
                var observedSourceLanguage: Locale.Language?
                var observedTargetLanguage: Locale.Language?

                if job.plan.segments.count == 1, let single = job.plan.segments.first {
                    let response = try await session.translate(single.text)
                    translatedByIndex[single.lineIndex] = response.targetText
                    observedSourceLanguage = response.sourceLanguage
                    observedTargetLanguage = response.targetLanguage
                } else {
                    let requests = job.plan.segments.map { segment in
                        TranslationSession.Request(
                            sourceText: segment.text,
                            clientIdentifier: String(segment.lineIndex)
                        )
                    }
                    let responses = try await session.translations(from: requests)
                    for (offset, response) in responses.enumerated() {
                        let index = response.clientIdentifier.flatMap(Int.init)
                            ?? job.plan.segments[min(offset, job.plan.segments.count - 1)].lineIndex
                        translatedByIndex[index] = response.targetText
                        if observedSourceLanguage == nil {
                            observedSourceLanguage = response.sourceLanguage
                        }
                        if observedTargetLanguage == nil {
                            observedTargetLanguage = response.targetLanguage
                        }
                    }
                }

                guard !Task.isCancelled else {
                    await state.finishExecutionCancelled(requestID: job.requestID)
                    return
                }

                let assembled = TranslationParagraphSplitter.assemble(
                    plan: job.plan,
                    translatedByIndex: translatedByIndex
                )
                let output = TranslationExecutionOutput(
                    translatedText: assembled,
                    detectedSourceLanguageCode: observedSourceLanguage.map {
                        TranslationLanguageOption.canonicalCode(for: $0)
                    },
                    resolvedTargetLanguageCode: observedTargetLanguage.map {
                        TranslationLanguageOption.canonicalCode(for: $0)
                    }
                )
                await state.finishExecution(requestID: job.requestID, output: output)
            } catch is CancellationError {
                await state.finishExecutionCancelled(requestID: job.requestID)
            } catch {
                guard !Task.isCancelled else {
                    await state.finishExecutionCancelled(requestID: job.requestID)
                    return
                }
                await state.finishExecutionFailed(requestID: job.requestID, error: error)
            }
        }
    }

    func copyTranslatedText() {
        let trimmed = translatedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        onCopyText?(translatedText)
        showCopiedFeedback(.translation)
    }

    func copySourceText() {
        let trimmed = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        onCopyText?(sourceText)
        showCopiedFeedback(.source)
    }

    func requestScreenshotTranslate() {
        onRequestScreenshotTranslate?()
    }

    func openPermissionSettings() {
        switch permissionBanner {
        case .accessibility:
            onOpenAccessibilitySettings?()
        case .screenRecording:
            onOpenScreenRecordingSettings?()
        case nil:
            break
        }
    }

    func close() {
        onCloseRequested?()
    }

    private func showCopiedFeedback(_ kind: CopiedKind) {
        copiedFeedbackTask?.cancel()
        copiedKind = kind
        copiedFeedbackTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(1_500))
            guard !Task.isCancelled else { return }
            self?.copiedKind = nil
        }
    }

    private func localizedErrorDescription(for error: Error) -> String {
        if TranslationError.unableToIdentifyLanguage ~= error {
            return language.localized("无法自动识别原文语言，请在上方手动选择源语言后重试。")
        }
        if TranslationError.unsupportedLanguagePairing ~= error {
            return language.localized("Apple 系统翻译暂不支持当前语言组合，请切换目标语言。")
        }
        if TranslationError.unsupportedSourceLanguage ~= error {
            return language.localized("Apple 系统翻译暂不支持当前源语言。")
        }
        if TranslationError.unsupportedTargetLanguage ~= error {
            return language.localized("Apple 系统翻译暂不支持当前目标语言。")
        }
        if TranslationError.nothingToTranslate ~= error {
            return language.localized("没有可翻译的内容。")
        }
        if #available(macOS 26.0, *), TranslationError.notInstalled ~= error {
            return language.localized("尚未下载对应的离线翻译语言包，请重试或在系统设置中下载。")
        }
        return error.localizedDescription
    }
}
