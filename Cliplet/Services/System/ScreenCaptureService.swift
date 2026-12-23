import AppKit
import CoreGraphics
import Foundation

enum ScreenCaptureResult: Equatable, Sendable {
    case captured(URL)
    case cancelled
}

enum ScreenCaptureError: LocalizedError, Equatable, Sendable {
    case alreadyCapturing
    case launchFailed(String)
    case captureFailed(exitCode: Int32)

    var errorDescription: String? {
        errorDescription(in: .defaultLanguage)
    }

    func errorDescription(in language: NimclipLanguage) -> String {
        switch self {
        case .alreadyCapturing:
            return language.localized("正在等待当前截图完成。")
        case let .launchFailed(reason):
            return language.localizedFormat("无法启动系统截图工具：%@", reason)
        case .captureFailed:
            return language.localized("截图未完成，请确认已授予屏幕录制权限。")
        }
    }
}

protocol ScreenCapturing: Sendable {
    func captureInteractiveSelection() async throws -> ScreenCaptureResult
}

final class ScreenCaptureService: ScreenCapturing, @unchecked Sendable {
    typealias ProcessLauncher = @Sendable (URL) async throws -> Int32

    private let lock = NSLock()
    private var isCapturing = false
    private let temporaryDirectory: URL
    private let launcher: ProcessLauncher

    init(
        temporaryDirectory: URL = FileManager.default.temporaryDirectory,
        launcher: ProcessLauncher? = nil
    ) {
        self.temporaryDirectory = temporaryDirectory
        self.launcher = launcher ?? Self.defaultLauncher
    }

    static var isScreenRecordingAuthorized: Bool {
        CGPreflightScreenCaptureAccess()
    }

    @discardableResult
    static func requestScreenRecordingAccess() -> Bool {
        CGRequestScreenCaptureAccess()
    }

    @MainActor
    @discardableResult
    static func openScreenRecordingSystemSettings() -> Bool {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
        ) else {
            return false
        }
        return NSWorkspace.shared.open(url)
    }

    func captureInteractiveSelection() async throws -> ScreenCaptureResult {
        guard beginCapture() else {
            throw ScreenCaptureError.alreadyCapturing
        }
        defer { endCapture() }

        let outputURL = temporaryDirectory.appendingPathComponent(
            "nimclip-translate-\(UUID().uuidString.lowercased()).png"
        )
        try? FileManager.default.removeItem(at: outputURL)

        let exitCode: Int32
        do {
            exitCode = try await launcher(outputURL)
        } catch {
            try? FileManager.default.removeItem(at: outputURL)
            throw error
        }

        let fileSize = (
            try? FileManager.default.attributesOfItem(atPath: outputURL.path)[.size] as? NSNumber
        )?.intValue ?? 0

        if fileSize > 0 {
            return .captured(outputURL)
        }

        try? FileManager.default.removeItem(at: outputURL)
        if exitCode == 0 || exitCode == 1 {
            return .cancelled
        }
        throw ScreenCaptureError.captureFailed(exitCode: exitCode)
    }

    private func beginCapture() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !isCapturing else { return false }
        isCapturing = true
        return true
    }

    private func endCapture() {
        lock.lock()
        defer { lock.unlock() }
        isCapturing = false
    }

    private static let defaultLauncher: ProcessLauncher = { outputURL in
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            process.arguments = ["-i", "-x", outputURL.path]
            process.standardOutput = Pipe()
            process.standardError = Pipe()
            process.terminationHandler = { completedProcess in
                continuation.resume(returning: completedProcess.terminationStatus)
            }
            do {
                try process.run()
            } catch {
                continuation.resume(
                    throwing: ScreenCaptureError.launchFailed(error.localizedDescription)
                )
            }
        }
    }
}
