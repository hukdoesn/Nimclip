import AppKit
import Carbon.HIToolbox
import SwiftData
import SwiftUI
import XCTest
@testable import Cliplet

/// Documentation captures use the shipping views with isolated example data.
/// They do not read clipboard history, download language packs, or translate online.
@MainActor
final class TranslationDocumentationTests: XCTestCase {
    func testTranslationPanelDocumentationScreenshots() throws {
        for language in [NimclipLanguage.simplifiedChinese, .english] {
            // The panel is resizable in the app. Give the longer English
            // language names and Copy Translation label enough room.
            let panelWidth = language == .english ? 600 : 432
            let canvasWidth = panelWidth * 2 + 256
            let canvas = DocumentationCanvas(frame: NSRect(x: 0, y: 0, width: canvasWidth, height: 620))
            let window = makeWindow(for: canvas)
            defer { window.close() }

            for (index, appearance) in [NSAppearance.Name.aqua, .darkAqua].enumerated() {
                let state = makeExampleState(language: language, appearance: appearance)
                addLiveView(
                    ScreenshotTranslationView(state: state),
                    to: canvas,
                    frame: NSRect(x: 84 + index * (panelWidth + 88), y: 86, width: panelWidth, height: 448),
                    appearance: appearance
                )
            }

            try saveScreenshot(canvas, name: "nimclip-translation-themes\(suffix(for: language))")
        }
    }

    func testTranslationSettingsDocumentationScreenshots() throws {
        for language in [NimclipLanguage.simplifiedChinese, .english] {
            let light = try makeSettingsFixture(language: language, appearance: .light, slot: 0)
            let dark = try makeSettingsFixture(language: language, appearance: .dark, slot: 1)
            defer {
                light.cleanup()
                dark.cleanup()
            }
            let canvas = DocumentationCanvas(frame: NSRect(x: 0, y: 0, width: 1640, height: 700))
            let window = makeWindow(for: canvas)
            defer { window.close() }

            addLiveView(
                SettingsView(
                    viewModel: light.viewModel,
                    navigation: NimclipSettingsNavigation(selectedPane: .translation)
                ),
                to: canvas,
                frame: NSRect(x: 100, y: 90, width: 660, height: 520),
                appearance: .aqua
            )
            let darkView = addLiveView(
                SettingsView(
                    viewModel: dark.viewModel,
                    navigation: NimclipSettingsNavigation(selectedPane: .translation)
                ),
                to: canvas,
                frame: NSRect(x: 880, y: 90, width: 660, height: 520),
                appearance: .darkAqua
            )

            // The second window shows the lower part of the same settings page,
            // so the image covers preferences and permissions as well as shortcuts.
            canvas.layoutSubtreeIfNeeded()
            let scrollView = try XCTUnwrap(firstScrollView(in: darkView))
            let documentView = try XCTUnwrap(scrollView.documentView)
            let bottom = documentView.isFlipped
                ? max(documentView.bounds.minY, documentView.bounds.maxY - scrollView.contentView.bounds.height)
                : documentView.bounds.minY
            scrollView.contentView.scroll(to: NSPoint(x: 0, y: bottom))
            scrollView.reflectScrolledClipView(scrollView.contentView)

            try saveScreenshot(canvas, name: "nimclip-translation-settings-themes\(suffix(for: language))")
        }
    }

    private func makeExampleState(
        language: NimclipLanguage,
        appearance: NSAppearance.Name
    ) -> TranslationPanelState {
        let state = TranslationPanelState(
            language: language,
            appearanceMode: appearance == .darkAqua ? .dark : .light
        )
        state.presentOCRResult(
            ClipboardOCRTranslationResult(
                rawText: "Focus on the words, not the windows.\n\nSelect text or capture a region of the\nscreen. Translate it on your Mac, then\ncopy the result and keep working.",
                mergedText: "Focus on the words, not the windows.\n\nSelect text or capture a region of the screen. Translate it on your Mac, then copy the result and keep working."
            ),
            mode: .screenshot
        )
        // A prepared result makes screenshots reproducible and avoids initiating
        // an Apple Translation session or displaying a language-download prompt.
        state.configuration = nil
        state.isTranslating = false
        state.translatedText = "专注于文字，不必来回切换窗口。\n\n选中文字或截取屏幕区域，在 Mac 上完成翻译，再复制译文继续工作。"
        state.detectedSourceLanguageCode = "en"
        state.resolvedTargetLanguageCode = "zh-Hans"
        state.isPinned = true
        return state
    }

