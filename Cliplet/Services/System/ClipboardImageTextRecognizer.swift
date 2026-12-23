import CoreGraphics
import Foundation
import ImageIO
import Vision

struct ClipboardRecognizedTextLine: Equatable, Sendable {
    let text: String
    let boundingBox: CGRect
}

struct ClipboardOCRTranslationResult: Equatable, Sendable {
    let rawText: String
    let mergedText: String

    func text(mergingLineBreaks: Bool) -> String {
        mergingLineBreaks ? mergedText : rawText
    }
}

enum ClipboardImageTextLineMerger {
    static func merge(
        _ lines: [ClipboardRecognizedTextLine],
        mergeLineBreaks: Bool
    ) -> String {
        let cleaned = lines.compactMap { line -> ClipboardRecognizedTextLine? in
            let trimmed = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            return ClipboardRecognizedTextLine(
                text: trimmed,
                boundingBox: line.boundingBox
            )
        }
        guard !cleaned.isEmpty else { return "" }

        let sorted = sortInReadingOrder(cleaned)
        let visualRows = groupIntoVisualRows(sorted)

        guard mergeLineBreaks else {
            return visualRows.map(\.text).joined(separator: "\n")
        }

        let blockMinX = visualRows.map(\.boundingBox.minX).min() ?? 0
        let blockMaxX = visualRows.map(\.boundingBox.maxX).max() ?? 1

        var result = visualRows[0].text
        for index in 1..<visualRows.count {
            let previous = visualRows[index - 1]
            let current = visualRows[index]

            if shouldBreakParagraph(
                from: previous,
                to: current,
                blockMinX: blockMinX,
                blockMaxX: blockMaxX
            ) {
                result += "\n\n" + current.text
            } else {
                result = joinWrappedLine(result, with: current.text)
            }
        }
        return result
    }

    private static func sortInReadingOrder(
        _ lines: [ClipboardRecognizedTextLine]
    ) -> [ClipboardRecognizedTextLine] {
        lines.sorted { lhs, rhs in
            let verticalTolerance = min(lhs.boundingBox.height, rhs.boundingBox.height) * 0.45
            if abs(lhs.boundingBox.midY - rhs.boundingBox.midY) <= max(verticalTolerance, 0.006) {
                return lhs.boundingBox.minX < rhs.boundingBox.minX
            }
            return lhs.boundingBox.midY > rhs.boundingBox.midY
        }
    }

    private static func groupIntoVisualRows(
        _ sortedLines: [ClipboardRecognizedTextLine]
    ) -> [ClipboardRecognizedTextLine] {
        var rows: [ClipboardRecognizedTextLine] = []
        for line in sortedLines {
            if let last = rows.last, isOnSameVisualRow(last, line) {
                let mergedText = joinInlineFragments(last.text, line.text)
                let mergedBox = last.boundingBox.union(line.boundingBox)
                rows[rows.count - 1] = ClipboardRecognizedTextLine(
                    text: mergedText,
                    boundingBox: mergedBox
                )
            } else {
                rows.append(line)
            }
        }
        return rows
    }

    private static func isOnSameVisualRow(
        _ previous: ClipboardRecognizedTextLine,
        _ current: ClipboardRecognizedTextLine
    ) -> Bool {
        let minHeight = max(min(previous.boundingBox.height, current.boundingBox.height), 0.008)
        let sameVerticalBand = abs(previous.boundingBox.midY - current.boundingBox.midY) <= minHeight * 0.45
        let continuesRight = current.boundingBox.minX >= previous.boundingBox.maxX - 0.02
        return sameVerticalBand && continuesRight
    }

    private static func shouldBreakParagraph(
        from previous: ClipboardRecognizedTextLine,
        to current: ClipboardRecognizedTextLine,
        blockMinX: CGFloat,
        blockMaxX: CGFloat
    ) -> Bool {
        let lineHeight = max(previous.boundingBox.height, current.boundingBox.height, 0.01)
        let verticalGap = previous.boundingBox.minY - current.boundingBox.maxY
        if verticalGap > lineHeight * 0.75 {
            return true
        }

        if startsWithListMarker(current.text) {
            return true
        }

        let blockWidth = max(blockMaxX - blockMinX, 0.01)
        let indent = current.boundingBox.minX - blockMinX
        if indent > max(lineHeight * 1.1, blockWidth * 0.06) {
            return true
        }

        let trailingRatio = (blockMaxX - previous.boundingBox.maxX) / blockWidth
        if endsWithParagraphTerminator(previous.text), trailingRatio > 0.16 {
            return true
        }

        return false
    }

    private static func joinWrappedLine(_ previous: String, with next: String) -> String {
        if previous.hasSuffix("-"),
           let beforeHyphen = previous.dropLast().last,
           beforeHyphen.isASCII,
           beforeHyphen.isLetter,
           let nextFirst = next.first,
           nextFirst.isASCII,
           nextFirst.isLowercase {
            return String(previous.dropLast()) + next
        }
        return joinInlineFragments(previous, next)
    }

    private static func joinInlineFragments(_ left: String, _ right: String) -> String {
        guard let lastScalar = left.unicodeScalars.last,
              let firstScalar = right.unicodeScalars.first else {
            return left + right
        }

        if isCJKOrFullWidth(lastScalar) || isCJKOrFullWidth(firstScalar) {
            if isCJKOrFullWidth(lastScalar) && isCJKOrFullWidth(firstScalar) {
                return left + right
            }
            if isClosingOrOpeningPunctuation(lastScalar) || isClosingOrOpeningPunctuation(firstScalar) {
                return left + right
            }
        }
        return "\(left) \(right)"
    }

