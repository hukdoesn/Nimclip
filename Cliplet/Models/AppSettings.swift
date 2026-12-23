import Carbon.HIToolbox
import Foundation
import SwiftData

@Model
final class AppSettings {
    static let defaultHistoryLimit = 500
    static let defaultRetentionDays = 2
    static let previousDefaultRetentionDays = 7
    static let legacyDefaultRetentionDays = 30
    static let earlierDefaultRetentionDays = [
        previousDefaultRetentionDays,
        legacyDefaultRetentionDays
    ]
    static let defaultTranslationPrimaryLanguageCode = "zh-Hans"
    static let defaultTranslationSecondaryLanguageCode = "en"

    @Attribute(.unique) var id: UUID
    var historyLimit: Int
    var retentionDays: Int
    var hotKeyKeyCode: UInt32
    var hotKeyModifiers: UInt32
    var selectionTranslateHotKeyKeyCodeValue: UInt32?
    var selectionTranslateHotKeyModifiersValue: UInt32?
    var screenshotTranslateHotKeyKeyCodeValue: UInt32?
    var screenshotTranslateHotKeyModifiersValue: UInt32?
    var inputTranslateHotKeyKeyCodeValue: UInt32?
    var inputTranslateHotKeyModifiersValue: UInt32?
    var translationPrimaryLanguageCodeValue: String?
    var translationSecondaryLanguageCodeValue: String?
    var translationMergeLineBreaksValue: Bool?
    var launchAtLogin: Bool
    var appearanceModeRawValue: String = "dark"
    var hasExplicitAppearanceSelection: Bool = false
    var languageRawValue: String = NimclipLanguage.defaultLanguage.rawValue
    var automaticImageTextRecognitionValue: Bool?
    var automaticUpdateChecksEnabledValue: Bool?
    var createdAt: Date
    var updatedAt: Date

    var selectionTranslateHotKeyKeyCode: UInt32 {
        get {
            selectionTranslateHotKeyKeyCodeValue
                ?? GlobalHotKeyShortcut.defaultSelectionTranslate.keyCode
        }
        set { selectionTranslateHotKeyKeyCodeValue = newValue }
    }

    var selectionTranslateHotKeyModifiers: UInt32 {
        get {
            selectionTranslateHotKeyModifiersValue
                ?? GlobalHotKeyShortcut.defaultSelectionTranslate.modifiers
        }
        set { selectionTranslateHotKeyModifiersValue = newValue }
    }

    var screenshotTranslateHotKeyKeyCode: UInt32 {
        get {
            screenshotTranslateHotKeyKeyCodeValue
                ?? GlobalHotKeyShortcut.defaultScreenshotTranslate.keyCode
        }
        set { screenshotTranslateHotKeyKeyCodeValue = newValue }
    }

    var screenshotTranslateHotKeyModifiers: UInt32 {
        get {
            screenshotTranslateHotKeyModifiersValue
                ?? GlobalHotKeyShortcut.defaultScreenshotTranslate.modifiers
        }
        set { screenshotTranslateHotKeyModifiersValue = newValue }
    }

    var inputTranslateHotKeyKeyCode: UInt32 {
        get {
            inputTranslateHotKeyKeyCodeValue
                ?? GlobalHotKeyShortcut.defaultInputTranslate.keyCode
        }
        set { inputTranslateHotKeyKeyCodeValue = newValue }
    }

    var inputTranslateHotKeyModifiers: UInt32 {
        get {
            inputTranslateHotKeyModifiersValue
                ?? GlobalHotKeyShortcut.defaultInputTranslate.modifiers
        }
        set { inputTranslateHotKeyModifiersValue = newValue }
    }

    var translationPrimaryLanguageCode: String {
        get {
            translationPrimaryLanguageCodeValue
                ?? Self.defaultTranslationPrimaryLanguageCode
        }
        set { translationPrimaryLanguageCodeValue = newValue }
    }

    var translationSecondaryLanguageCode: String {
        get {
            translationSecondaryLanguageCodeValue
                ?? Self.defaultTranslationSecondaryLanguageCode
        }
        set { translationSecondaryLanguageCodeValue = newValue }
    }

    var translationMergeLineBreaks: Bool {
        get { translationMergeLineBreaksValue ?? true }
        set { translationMergeLineBreaksValue = newValue }
    }

    var automaticImageTextRecognition: Bool {
        get { automaticImageTextRecognitionValue ?? true }
        set { automaticImageTextRecognitionValue = newValue }
    }

