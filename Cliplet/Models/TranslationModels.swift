import Foundation
import NaturalLanguage

enum TranslationSourceMode: String, Equatable, Sendable {
    case selection
    case screenshot
    case input
    case clipboardText
    case clipboardImage

    func title(in language: NimclipLanguage) -> String {
        switch self {
        case .selection:
            return language.localized("划词翻译")
        case .screenshot:
            return language.localized("截图翻译")
        case .input:
            return language.localized("输入翻译")
        case .clipboardText:
            return language.localized("剪贴板翻译")
        case .clipboardImage:
            return language.localized("图片翻译")
        }
    }

    var systemImage: String {
        switch self {
        case .selection:
            return "text.cursor"
        case .screenshot:
            return "viewfinder"
        case .input:
            return "character.bubble"
        case .clipboardText:
            return "doc.on.clipboard"
        case .clipboardImage:
            return "photo"
        }
    }
}

enum TranslationPermissionBanner: Equatable, Sendable {
    case accessibility
    case screenRecording
}

struct TranslationLanguageOption: Identifiable, Hashable, Sendable {
    static let autoCode = "auto"

    static let auto = TranslationLanguageOption(code: autoCode)

    static let presets: [TranslationLanguageOption] = [
        TranslationLanguageOption(code: "zh-Hans"),
        TranslationLanguageOption(code: "zh-Hant"),
        TranslationLanguageOption(code: "en"),
        TranslationLanguageOption(code: "ja"),
        TranslationLanguageOption(code: "ko"),
        TranslationLanguageOption(code: "fr"),
        TranslationLanguageOption(code: "de"),
        TranslationLanguageOption(code: "es"),
        TranslationLanguageOption(code: "pt"),
        TranslationLanguageOption(code: "ru"),
        TranslationLanguageOption(code: "it"),
        TranslationLanguageOption(code: "ar"),
        TranslationLanguageOption(code: "th"),
        TranslationLanguageOption(code: "vi"),
        TranslationLanguageOption(code: "id"),
        TranslationLanguageOption(code: "nl"),
        TranslationLanguageOption(code: "pl"),
        TranslationLanguageOption(code: "tr"),
        TranslationLanguageOption(code: "uk"),
        TranslationLanguageOption(code: "hi")
    ]

    let code: String

    var id: String { code }

    var isAuto: Bool { code == Self.autoCode }

    func displayName(in appLanguage: NimclipLanguage) -> String {
        if isAuto {
            return appLanguage.localized("自动检测")
        }

        switch code {
        case "zh-Hans":
            return appLanguage.localized("简体中文")
        case "zh-Hant":
            return appLanguage.localized("繁体中文")
        case "en":
            return appLanguage.localized("英语")
        case "ja":
            return appLanguage.localized("日语")
        case "ko":
            return appLanguage.localized("韩语")
        case "fr":
            return appLanguage.localized("法语")
        case "de":
            return appLanguage.localized("德语")
        case "es":
            return appLanguage.localized("西班牙语")
        case "pt":
            return appLanguage.localized("葡萄牙语")
        case "ru":
            return appLanguage.localized("俄语")
        case "it":
            return appLanguage.localized("意大利语")
        case "ar":
            return appLanguage.localized("阿拉伯语")
        case "th":
            return appLanguage.localized("泰语")
        case "vi":
            return appLanguage.localized("越南语")
        case "id":
            return appLanguage.localized("印尼语")
        case "nl":
            return appLanguage.localized("荷兰语")
        case "pl":
            return appLanguage.localized("波兰语")
        case "tr":
            return appLanguage.localized("土耳其语")
        case "uk":
            return appLanguage.localized("乌克兰语")
        case "hi":
            return appLanguage.localized("印地语")
        default:
            return appLanguage.locale.localizedString(forIdentifier: code)
                ?? code
        }
    }

    static func targetAutoDisplayName(
        in appLanguage: NimclipLanguage,
        primaryCode: String,
        secondaryCode: String
    ) -> String {
        let primary = TranslationLanguageOption(code: primaryCode)
            .displayName(in: appLanguage)
        let secondary = TranslationLanguageOption(code: secondaryCode)
            .displayName(in: appLanguage)
        return appLanguage.localizedFormat("自动（%@ ⇄ %@）", primary, secondary)
    }

    static func canonicalCode(for language: Locale.Language) -> String {
        let languageCode = language.languageCode?.identifier.lowercased()
            ?? language.minimalIdentifier.lowercased()
        if languageCode == "zh" {
            let script = language.script?.identifier.lowercased()
            let region = language.region?.identifier.uppercased()
            if script == "hant" || region == "TW" || region == "HK" || region == "MO" {
                return "zh-Hant"
            }
            return "zh-Hans"
        }
        return languageCode
    }

