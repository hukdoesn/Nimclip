import AppKit
import SwiftUI

enum TranslationPanelAnchor: Equatable {
    case nearPointer
    case centered
}

final class TranslationFloatingPanel: NSPanel {
    var onCancelOperation: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        if let onCancelOperation {
            onCancelOperation()
        } else {
            super.cancelOperation(sender)
        }
    }
}

@MainActor
final class TranslationPanelController: NSObject, NSWindowDelegate {
    static let defaultPanelSize = NSSize(width: 432, height: 448)
    static let minimumPanelSize = NSSize(width: 376, height: 340)
    static let maximumPanelSize = NSSize(width: 760, height: 760)

    let state: TranslationPanelState
    private(set) var panel: TranslationFloatingPanel?
    private var hostingController: NSHostingController<ScreenshotTranslationView>?
    private var outsideClickMonitor: Any?
    private var hasUserPositionedPanel = false
    private var lastSavedOrigin: CGPoint?
    private var isProgrammaticMove = false
    private(set) var isCapturingScreenshot = false

    init(state: TranslationPanelState = TranslationPanelState()) {
        self.state = state
        super.init()
        state.onCloseRequested = { [weak self] in
            self?.hide()
        }
        state.onPinnedChanged = { [weak self] _ in
            self?.updateWindowLevel()
        }
    }

    var isVisible: Bool {
        panel?.isVisible ?? false
    }

    var shouldAutoDismissOnOutsideInteraction: Bool {
        guard let panel, panel.isVisible else { return false }
        guard !state.isPinned else { return false }
        guard !state.isTranslating,
              !state.isRecognizingOCR,
              !isCapturingScreenshot else {
            return false
        }
        guard panel.attachedSheet == nil else { return false }
        return true
    }

    func show(
        anchor: TranslationPanelAnchor,
        appearance: NSAppearance? = nil,
        activateApplication: Bool = true
    ) {
        isCapturingScreenshot = false
        let panel = ensurePanel()
        if let appearance {
            panel.appearance = appearance
            hostingController?.view.appearance = appearance
        } else {
            let modeAppearance = state.appearanceMode.appearance
            panel.appearance = modeAppearance
            hostingController?.view.appearance = modeAppearance
        }

        let targetFrame = Self.preferredFrame(
            currentSize: panel.frame.size,
            anchor: anchor,
            pointerLocation: NSEvent.mouseLocation,
            visibleFrame: Self.activeVisibleFrame(for: NSEvent.mouseLocation),
            savedOrigin: hasUserPositionedPanel ? lastSavedOrigin : nil
        )
        isProgrammaticMove = true
        panel.setFrame(targetFrame, display: true)
        isProgrammaticMove = false

        updateWindowLevel()
        if activateApplication {
            NSApplication.shared.activate(ignoringOtherApps: true)
        }
        panel.makeKeyAndOrderFront(nil)
        startOutsideClickMonitor()
    }

    func hide() {
        stopOutsideClickMonitor()
        panel?.orderOut(nil)
    }

    func setCapturingScreenshot(_ capturing: Bool) {
        isCapturingScreenshot = capturing
        if capturing {
            stopOutsideClickMonitor()
            panel?.orderOut(nil)
        }
    }

    func applyAppearance(_ appearance: NSAppearance) {
        panel?.appearance = appearance
        hostingController?.view.appearance = appearance
    }

    func handleWorkspaceApplicationDidActivate(_ application: NSRunningApplication?) {
        guard let application,
              application.processIdentifier != ProcessInfo.processInfo.processIdentifier else {
            return
        }
        guard shouldAutoDismissOnOutsideInteraction else { return }
        hide()
    }

    func windowDidMove(_ notification: Notification) {
        guard !isProgrammaticMove,
              let window = notification.object as? NSWindow,
              window === panel else {
            return
        }
        hasUserPositionedPanel = true
        lastSavedOrigin = window.frame.origin
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              window === panel else {
            return
        }
        stopOutsideClickMonitor()
    }