    private func makeSettingsFixture(
        language: NimclipLanguage,
        appearance: NimclipAppearanceMode,
        slot: Int
    ) throws -> DocumentationSettingsFixture {
        let schema = Schema([ClipboardItem.self, ClipTag.self, AppSettings.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: configuration)
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("NimclipDocumentation-\(UUID().uuidString)", isDirectory: true)
        let store = try ClipboardStore(modelContainer: container, imagesDirectory: directory)
        let keys = slot == 0
            ? [kVK_F13, kVK_F14, kVK_F15, kVK_F16]
            : [kVK_F17, kVK_F18, kVK_F19, kVK_F20]
        let modifiers = UInt32(cmdKey | optionKey | controlKey | shiftKey)
        // Register only isolated test shortcuts, never the user's live shortcuts.
        try store.updateSettings(
            hotKeyKeyCode: UInt32(keys[0]),
            hotKeyModifiers: modifiers,
            selectionTranslateHotKey: .init(keyCode: UInt32(keys[1]), modifiers: modifiers),
            screenshotTranslateHotKey: .init(keyCode: UInt32(keys[2]), modifiers: modifiers),
            inputTranslateHotKey: .init(keyCode: UInt32(keys[3]), modifiers: modifiers),
            appearanceMode: appearance,
            language: language,
            automaticImageTextRecognition: false,
            automaticUpdateChecksEnabled: false
        )
        let pasteboard = NSPasteboard(name: .init("NimclipDocumentation-\(UUID().uuidString)"))
        let monitor = ClipboardMonitor(pasteboard: pasteboard, pollingInterval: .seconds(3_600))
        let viewModel = ClipletViewModel(store: store, monitor: monitor, translationPasteboard: pasteboard)
        // Keep this screenshot-only setup outside the shipping API. The view
        // model displays the active registry's shortcuts, so suspend its private
        // registry before preparing the defaults. No default shortcut is ever
        // registered with macOS by this fixture.
        let registry = try XCTUnwrap(
            Mirror(reflecting: viewModel).children.compactMap {
                $0.value as? GlobalHotKeyRegistry
            }.first
        )
        registry.setSuspended(true)
        for action in GlobalHotKeyAction.allCases {
            try registry.register(action.defaultShortcut, for: action) {}
        }
        // Show the documented defaults in the in-memory settings, without
        // re-registering them or changing the user's persistent preferences.
        try store.updateSettings(
            hotKeyKeyCode: GlobalHotKeyShortcut.defaultPaste.keyCode,
            hotKeyModifiers: GlobalHotKeyShortcut.defaultPaste.modifiers,
            selectionTranslateHotKey: .defaultSelectionTranslate,
            screenshotTranslateHotKey: .defaultScreenshotTranslate,
            inputTranslateHotKey: .defaultInputTranslate
        )
        XCTAssertTrue(registry.isSuspended)
        XCTAssertEqual(viewModel.hotKeyDisplay(for: .selectionTranslate), "⌥D")
        XCTAssertEqual(viewModel.hotKeyDisplay(for: .screenshotTranslate), "⌥S")
        XCTAssertEqual(viewModel.hotKeyDisplay(for: .inputTranslate), "⌥A")
        viewModel.dismissToast()
        return DocumentationSettingsFixture(viewModel: viewModel, pasteboard: pasteboard, directory: directory)
    }

    private func makeWindow(for canvas: NSView) -> NSWindow {
        let window = NSWindow(contentRect: canvas.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = canvas
        return window
    }

    @discardableResult
    private func addLiveView<Content: View>(
        _ content: Content,
        to canvas: DocumentationCanvas,
        frame: NSRect,
        appearance: NSAppearance.Name
    ) -> NSView {
        let container = NSView(frame: frame)
        container.wantsLayer = true
        container.layer?.cornerRadius = 12
        container.layer?.masksToBounds = true
        let view = NSHostingView(rootView: content)
        view.appearance = NSAppearance(named: appearance)
        view.frame = container.bounds
        container.addSubview(view)
        canvas.addSubview(container)
        canvas.cardFrames.append(frame)
        view.layoutSubtreeIfNeeded()
        return view
    }

    private func saveScreenshot(_ canvas: NSView, name: String) throws {
        canvas.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(canvas.bounds.width * 2),
            pixelsHigh: Int(canvas.bounds.height * 2),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ))
        bitmap.size = canvas.bounds.size
        canvas.cacheDisplay(in: canvas.bounds, to: bitmap)
        let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        XCTAssertGreaterThan(data.count, 30_000)
        XCTAssertEqual(bitmap.pixelsWide, Int(canvas.bounds.width * 2))
        XCTAssertEqual(bitmap.pixelsHigh, Int(canvas.bounds.height * 2))
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.png")
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)

        if let output = ProcessInfo.processInfo.environment["CLIPLET_DOCUMENTATION_OUTPUT_DIR"], !output.isEmpty {
            let directory = URL(fileURLWithPath: output, isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: directory.appendingPathComponent("\(name).png"), options: .atomic)
        }
    }

    private func firstScrollView(in view: NSView) -> NSScrollView? {
        if let scrollView = view as? NSScrollView { return scrollView }
        return view.subviews.lazy.compactMap { self.firstScrollView(in: $0) }.first
    }

    private func suffix(for language: NimclipLanguage) -> String {
        language == .english ? "-en" : ""
    }
}

@MainActor
private final class DocumentationCanvas: NSView {
    var cardFrames: [NSRect] = []
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSGradient(
            starting: NSColor(srgbRed: 0.976, green: 0.973, blue: 0.969, alpha: 1),
            ending: NSColor(srgbRed: 0.953, green: 0.965, blue: 0.980, alpha: 1)
        )?.draw(in: bounds, angle: 0)
        for frame in cardFrames {
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.22)
            shadow.shadowBlurRadius = 24
            shadow.shadowOffset = NSSize(width: 0, height: -8)
            shadow.set()
            NSColor.white.setFill()
            NSBezierPath(roundedRect: frame, xRadius: 12, yRadius: 12).fill()
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}

@MainActor
private struct DocumentationSettingsFixture {
    let viewModel: ClipletViewModel
    let pasteboard: NSPasteboard
    let directory: URL

    func cleanup() {
        viewModel.shutdown()
        pasteboard.releaseGlobally()
        try? FileManager.default.removeItem(at: directory)
    }
}