    static func preferredRegion(for code: String) -> String? {
        switch code {
        case "en":
            return "US"
        case "zh-Hans":
            return "CN"
        case "zh-Hant":
            return "TW"
        case "ja":
            return "JP"
        case "ko":
            return "KR"
        case "fr":
            return "FR"
        case "de":
            return "DE"
        case "es":
            return "ES"
        case "pt":
            return "BR"
        case "it":
            return "IT"
        case "ru":
            return "RU"
        case "ar":
            return "AE"
        case "th":
            return "TH"
        case "vi":
            return "VN"
        case "id":
            return "ID"
        case "nl":
            return "NL"
        case "pl":
            return "PL"
        case "tr":
            return "TR"
        case "uk":
            return "UA"
        case "hi":
            return "IN"
        default:
            return nil
        }
    }

    static func localeLanguage(
        for code: String,
        supportedLanguages: [Locale.Language]
    ) -> Locale.Language {
        let candidates = supportedLanguages.filter { canonicalCode(for: $0) == code }
        if !candidates.isEmpty {
            if let preferredRegion = preferredRegion(for: code),
               let regionMatch = candidates.first(where: {
                   $0.region?.identifier.uppercased() == preferredRegion
               }) {
                return regionMatch
            }
            return candidates[0]
        }

        switch code {
        case "zh-Hans":
            return Locale.Language(
                languageCode: .chinese,
                script: .hanSimplified,
                region: .chinaMainland
            )
        case "zh-Hant":
            return Locale.Language(
                languageCode: .chinese,
                script: .hanTraditional,
                region: .taiwan
            )
        case "en":
            return Locale.Language(
                languageCode: .english,
                region: .unitedStates
            )
        default:
            if let preferredRegion = preferredRegion(for: code) {
                return Locale.Language(identifier: "\(code)-\(preferredRegion)")
            }
            return Locale.Language(identifier: code)
        }
    }

    static func availableOptions(
        from supportedLanguages: [Locale.Language]
    ) -> [TranslationLanguageOption] {
        guard !supportedLanguages.isEmpty else {
            return presets
        }

        let supportedCodes = Set(supportedLanguages.map(canonicalCode(for:)))
        var ordered = presets.filter { supportedCodes.contains($0.code) }
        var seen = Set(ordered.map(\.code))

        for language in supportedLanguages {
            let code = canonicalCode(for: language)
            if seen.insert(code).inserted {
                ordered.append(TranslationLanguageOption(code: code))
            }
        }
        return ordered.isEmpty ? presets : ordered
    }
}

struct ResolvedTranslationPair: Equatable, Sendable {
    let sourceCode: String?
    let targetCode: String
    let detectedSourceCode: String?
    let sourceLanguage: Locale.Language?
    let targetLanguage: Locale.Language
}

enum TranslationLanguageResolver {
    static func detectLanguageCode(for text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let scriptHint = scriptLanguageHint(for: trimmed)
        if scriptHint == "ja" || scriptHint == "ko" {
            return scriptHint
        }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(trimmed)

        let hypotheses = recognizer.languageHypotheses(withMaximum: 2)
        if let dominant = recognizer.dominantLanguage,
           dominant != .undetermined,
           let mapped = canonicalCode(for: dominant) {
            let confidence = hypotheses[dominant] ?? 0
            let isConfident = confidence >= 0.55 || trimmed.count >= 16
            if isConfident {
                // Short ASCII technical terms can occasionally be misclassified
                // as non-Latin or rare European languages; trust Han hint if Han dominates.
                if scriptHint == "zh-Hans", mapped != "zh-Hans", mapped != "zh-Hant" {
                    return "zh-Hans"
                }
                if mapped == "zh-Hant" || mapped == "zh-Hans" {
                    return disambiguateChineseVariant(for: trimmed, detected: mapped)
                }
                return mapped
            }
        }

        return scriptHint
    }

    private static func disambiguateChineseVariant(
        for text: String,
        detected: String
    ) -> String {
        guard detected == "zh-Hant" else { return detected }
        let simplified = text.applyingTransform(
            StringTransform("Traditional-Simplified"),
            reverse: false
        )
        // Characters shared by both scripts (e.g. "你好", "你好世界") are often
        // labeled zh-Hant by NLLanguageRecognizer; keep zh-Hant only when the
        // text actually contains traditional-specific characters.
        return simplified == text ? "zh-Hans" : "zh-Hant"
    }