    static func preferredFrame(
        currentSize: CGSize,
        anchor: TranslationPanelAnchor,
        pointerLocation: CGPoint,
        visibleFrame: CGRect,
        savedOrigin: CGPoint?
    ) -> CGRect {
        let width = min(
            max(currentSize.width, minimumPanelSize.width),
            min(maximumPanelSize.width, max(minimumPanelSize.width, visibleFrame.width - 24))
        )
        let height = min(
            max(currentSize.height, minimumPanelSize.height),
            min(maximumPanelSize.height, max(minimumPanelSize.height, visibleFrame.height - 24))
        )
        let size = CGSize(width: width, height: height)

        let rawOrigin: CGPoint
        if let savedOrigin {
            rawOrigin = savedOrigin
        } else {
            switch anchor {
            case .nearPointer:
                rawOrigin = CGPoint(
                    x: pointerLocation.x + 16,
                    y: pointerLocation.y - height - 16
                )
            case .centered:
                rawOrigin = CGPoint(
                    x: visibleFrame.midX - width / 2,
                    y: visibleFrame.midY - height / 2 + min(48, visibleFrame.height * 0.06)
                )
            }
        }

        let margin: CGFloat = 12
        let minX = visibleFrame.minX + margin
        let maxX = max(minX, visibleFrame.maxX - width - margin)
        let minY = visibleFrame.minY + margin
        let maxY = max(minY, visibleFrame.maxY - height - margin)

        let clampedOrigin = CGPoint(
            x: min(max(rawOrigin.x, minX), maxX),
            y: min(max(rawOrigin.y, minY), maxY)
        )
        return CGRect(origin: clampedOrigin, size: size)
    }

    private func ensurePanel() -> TranslationFloatingPanel {
        if let panel {
            return panel
        }

        let controller = NSHostingController(
            rootView: ScreenshotTranslationView(state: state)
        )
        controller.safeAreaRegions = []
        controller.view.appearance = state.appearanceMode.appearance
        hostingController = controller

        let panel = TranslationFloatingPanel(
            contentRect: NSRect(origin: .zero, size: Self.defaultPanelSize),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.contentViewController = controller
        panel.delegate = self
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.titlebarSeparatorStyle = .none
        panel.standardWindowButton(.closeButton)?.isHidden = true
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.isMovableByWindowBackground = true
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.minSize = Self.minimumPanelSize
        panel.maxSize = Self.maximumPanelSize
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isExcludedFromWindowsMenu = true
        panel.collectionBehavior = [
            .moveToActiveSpace,
            .fullScreenAuxiliary
        ]
        panel.onCancelOperation = { [weak self] in
            self?.hide()
        }
        self.panel = panel
        return panel
    }

    private func updateWindowLevel() {
        panel?.level = .floating
    }

    private func startOutsideClickMonitor() {
        guard outsideClickMonitor == nil else { return }
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            let mouseLocation = NSEvent.mouseLocation
            Task { @MainActor [weak self] in
                guard let self,
                      let panel = self.panel,
                      self.shouldAutoDismissOnOutsideInteraction else {
                    return
                }
                if !panel.frame.contains(mouseLocation) {
                    self.hide()
                }
            }
        }
    }

    private func stopOutsideClickMonitor() {
        guard let outsideClickMonitor else { return }
        NSEvent.removeMonitor(outsideClickMonitor)
        self.outsideClickMonitor = nil
    }

    private static func activeVisibleFrame(for pointerLocation: CGPoint) -> CGRect {
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(pointerLocation) }) {
            return screen.visibleFrame
        }
        return NSScreen.main?.visibleFrame
            ?? NSScreen.screens.first?.visibleFrame
            ?? CGRect(x: 0, y: 0, width: 1_440, height: 900)
    }
}