    var automaticUpdateChecksEnabled: Bool {
        get { automaticUpdateChecksEnabledValue ?? true }
        set { automaticUpdateChecksEnabledValue = newValue }
    }

    func shortcut(for action: GlobalHotKeyAction) -> GlobalHotKeyShortcut {
        switch action {
        case .showClipboard:
            return GlobalHotKeyShortcut(
                keyCode: hotKeyKeyCode,
                modifiers: hotKeyModifiers
            )
        case .selectionTranslate:
            return GlobalHotKeyShortcut(
                keyCode: selectionTranslateHotKeyKeyCode,
                modifiers: selectionTranslateHotKeyModifiers
            )
        case .screenshotTranslate:
            return GlobalHotKeyShortcut(
                keyCode: screenshotTranslateHotKeyKeyCode,
                modifiers: screenshotTranslateHotKeyModifiers
            )
        case .inputTranslate:
            return GlobalHotKeyShortcut(
                keyCode: inputTranslateHotKeyKeyCode,
                modifiers: inputTranslateHotKeyModifiers
            )
        }
    }

    func setShortcut(
        _ shortcut: GlobalHotKeyShortcut,
        for action: GlobalHotKeyAction
    ) {
        switch action {
        case .showClipboard:
            hotKeyKeyCode = shortcut.keyCode
            hotKeyModifiers = shortcut.modifiers
        case .selectionTranslate:
            selectionTranslateHotKeyKeyCode = shortcut.keyCode
            selectionTranslateHotKeyModifiers = shortcut.modifiers
        case .screenshotTranslate:
            screenshotTranslateHotKeyKeyCode = shortcut.keyCode
            screenshotTranslateHotKeyModifiers = shortcut.modifiers
        case .inputTranslate:
            inputTranslateHotKeyKeyCode = shortcut.keyCode
            inputTranslateHotKeyModifiers = shortcut.modifiers
        }
    }

    init(
        id: UUID = UUID(),
        historyLimit: Int = AppSettings.defaultHistoryLimit,
        retentionDays: Int = AppSettings.defaultRetentionDays,
        hotKeyKeyCode: UInt32 = 9,
        hotKeyModifiers: UInt32 = 768,
        selectionTranslateHotKeyKeyCode: UInt32? = nil,
        selectionTranslateHotKeyModifiers: UInt32? = nil,
        screenshotTranslateHotKeyKeyCode: UInt32? = nil,
        screenshotTranslateHotKeyModifiers: UInt32? = nil,
        inputTranslateHotKeyKeyCode: UInt32? = nil,
        inputTranslateHotKeyModifiers: UInt32? = nil,
        translationPrimaryLanguageCode: String? = nil,
        translationSecondaryLanguageCode: String? = nil,
        translationMergeLineBreaks: Bool? = nil,
        launchAtLogin: Bool = false,
        appearanceMode: NimclipAppearanceMode = .defaultMode,
        hasExplicitAppearanceSelection: Bool = false,
        language: NimclipLanguage = .defaultLanguage,
        automaticImageTextRecognition: Bool = true,
        automaticUpdateChecksEnabled: Bool = true,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.historyLimit = historyLimit
        self.retentionDays = retentionDays
        self.hotKeyKeyCode = hotKeyKeyCode
        self.hotKeyModifiers = hotKeyModifiers
        self.selectionTranslateHotKeyKeyCodeValue = selectionTranslateHotKeyKeyCode
        self.selectionTranslateHotKeyModifiersValue = selectionTranslateHotKeyModifiers
        self.screenshotTranslateHotKeyKeyCodeValue = screenshotTranslateHotKeyKeyCode
        self.screenshotTranslateHotKeyModifiersValue = screenshotTranslateHotKeyModifiers
        self.inputTranslateHotKeyKeyCodeValue = inputTranslateHotKeyKeyCode
        self.inputTranslateHotKeyModifiersValue = inputTranslateHotKeyModifiers
        self.translationPrimaryLanguageCodeValue = translationPrimaryLanguageCode
        self.translationSecondaryLanguageCodeValue = translationSecondaryLanguageCode
        self.translationMergeLineBreaksValue = translationMergeLineBreaks
        self.launchAtLogin = launchAtLogin
        self.appearanceModeRawValue = appearanceMode.rawValue
        self.hasExplicitAppearanceSelection = hasExplicitAppearanceSelection
        self.languageRawValue = language.rawValue
        self.automaticImageTextRecognitionValue = automaticImageTextRecognition
        self.automaticUpdateChecksEnabledValue = automaticUpdateChecksEnabled
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