    static func resolvePair(
        for text: String,
        selectedSourceCode: String,
        selectedTargetCode: String,
        primaryLanguageCode: String,
        secondaryLanguageCode: String,
        supportedLanguages: [Locale.Language] = []
    ) -> ResolvedTranslationPair {
        let detected = detectLanguageCode(for: text)

        let effectiveSourceCode: String?
        if selectedSourceCode == TranslationLanguageOption.autoCode {
            effectiveSourceCode = detected
        } else {
            effectiveSourceCode = selectedSourceCode
        }

        var effectiveTargetCode: String
        if selectedTargetCode == TranslationLanguageOption.autoCode {
            if let source = effectiveSourceCode,
               isSameLanguageGroup(source, primaryLanguageCode) {
                effectiveTargetCode = secondaryLanguageCode
            } else {
                effectiveTargetCode = primaryLanguageCode
            }
        } else {
            effectiveTargetCode = selectedTargetCode
        }

        if let source = effectiveSourceCode,
           source == effectiveTargetCode {
            effectiveTargetCode = alternateLanguageCode(
                excluding: source,
                primary: primaryLanguageCode,
                secondary: secondaryLanguageCode
            )
        }

        let sourceLanguage = effectiveSourceCode.map {
            TranslationLanguageOption.localeLanguage(
                for: $0,
                supportedLanguages: supportedLanguages
            )
        }
        let targetLanguage = TranslationLanguageOption.localeLanguage(
            for: effectiveTargetCode,
            supportedLanguages: supportedLanguages
        )

        return ResolvedTranslationPair(
            sourceCode: effectiveSourceCode,
            targetCode: effectiveTargetCode,
            detectedSourceCode: detected,
            sourceLanguage: sourceLanguage,
            targetLanguage: targetLanguage
        )
    }

    private static func isSameLanguageGroup(_ lhs: String, _ rhs: String) -> Bool {
        if lhs == rhs { return true }
        let chineseCodes: Set<String> = ["zh-Hans", "zh-Hant"]
        return chineseCodes.contains(lhs) && chineseCodes.contains(rhs)
    }

    private static func alternateLanguageCode(
        excluding code: String,
        primary: String,
        secondary: String
    ) -> String {
        if code != primary {
            return primary
        }
        if code != secondary {
            return secondary
        }
        return code == "en" ? "zh-Hans" : "en"
    }

    private static func canonicalCode(for language: NLLanguage) -> String? {
        switch language {
        case .simplifiedChinese:
            return "zh-Hans"
        case .traditionalChinese:
            return "zh-Hant"
        case .english:
            return "en"
        case .japanese:
            return "ja"
        case .korean:
            return "ko"
        case .french:
            return "fr"
        case .german:
            return "de"
        case .spanish:
            return "es"
        case .portuguese:
            return "pt"
        case .russian:
            return "ru"
        case .italian:
            return "it"
        case .arabic:
            return "ar"
        case .thai:
            return "th"
        case .vietnamese:
            return "vi"
        case .indonesian:
            return "id"
        case .dutch:
            return "nl"
        case .polish:
            return "pl"
        case .turkish:
            return "tr"
        case .ukrainian:
            return "uk"
        case .hindi:
            return "hi"
        default:
            return language.rawValue
        }
    }

    private static func scriptLanguageHint(for text: String) -> String? {
        var hanCount = 0
        var kanaCount = 0
        var hangulCount = 0
        var cyrillicCount = 0
        var arabicCount = 0
        var thaiCount = 0
        var latinCount = 0

        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x3040...0x309F, 0x30A0...0x30FF:
                kanaCount += 1
            case 0xAC00...0xD7AF, 0x1100...0x11FF, 0x3130...0x318F:
                hangulCount += 1
            case 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF:
                hanCount += 1
            case 0x0400...0x04FF:
                cyrillicCount += 1
            case 0x0600...0x06FF:
                arabicCount += 1
            case 0x0E00...0x0E7F:
                thaiCount += 1
            case 0x0041...0x005A, 0x0061...0x007A, 0x00C0...0x024F:
                latinCount += 1
            default:
                break
            }
        }

        if kanaCount > 0 { return "ja" }
        if hangulCount > 0 { return "ko" }
        if hanCount > 0 && hanCount * 2 >= latinCount { return "zh-Hans" }
        if cyrillicCount > latinCount { return "ru" }
        if arabicCount > latinCount { return "ar" }
        if thaiCount > latinCount { return "th" }
        if latinCount > 0 { return "en" }
        if hanCount > 0 { return "zh-Hans" }
        return nil
    }
}

struct TranslationParagraphSegment: Equatable, Sendable {
    let lineIndex: Int
    let text: String
}

enum TranslationParagraphSplitter {
    struct Plan: Equatable, Sendable {
        let lines: [String]
        let segments: [TranslationParagraphSegment]
    }

    static func makePlan(from text: String) -> Plan {
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.components(separatedBy: "\n")
        var segments: [TranslationParagraphSegment] = []
        for (index, line) in lines.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                segments.append(
                    TranslationParagraphSegment(lineIndex: index, text: trimmed)
                )
            }
        }
        return Plan(lines: lines, segments: segments)
    }

    static func assemble(
        plan: Plan,
        translatedByIndex: [Int: String]
    ) -> String {
        guard !plan.lines.isEmpty else { return "" }
        var output = plan.lines
        for segment in plan.segments {
            if let translated = translatedByIndex[segment.lineIndex] {
                output[segment.lineIndex] = translated
            }
        }
        return output.joined(separator: "\n")
    }
}