    private static func startsWithListMarker(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let bulletPrefixes = ["- ", "• ", "· ", "* ", "▪ ", "▸ ", "— "]
        if bulletPrefixes.contains(where: { trimmed.hasPrefix($0) }) {
            return true
        }
        return trimmed.range(
            of: #"^(\d{1,3}|[a-zA-Z])[\.\)\、]\s*"#,
            options: .regularExpression
        ) != nil
    }

    private static func endsWithParagraphTerminator(_ text: String) -> Bool {
        guard let last = text.trimmingCharacters(in: .whitespaces).last else {
            return false
        }
        return ".!?。！？：:".contains(last)
    }

    private static func isCJKOrFullWidth(_ scalar: UnicodeScalar) -> Bool {
        switch scalar.value {
        case 0x3000...0x303F, // CJK Symbols and Punctuation
             0x3040...0x309F, // Hiragana
             0x30A0...0x30FF, // Katakana
             0x3400...0x4DBF, // CJK Extension A
             0x4E00...0x9FFF, // CJK Unified Ideographs
             0xF900...0xFAFF, // CJK Compatibility Ideographs
             0xFF00...0xFFEF: // Halfwidth and Fullwidth Forms
            return true
        default:
            return false
        }
    }

    private static func isClosingOrOpeningPunctuation(_ scalar: UnicodeScalar) -> Bool {
        let punctuation = CharacterSet(charactersIn: "（(「『【[《<）)」』】]》>，,。.！!？?：:；;、")
        return punctuation.contains(scalar)
    }
}

protocol ClipboardImageTextRecognizing: Sendable {
    func recognizeText(at imageURL: URL) async throws -> String
    func recognizeTextForTranslation(at imageURL: URL) async throws -> ClipboardOCRTranslationResult
}

extension ClipboardImageTextRecognizing {
    func recognizeTextForTranslation(at imageURL: URL) async throws -> ClipboardOCRTranslationResult {
        let text = try await recognizeText(at: imageURL)
        return ClipboardOCRTranslationResult(rawText: text, mergedText: text)
    }
}

enum ClipboardImageTextRecognitionError: Error {
    case invalidImage
}

struct ClipboardImageTextRecognizer: ClipboardImageTextRecognizing {
    static let maximumPixelDimension = 2_560

    func recognizeText(at imageURL: URL) async throws -> String {
        let lines = try await recognizeLines(
            at: imageURL,
            languages: ["zh-Hans", "en-US"]
        )
        return lines
            .map(\.text)
            .joined(separator: "\n")
    }

    func recognizeTextForTranslation(
        at imageURL: URL
    ) async throws -> ClipboardOCRTranslationResult {
        let lines = try await recognizeLines(
            at: imageURL,
            languages: Self.translationRecognitionLanguages()
        )
        return ClipboardOCRTranslationResult(
            rawText: ClipboardImageTextLineMerger.merge(lines, mergeLineBreaks: false),
            mergedText: ClipboardImageTextLineMerger.merge(lines, mergeLineBreaks: true)
        )
    }

    private func recognizeLines(
        at imageURL: URL,
        languages: [String]
    ) async throws -> [ClipboardRecognizedTextLine] {
        let recognitionTask = Task.detached(priority: .utility) {
            try autoreleasepool {
                try Task.checkCancellation()

                guard let source = CGImageSourceCreateWithURL(
                    imageURL as CFURL,
                    [kCGImageSourceShouldCache: false] as CFDictionary
                ),
                      let image = CGImageSourceCreateThumbnailAtIndex(
                          source,
                          0,
                          [
                              kCGImageSourceCreateThumbnailFromImageAlways: true,
                              kCGImageSourceCreateThumbnailWithTransform: true,
                              kCGImageSourceThumbnailMaxPixelSize: Self.maximumPixelDimension,
                              kCGImageSourceShouldCacheImmediately: true
                          ] as CFDictionary
                      ) else {
                    throw ClipboardImageTextRecognitionError.invalidImage
                }

                try Task.checkCancellation()

                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = true
                request.automaticallyDetectsLanguage = true
                if !languages.isEmpty {
                    request.recognitionLanguages = languages
                }

                let handler = VNImageRequestHandler(cgImage: image)
                try handler.perform([request])
                try Task.checkCancellation()

                return (request.results ?? []).compactMap { observation -> ClipboardRecognizedTextLine? in
                    guard let text = observation.topCandidates(1).first?.string
                        .trimmingCharacters(in: .whitespacesAndNewlines),
                          !text.isEmpty else {
                        return nil
                    }
                    return ClipboardRecognizedTextLine(
                        text: text,
                        boundingBox: observation.boundingBox
                    )
                }
            }
        }

        return try await withTaskCancellationHandler {
            try await recognitionTask.value
        } onCancel: {
            recognitionTask.cancel()
        }
    }

    private static func translationRecognitionLanguages() -> [String] {
        let preferred = [
            "zh-Hans", "en-US", "zh-Hant", "ja-JP", "ko-KR",
            "fr-FR", "de-DE", "es-ES", "pt-BR", "ru-RU", "it-IT"
        ]
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        guard let supported = try? request.supportedRecognitionLanguages(),
              !supported.isEmpty else {
            return preferred
        }
        let supportedSet = Set(supported)
        var ordered = preferred.filter { supportedSet.contains($0) }
        for language in supported where !ordered.contains(language) {
            ordered.append(language)
        }
        return ordered
    }
}
