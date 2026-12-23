import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Foundation

enum SelectedTextCaptureResult: Equatable, Sendable {
    case captured(String)
    case noSelection
    case accessibilityPermissionRequired
}

@MainActor
protocol SelectedTextCapturing {
    func captureSelectedText(
        suppressClipboardCapture: @escaping @MainActor (Bool) -> Void
    ) async -> SelectedTextCaptureResult
}

@MainActor
final class SelectedTextCaptureService: SelectedTextCapturing {
    typealias AccessibilityTrustedProvider = @MainActor () -> Bool
    typealias AccessibilitySelectedTextProvider = @MainActor () -> String?
    typealias CopyCommandPoster = @MainActor () -> Bool
    typealias ModifierFlagsProvider = @MainActor () -> CGEventFlags

    private struct PasteboardItemSnapshot {
        let representations: [(type: NSPasteboard.PasteboardType, data: Data)]
    }

    private let pasteboard: NSPasteboard
    private let suppressionToken: PasteboardSuppressionToken
    private let accessibilityTrustedProvider: AccessibilityTrustedProvider
    private let accessibilitySelectedTextProvider: AccessibilitySelectedTextProvider
    private let postCopyCommand: CopyCommandPoster
    private let modifierFlagsProvider: ModifierFlagsProvider
    private let copyPollAttempts: Int
    private let copyPollInterval: Duration
    private let modifierWaitAttempts: Int
    private let modifierWaitInterval: Duration

    init(
        pasteboard: NSPasteboard = .general,
        suppressionToken: PasteboardSuppressionToken = .process,
        accessibilityTrustedProvider: @escaping AccessibilityTrustedProvider = {
            PasteCoordinator.isAccessibilityTrusted(prompt: false)
        },
        accessibilitySelectedTextProvider: @escaping AccessibilitySelectedTextProvider = {
            SelectedTextCaptureService.readSelectedTextViaAccessibility()
        },
        postCopyCommand: @escaping CopyCommandPoster = {
            SelectedTextCaptureService.postCommandC()
        },
        modifierFlagsProvider: @escaping ModifierFlagsProvider = {
            CGEventSource.flagsState(.combinedSessionState)
        },
        copyPollAttempts: Int = 16,
        copyPollInterval: Duration = .milliseconds(20),
        modifierWaitAttempts: Int = 14,
        modifierWaitInterval: Duration = .milliseconds(18)
    ) {
        self.pasteboard = pasteboard
        self.suppressionToken = suppressionToken
        self.accessibilityTrustedProvider = accessibilityTrustedProvider
        self.accessibilitySelectedTextProvider = accessibilitySelectedTextProvider
        self.postCopyCommand = postCopyCommand
        self.modifierFlagsProvider = modifierFlagsProvider
        self.copyPollAttempts = copyPollAttempts
        self.copyPollInterval = copyPollInterval
        self.modifierWaitAttempts = modifierWaitAttempts
        self.modifierWaitInterval = modifierWaitInterval
    }

    func captureSelectedText(
        suppressClipboardCapture: @escaping @MainActor (Bool) -> Void
    ) async -> SelectedTextCaptureResult {
        guard accessibilityTrustedProvider() else {
            return .accessibilityPermissionRequired
        }

        if let directText = accessibilitySelectedTextProvider()?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !directText.isEmpty {
            return .captured(directText)
        }

        return await captureSelectedTextViaCopyFallback(
            suppressClipboardCapture: suppressClipboardCapture
        )
    }

    private func captureSelectedTextViaCopyFallback(
        suppressClipboardCapture: @escaping @MainActor (Bool) -> Void
    ) async -> SelectedTextCaptureResult {
        await waitForConflictingModifiersToRelease()

        let snapshot = snapshotPasteboard()
        let initialChangeCount = pasteboard.changeCount

        suppressClipboardCapture(true)
        defer { suppressClipboardCapture(false) }

        guard postCopyCommand() else {
            return .noSelection
        }

        var didChange = false
        for _ in 0..<max(1, copyPollAttempts) {
            try? await Task.sleep(for: copyPollInterval)
            guard !Task.isCancelled else {
                restorePasteboard(snapshot)
                return .noSelection
            }
            if pasteboard.changeCount != initialChangeCount {
                didChange = true
                break
            }
        }

        guard didChange else {
            return .noSelection
        }

        let capturedText = readPlainTextFromPasteboard()?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        restorePasteboard(snapshot)

        guard let capturedText, !capturedText.isEmpty else {
            return .noSelection
        }
        return .captured(capturedText)
    }

