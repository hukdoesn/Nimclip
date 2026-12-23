import AppKit
import Carbon.HIToolbox
import SwiftData
import SwiftUI
import Translation
import XCTest
@testable import Cliplet

@MainActor
final class TranslationFeatureTests: XCTestCase {
    func testAppSettingsTranslationShortcutDefaultsAndPersistence() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanup() }

        XCTAssertEqual(
            fixture.store.settings.shortcut(for: .showClipboard),
            GlobalHotKeyShortcut.defaultPaste
        )
        XCTAssertEqual(
            fixture.store.settings.shortcut(for: .selectionTranslate),
            GlobalHotKeyShortcut(
                keyCode: UInt32(kVK_ANSI_D),
                modifiers: UInt32(optionKey)
            )
        )
        XCTAssertEqual(
            fixture.store.settings.shortcut(for: .screenshotTranslate),
            GlobalHotKeyShortcut(
                keyCode: UInt32(kVK_ANSI_S),
                modifiers: UInt32(optionKey)
            )
        )
        XCTAssertEqual(
            fixture.store.settings.shortcut(for: .inputTranslate),
            GlobalHotKeyShortcut(
                keyCode: UInt32(kVK_ANSI_A),
                modifiers: UInt32(optionKey)
            )
        )
        XCTAssertEqual(fixture.store.settings.translationPrimaryLanguageCode, "zh-Hans")
        XCTAssertEqual(fixture.store.settings.translationSecondaryLanguageCode, "en")
        XCTAssertTrue(fixture.store.settings.translationMergeLineBreaks)

        let customScreenshot = GlobalHotKeyShortcut(
            keyCode: UInt32(kVK_ANSI_T),
            modifiers: UInt32(cmdKey | shiftKey)
        )
        try fixture.store.updateSettings(
            screenshotTranslateHotKey: customScreenshot,
            translationPrimaryLanguageCode: "ja",
            translationSecondaryLanguageCode: "en",
            translationMergeLineBreaks: false
        )

        XCTAssertEqual(
            fixture.store.settings.shortcut(for: .screenshotTranslate),
            customScreenshot
        )
        XCTAssertEqual(fixture.store.settings.translationPrimaryLanguageCode, "ja")
        XCTAssertEqual(fixture.store.settings.translationSecondaryLanguageCode, "en")
        XCTAssertFalse(fixture.store.settings.translationMergeLineBreaks)
    }

    func testGlobalHotKeyRegistryDetectsInRegistryConflictsAndSupportsSuspend() throws {
        let registry = try GlobalHotKeyRegistry(signature: 0x54535431) // "TST1"
        let modifiers = UInt32(controlKey | optionKey | shiftKey)
        let showShortcut = GlobalHotKeyShortcut(keyCode: UInt32(kVK_ANSI_1), modifiers: modifiers)
        let selectionShortcut = GlobalHotKeyShortcut(keyCode: UInt32(kVK_ANSI_2), modifiers: modifiers)
        let screenshotShortcut = GlobalHotKeyShortcut(keyCode: UInt32(kVK_ANSI_3), modifiers: modifiers)
        let inputShortcut = GlobalHotKeyShortcut(keyCode: UInt32(kVK_ANSI_4), modifiers: modifiers)

        try registry.register(showShortcut, for: .showClipboard) {}
        try registry.register(selectionShortcut, for: .selectionTranslate) {}
        try registry.register(screenshotShortcut, for: .screenshotTranslate) {}
        try registry.register(inputShortcut, for: .inputTranslate) {}

        XCTAssertEqual(
            registry.conflictingAction(
                for: screenshotShortcut,
                excluding: .inputTranslate
            ),
            .screenshotTranslate
        )

        XCTAssertThrowsError(
            try registry.reconfigure(
                to: screenshotShortcut,
                for: .inputTranslate
            )
        ) { error in
            XCTAssertEqual(error as? GlobalHotKeyError, .conflict)
        }

        registry.setSuspended(true)
        XCTAssertTrue(registry.isSuspended)
        registry.setSuspended(false)
        XCTAssertFalse(registry.isSuspended)
        XCTAssertEqual(registry.shortcut(for: .inputTranslate), inputShortcut)
    }

    func testOCRLineMergerHandlesWrappedEnglishCJKAndParagraphBreaks() {
        let englishWrapped = [
            ClipboardRecognizedTextLine(
                text: "Apple's built-in trans-",
                boundingBox: CGRect(x: 0.05, y: 0.80, width: 0.85, height: 0.05)
            ),
            ClipboardRecognizedTextLine(
                text: "lation works locally on macOS.",
                boundingBox: CGRect(x: 0.05, y: 0.73, width: 0.62, height: 0.05)
            ),
            ClipboardRecognizedTextLine(
                text: "Second paragraph starts here.",
                boundingBox: CGRect(x: 0.05, y: 0.56, width: 0.70, height: 0.05)
            )
        ]

        XCTAssertEqual(
            ClipboardImageTextLineMerger.merge(englishWrapped, mergeLineBreaks: true),
            "Apple's built-in translation works locally on macOS.\n\nSecond paragraph starts here."
        )
        XCTAssertEqual(
            ClipboardImageTextLineMerger.merge(englishWrapped, mergeLineBreaks: false),
            "Apple's built-in trans-\nlation works locally on macOS.\nSecond paragraph starts here."
        )

        let chineseWrapped = [
            ClipboardRecognizedTextLine(
                text: "这是第一行自动折行的中文",
                boundingBox: CGRect(x: 0.05, y: 0.80, width: 0.88, height: 0.05)
            ),
            ClipboardRecognizedTextLine(
                text: "内容并且不需要插入空格。",
                boundingBox: CGRect(x: 0.05, y: 0.73, width: 0.60, height: 0.05)
            ),
            ClipboardRecognizedTextLine(
                text: "1. 列表项应该独立成段",
                boundingBox: CGRect(x: 0.05, y: 0.66, width: 0.50, height: 0.05)
            )
        ]

        XCTAssertEqual(
            ClipboardImageTextLineMerger.merge(chineseWrapped, mergeLineBreaks: true),
            "这是第一行自动折行的中文内容并且不需要插入空格。\n\n1. 列表项应该独立成段"
        )
    }

    func testTranslationLanguageResolverHandlesAutoDirectionAndCanonicalLanguages() {
        // Put en-GB intentionally before en-US to verify US English is preferred.
        let supported = [
            Locale.Language(identifier: "en-GB"),
            Locale.Language(identifier: "en-US"),
            Locale.Language(identifier: "zh-Hans-CN"),
            Locale.Language(identifier: "zh-Hant-TW"),
            Locale.Language(identifier: "ja-JP"),
            Locale.Language(identifier: "ko-KR")
        ]

        // Fallback before supportedLanguages finishes loading should also target en-US / zh-Hans-CN.
        let fallbackPair = TranslationLanguageResolver.resolvePair(
            for: "Hello",
            selectedSourceCode: TranslationLanguageOption.autoCode,
            selectedTargetCode: TranslationLanguageOption.autoCode,
            primaryLanguageCode: "zh-Hans",
            secondaryLanguageCode: "en",
            supportedLanguages: []
        )
        XCTAssertEqual(fallbackPair.sourceLanguage?.region?.identifier, "US")
        XCTAssertEqual(fallbackPair.targetLanguage.region?.identifier, "CN")

        let enToZh = TranslationLanguageResolver.resolvePair(
            for: "Hello",
            selectedSourceCode: TranslationLanguageOption.autoCode,
            selectedTargetCode: TranslationLanguageOption.autoCode,
            primaryLanguageCode: "zh-Hans",
            secondaryLanguageCode: "en",
            supportedLanguages: supported
        )
        XCTAssertEqual(enToZh.sourceCode, "en")
        XCTAssertEqual(enToZh.targetCode, "zh-Hans")
        XCTAssertEqual(enToZh.sourceLanguage, Locale.Language(identifier: "en-US"))
        XCTAssertEqual(enToZh.targetLanguage, Locale.Language(identifier: "zh-Hans-CN"))

        let zhToEn = TranslationLanguageResolver.resolvePair(
            for: "你好",
            selectedSourceCode: TranslationLanguageOption.autoCode,
            selectedTargetCode: TranslationLanguageOption.autoCode,
            primaryLanguageCode: "zh-Hans",
            secondaryLanguageCode: "en",
            supportedLanguages: supported
        )
        XCTAssertEqual(zhToEn.sourceCode, "zh-Hans")
        XCTAssertEqual(zhToEn.targetCode, "en")

        let zhHantToEn = TranslationLanguageResolver.resolvePair(
            for: "繁體中文測試",
            selectedSourceCode: TranslationLanguageOption.autoCode,
            selectedTargetCode: TranslationLanguageOption.autoCode,
            primaryLanguageCode: "zh-Hans",
            secondaryLanguageCode: "en",
            supportedLanguages: supported
        )
        XCTAssertEqual(zhHantToEn.sourceCode, "zh-Hant")
        XCTAssertEqual(zhHantToEn.targetCode, "en")

        let jaToZh = TranslationLanguageResolver.resolvePair(
            for: "こんにちは世界",
            selectedSourceCode: TranslationLanguageOption.autoCode,
            selectedTargetCode: TranslationLanguageOption.autoCode,
            primaryLanguageCode: "zh-Hans",
            secondaryLanguageCode: "en",
            supportedLanguages: supported
        )
        XCTAssertEqual(jaToZh.sourceCode, "ja")
        XCTAssertEqual(jaToZh.targetCode, "zh-Hans")

        let koToZh = TranslationLanguageResolver.resolvePair(
            for: "안녕하세요",
            selectedSourceCode: TranslationLanguageOption.autoCode,
            selectedTargetCode: TranslationLanguageOption.autoCode,
            primaryLanguageCode: "zh-Hans",
            secondaryLanguageCode: "en",
            supportedLanguages: supported
        )
        XCTAssertEqual(koToZh.sourceCode, "ko")
        XCTAssertEqual(koToZh.targetCode, "zh-Hans")

        let flippedSameTarget = TranslationLanguageResolver.resolvePair(
            for: "你好世界",
            selectedSourceCode: TranslationLanguageOption.autoCode,
            selectedTargetCode: "zh-Hans",
            primaryLanguageCode: "zh-Hans",
            secondaryLanguageCode: "en",
            supportedLanguages: supported
        )
        XCTAssertEqual(flippedSameTarget.sourceCode, "zh-Hans")
        XCTAssertEqual(flippedSameTarget.targetCode, "en")
    }

    func testParagraphSplitterPreservesBlankLinesAndReassemblesByIndex() {
        let input = "First line\n\nSecond line\nThird line"
        let plan = TranslationParagraphSplitter.makePlan(from: input)

        XCTAssertEqual(plan.segments.map(\.lineIndex), [0, 2, 3])
        XCTAssertEqual(plan.segments.map(\.text), ["First line", "Second line", "Third line"])

        let assembled = TranslationParagraphSplitter.assemble(
            plan: plan,
            translatedByIndex: [
                0: "第一行",
                2: "第二行",
                3: "第三行"
            ]
        )
        XCTAssertEqual(assembled, "第一行\n\n第二行\n第三行")
    }

    func testTranslationPanelStateInvalidatesConfigurationWhenLanguagePairRepeats() throws {
        let state = TranslationPanelState()

        state.presentText("Hello world", mode: .selection)
        let firstConfiguration = try XCTUnwrap(state.configuration)
        let firstVersion = firstConfiguration.version
        XCTAssertTrue(state.isTranslating)

        state.presentText("Good morning", mode: .selection)
        let secondConfiguration = try XCTUnwrap(state.configuration)
        XCTAssertEqual(secondConfiguration.source, firstConfiguration.source)
        XCTAssertEqual(secondConfiguration.target, firstConfiguration.target)
        XCTAssertGreaterThan(secondConfiguration.version, firstVersion)

        let requestBeforeSwap = state.activeRequestID
        state.swapLanguages()
        XCTAssertGreaterThan(state.activeRequestID, requestBeforeSwap)
        XCTAssertEqual(state.sourceLanguageCode, "zh-Hans")
        XCTAssertEqual(state.targetLanguageCode, "en")
    }

    func testTranslationPanelStateTogglesOCRLineBreaksWithoutReRunningOCR() {
        let state = TranslationPanelState(mergeLineBreaks: true)
        let ocr = ClipboardOCRTranslationResult(
            rawText: "Hello\nworld",
            mergedText: "Hello world"
        )

        state.presentOCRResult(ocr, mode: .screenshot)
        XCTAssertEqual(state.sourceText, "Hello world")
        XCTAssertTrue(state.canToggleOCRLineMerge)

        let previousRequestID = state.activeRequestID
        state.setMergeLineBreaks(false)
        XCTAssertEqual(state.sourceText, "Hello\nworld")
        XCTAssertGreaterThan(state.activeRequestID, previousRequestID)

        state.setMergeLineBreaks(true)
        XCTAssertEqual(state.sourceText, "Hello world")
    }

    func testTranslationPanelControllerIsKeyableAndSuppressesDismissWhileBusy() {
        let state = TranslationPanelState()
        state.presentText("Hello world", mode: .selection)
        state.isTranslating = false
        state.translatedText = "你好，世界"
        let controller = TranslationPanelController(state: state)

        controller.show(anchor: .centered, appearance: NSAppearance(named: .aqua), activateApplication: false)
        defer { controller.hide() }

        if let snapshotDirectory = ProcessInfo.processInfo.environment["CLIPLET_SNAPSHOT_DIR"],
           !snapshotDirectory.isEmpty,
           let contentView = controller.panel?.contentView {
            contentView.layoutSubtreeIfNeeded()
            if let bitmap = contentView.bitmapImageRepForCachingDisplay(in: contentView.bounds),
               let data = {
                   contentView.cacheDisplay(in: contentView.bounds, to: bitmap)
                   return bitmap.representation(using: .png, properties: [:])
               }() {
                let dir = URL(fileURLWithPath: snapshotDirectory, isDirectory: true)
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                try? data.write(to: dir.appendingPathComponent("translation-real-panel-light.png"))
            }
        }

        let panel = controller.panel
        XCTAssertNotNil(panel)
        XCTAssertTrue(panel?.canBecomeKey ?? false)
        XCTAssertTrue(panel?.canBecomeMain ?? false)
        XCTAssertEqual(panel?.hidesOnDeactivate, false)
        XCTAssertEqual(panel?.level, .floating)
        XCTAssertEqual(panel?.titlebarSeparatorStyle, NSTitlebarSeparatorStyle.none)
        if let panel, let contentView = panel.contentView {
            XCTAssertEqual(contentView.frame.height, panel.frame.height, accuracy: 1)
        }
        XCTAssertTrue(panel?.collectionBehavior.contains(.moveToActiveSpace) ?? false)
        XCTAssertTrue(panel?.collectionBehavior.contains(.fullScreenAuxiliary) ?? false)
        if let hostingController = panel?.contentViewController as? NSHostingController<ScreenshotTranslationView> {
            XCTAssertTrue(hostingController.safeAreaRegions.isEmpty)
        } else {
            XCTFail("Expected NSHostingController<ScreenshotTranslationView>")
        }

        XCTAssertTrue(controller.shouldAutoDismissOnOutsideInteraction)

        state.isTranslating = true
        XCTAssertFalse(controller.shouldAutoDismissOnOutsideInteraction)
        state.isTranslating = false

        state.setPinned(true)
        XCTAssertFalse(controller.shouldAutoDismissOnOutsideInteraction)
        state.setPinned(false)

        XCTAssertTrue(controller.shouldAutoDismissOnOutsideInteraction)

        let visibleFrame = CGRect(x: 0, y: 0, width: 1_280, height: 800)
        let clamped = TranslationPanelController.preferredFrame(
            currentSize: CGSize(width: 460, height: 500),
            anchor: .nearPointer,
            pointerLocation: CGPoint(x: 1_250, y: 30),
            visibleFrame: visibleFrame,
            savedOrigin: nil
        )
        XCTAssertTrue(visibleFrame.contains(clamped))
    }

    func testSelectedTextCaptureServiceUsesAccessibilityFirstAndRestoresPasteboardOnFallback() async {
        let pasteboard = NSPasteboard(
            name: .init("ClipletTests.selection.\(UUID().uuidString)")
        )
        let token = PasteboardSuppressionToken(rawValue: "test-selection-token")

        let unauthorized = SelectedTextCaptureService(
            pasteboard: pasteboard,
            suppressionToken: token,
            accessibilityTrustedProvider: { false }
        )
        let unauthorizedResult = await unauthorized.captureSelectedText { _ in }
        XCTAssertEqual(unauthorizedResult, .accessibilityPermissionRequired)

        let directService = SelectedTextCaptureService(
            pasteboard: pasteboard,
            suppressionToken: token,
            accessibilityTrustedProvider: { true },
            accessibilitySelectedTextProvider: { "  Selected via AX  " },
            postCopyCommand: {
                XCTFail("Fallback copy should not run when AXSelectedText succeeds")
                return false
            }
        )
        let directResult = await directService.captureSelectedText { _ in }
        XCTAssertEqual(directResult, .captured("Selected via AX"))

        pasteboard.clearContents()
        pasteboard.setString("Original clipboard content", forType: .string)
        var suppressionHistory: [Bool] = []

        let fallbackService = SelectedTextCaptureService(
            pasteboard: pasteboard,
            suppressionToken: token,
            accessibilityTrustedProvider: { true },
            accessibilitySelectedTextProvider: { nil },
            postCopyCommand: {
                pasteboard.clearContents()
                pasteboard.setString("Copied from webview", forType: .string)
                return true
            },
            modifierFlagsProvider: { [] },
            copyPollAttempts: 3,
            copyPollInterval: .milliseconds(5),
            modifierWaitAttempts: 1,
            modifierWaitInterval: .milliseconds(1)
        )

        let fallbackResult = await fallbackService.captureSelectedText { suppressed in
            suppressionHistory.append(suppressed)
        }
        XCTAssertEqual(fallbackResult, .captured("Copied from webview"))
        XCTAssertEqual(suppressionHistory, [true, false])
        XCTAssertEqual(pasteboard.string(forType: .string), "Original clipboard content")
        XCTAssertTrue(ClipletPasteboardMarker.isPresent(on: pasteboard, token: token))
    }

    func testScreenCaptureServiceHandlesSuccessCancellationAndOverlap() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClipletScreenCaptureTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let cancelledService = ScreenCaptureService(temporaryDirectory: tempDir) { _ in
            return 0
        }
        let cancelled = try await cancelledService.captureInteractiveSelection()
        XCTAssertEqual(cancelled, .cancelled)

        let successService = ScreenCaptureService(temporaryDirectory: tempDir) { outputURL in
            try Data([0x89, 0x50, 0x4E, 0x47]).write(to: outputURL)
            return 0
        }
        let captured = try await successService.captureInteractiveSelection()
        guard case let .captured(fileURL) = captured else {
            return XCTFail("Expected captured file URL")
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: fileURL.path))
        try? FileManager.default.removeItem(at: fileURL)

        let slowService = ScreenCaptureService(temporaryDirectory: tempDir) { _ in
            try await Task.sleep(for: .milliseconds(120))
            return 0
        }
        let firstTask = Task { try await slowService.captureInteractiveSelection() }
        try await Task.sleep(for: .milliseconds(25))
        do {
            _ = try await slowService.captureInteractiveSelection()
            XCTFail("Expected concurrent capture to throw alreadyCapturing")
        } catch let error as ScreenCaptureError {
            XCTAssertEqual(error, .alreadyCapturing)
        }
        _ = try await firstTask.value
    }

    func testViewModelTranslationWorkflowsForScreenshotSelectionInputAndClipboardItems() async throws {
        let tempCaptureDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClipletVMTranslation-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempCaptureDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempCaptureDir) }

        let fakeImageURL = tempCaptureDir.appendingPathComponent("snip.png")
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: fakeImageURL)

        let mockCapture = MockScreenCaptureService(result: .captured(fakeImageURL))
        let mockSelection = MockSelectedTextCaptureService(result: .captured("Selection phrase"))
        let mockOCR = MockTranslationOCRRecognizer(
            result: ClipboardOCRTranslationResult(
                rawText: "Screenshot\nline",
                mergedText: "Screenshot line"
            )
        )

        let fixture = try makeFixture(
            imageTextRecognizer: mockOCR,
            screenCaptureService: mockCapture,
            selectedTextCaptureService: mockSelection
        )
        defer { fixture.cleanup() }

        var presentations: [TranslationPanelAnchor] = []
        fixture.viewModel.onTranslationPanelPresentationRequested = { anchor in
            presentations.append(anchor)
        }

        // Input translate
        fixture.viewModel.requestInputTranslate()
        XCTAssertEqual(fixture.viewModel.translationState.sourceMode, .input)
        XCTAssertEqual(presentations.last, .centered)

        // Selection translate
        fixture.viewModel.requestSelectionTranslate()
        try await waitUntil {
            fixture.viewModel.translationState.sourceMode == .selection
                && fixture.viewModel.translationState.sourceText == "Selection phrase"
        }
        XCTAssertEqual(presentations.last, .nearPointer)

        // Screenshot translate (and temp file cleanup)
        fixture.viewModel.requestScreenshotTranslate()
        try await waitUntil {
            fixture.viewModel.translationState.sourceMode == .screenshot
                && fixture.viewModel.translationState.sourceText == "Screenshot line"
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: fakeImageURL.path))

        // Clipboard text item translate
        let textItem = try fixture.store.ingestText("Clipboard text entry", sourceAppName: "Notes")
        fixture.viewModel.translateClipboardItem(textItem)
        XCTAssertEqual(fixture.viewModel.translationState.sourceMode, .clipboardText)
        XCTAssertEqual(fixture.viewModel.translationState.sourceText, "Clipboard text entry")
        XCTAssertEqual(presentations.last, .centered)

        // Clipboard image item translate
        let pngData = try XCTUnwrap(
            Data(
                base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
            )
        )
        let imageItem = try fixture.store.ingestImage(pngData, sourceAppName: "Preview")
        fixture.viewModel.translateClipboardItem(imageItem)
        try await waitUntil {
            fixture.viewModel.translationState.sourceMode == .clipboardImage
                && fixture.viewModel.translationState.sourceText == "Screenshot line"
        }
    }

    func testTranslationPanelAndSettingsRenderInLightDarkAndBothLanguages() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanup() }

        let state = TranslationPanelState()
        state.presentOCRResult(
            ClipboardOCRTranslationResult(
                rawText: "SwiftUI makes\ntranslation easy.",
                mergedText: "SwiftUI makes translation easy."
            ),
            mode: .screenshot
        )
        state.isTranslating = false
        state.translatedText = "SwiftUI 让翻译变得简单。"

        let navigation = NimclipSettingsNavigation(selectedPane: .translation)

        for language in [NimclipLanguage.simplifiedChinese, .english] {
            state.language = language
            fixture.viewModel.language = language
            for appearanceName in [NSAppearance.Name.aqua, .darkAqua] {
                let mode: NimclipAppearanceMode = appearanceName == .darkAqua ? .dark : .light
                state.appearanceMode = mode
                fixture.viewModel.appearanceMode = mode
                fixture.viewModel.dismissToast()

                let panelData = try render(
                    ScreenshotTranslationView(state: state),
                    size: TranslationPanelController.defaultPanelSize,
                    appearanceName: appearanceName,
                    snapshotName: "translation-panel-\(language.rawValue)-\(appearanceName.rawValue)"
                )
                XCTAssertGreaterThan(panelData.count, 10_000)

                let settingsData = try render(
                    SettingsView(viewModel: fixture.viewModel, navigation: navigation),
                    size: NSSize(width: 660, height: 520),
                    appearanceName: appearanceName,
                    snapshotName: "translation-settings-\(language.rawValue)-\(appearanceName.rawValue)"
                )
                XCTAssertGreaterThan(settingsData.count, 15_000)
            }
        }
    }

    private struct Fixture {
        let directory: URL
        let store: ClipboardStore
        let viewModel: ClipletViewModel

        @MainActor
        func cleanup() {
            viewModel.shutdown()
            try? FileManager.default.removeItem(at: directory)
        }
    }

    private func makeFixture(
        imageTextRecognizer: any ClipboardImageTextRecognizing = ClipboardImageTextRecognizer(),
        screenCaptureService: any ScreenCapturing = MockScreenCaptureService(result: .cancelled),
        selectedTextCaptureService: (any SelectedTextCapturing)? = MockSelectedTextCaptureService(result: .noSelection)
    ) throws -> Fixture {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClipletTranslationTests-\(UUID().uuidString)", isDirectory: true)
        let schema = Schema([ClipboardItem.self, ClipTag.self, AppSettings.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: configuration)
        let store = try ClipboardStore(
            modelContainer: container,
            imagesDirectory: directory.appendingPathComponent("Images", isDirectory: true)
        )
        let monitor = ClipboardMonitor(
            pasteboard: NSPasteboard(name: .init("ClipletTests.monitor.\(UUID().uuidString)")),
            pollingInterval: .seconds(60)
        )
        let pasteboard = NSPasteboard(name: .init("ClipletTests.translate.\(UUID().uuidString)"))
        let viewModel = ClipletViewModel(
            store: store,
            monitor: monitor,
            imageTextRecognizer: imageTextRecognizer,
            screenCaptureService: screenCaptureService,
            selectedTextCaptureService: selectedTextCaptureService,
            translationPasteboard: pasteboard
        )
        return Fixture(directory: directory, store: store, viewModel: viewModel)
    }

    private func waitUntil(
        timeout: Duration = .seconds(2),
        condition: @MainActor () -> Bool
    ) async throws {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(15))
        }
        XCTAssertTrue(condition(), "Timed out waiting for async condition")
    }

    private func render<Content: View>(
        _ content: Content,
        size: NSSize,
        appearanceName: NSAppearance.Name,
        snapshotName: String? = nil
    ) throws -> Data {
        let hostingView = NSHostingView(rootView: content)
        hostingView.frame = NSRect(origin: .zero, size: size)
        hostingView.appearance = NSAppearance(named: appearanceName)

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: appearanceName)
        window.contentView = hostingView
        hostingView.layoutSubtreeIfNeeded()

        guard let bitmap = hostingView.bitmapImageRepForCachingDisplay(in: hostingView.bounds) else {
            throw XCTSkip("Could not create bitmap image rep")
        }
        hostingView.cacheDisplay(in: hostingView.bounds, to: bitmap)
        guard let data = bitmap.representation(using: .png, properties: [:]) else {
            throw XCTSkip("Could not encode PNG")
        }
        if let snapshotName,
           let snapshotDirectory = ProcessInfo.processInfo.environment["CLIPLET_SNAPSHOT_DIR"],
           !snapshotDirectory.isEmpty {
            let directoryURL = URL(fileURLWithPath: snapshotDirectory, isDirectory: true)
            try? FileManager.default.createDirectory(
                at: directoryURL,
                withIntermediateDirectories: true
            )
            try? data.write(to: directoryURL.appendingPathComponent("\(snapshotName).png"))
        }
        window.orderOut(nil)
        return data
    }
}

private struct MockScreenCaptureService: ScreenCapturing {
    let result: ScreenCaptureResult

    func captureInteractiveSelection() async throws -> ScreenCaptureResult {
        result
    }
}

@MainActor
private struct MockSelectedTextCaptureService: SelectedTextCapturing {
    let result: SelectedTextCaptureResult

    func captureSelectedText(
        suppressClipboardCapture: @escaping @MainActor (Bool) -> Void
    ) async -> SelectedTextCaptureResult {
        suppressClipboardCapture(true)
        suppressClipboardCapture(false)
        return result
    }
}

private struct MockTranslationOCRRecognizer: ClipboardImageTextRecognizing {
    let result: ClipboardOCRTranslationResult

    func recognizeText(at _: URL) async throws -> String {
        result.rawText
    }

    func recognizeTextForTranslation(at _: URL) async throws -> ClipboardOCRTranslationResult {
        result
    }
}