    private func waitForConflictingModifiersToRelease() async {
        let conflictingMask: CGEventFlags = [.maskAlternate, .maskShift, .maskControl]
        for _ in 0..<max(0, modifierWaitAttempts) {
            let flags = modifierFlagsProvider()
            if flags.intersection(conflictingMask).isEmpty {
                return
            }
            try? await Task.sleep(for: modifierWaitInterval)
            if Task.isCancelled { return }
        }
    }

    private func snapshotPasteboard() -> [PasteboardItemSnapshot] {
        guard let items = pasteboard.pasteboardItems, !items.isEmpty else {
            return []
        }

        return items.compactMap { item in
            var representations: [(type: NSPasteboard.PasteboardType, data: Data)] = []
            for type in item.types {
                if type == ClipletPasteboardMarker.pasteboardType {
                    continue
                }
                if type.rawValue.lowercased().contains("promise") {
                    continue
                }
                if let data = item.data(forType: type) {
                    representations.append((type, data))
                }
            }
            guard !representations.isEmpty else { return nil }
            return PasteboardItemSnapshot(representations: representations)
        }
    }

    private func restorePasteboard(_ snapshot: [PasteboardItemSnapshot]) {
        pasteboard.clearContents()
        guard !snapshot.isEmpty else { return }

        let restoredItems: [NSPasteboardItem] = snapshot.map { entry in
            let item = NSPasteboardItem()
            for representation in entry.representations {
                item.setData(representation.data, forType: representation.type)
            }
            return item
        }

        if let firstItem = restoredItems.first {
            ClipletPasteboardMarker.add(to: firstItem, token: suppressionToken)
        }
        pasteboard.writeObjects(restoredItems)
    }

    private func readPlainTextFromPasteboard() -> String? {
        if let direct = pasteboard.string(forType: .string), !direct.isEmpty {
            return direct
        }
        guard let items = pasteboard.pasteboardItems else { return nil }
        let strings = items.compactMap { item -> String? in
            if let text = item.string(forType: .string), !text.isEmpty {
                return text
            }
            if let rtfData = item.data(forType: .rtf),
               let attributed = try? NSAttributedString(
                   data: rtfData,
                   options: [.documentType: NSAttributedString.DocumentType.rtf],
                   documentAttributes: nil
               ),
               !attributed.string.isEmpty {
                return attributed.string
            }
            return nil
        }
        guard !strings.isEmpty else { return nil }
        return strings.joined(separator: "\n")
    }

    private static func readSelectedTextViaAccessibility() -> String? {
        let systemWide = AXUIElementCreateSystemWide()
        var focusedValue: CFTypeRef?
        let focusedStatus = AXUIElementCopyAttributeValue(
            systemWide,
            kAXFocusedUIElementAttribute as CFString,
            &focusedValue
        )
        guard focusedStatus == .success,
              let focusedRef = focusedValue,
              CFGetTypeID(focusedRef) == AXUIElementGetTypeID() else {
            return nil
        }
        let focusedElement = unsafeDowncast(focusedRef, to: AXUIElement.self)

        var selectedValue: CFTypeRef?
        let selectedStatus = AXUIElementCopyAttributeValue(
            focusedElement,
            kAXSelectedTextAttribute as CFString,
            &selectedValue
        )
        guard selectedStatus == .success,
              let selectedText = selectedValue as? String else {
            return nil
        }
        return selectedText
    }

    private static func postCommandC() -> Bool {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let keyDown = CGEvent(
                  keyboardEventSource: source,
                  virtualKey: CGKeyCode(kVK_ANSI_C),
                  keyDown: true
              ),
              let keyUp = CGEvent(
                  keyboardEventSource: source,
                  virtualKey: CGKeyCode(kVK_ANSI_C),
                  keyDown: false
              ) else {
            return false
        }

        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
        return true
    }
}
