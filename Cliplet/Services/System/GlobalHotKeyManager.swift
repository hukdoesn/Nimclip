import Carbon.HIToolbox
import CoreGraphics
import Foundation

private final class GlobalHotKeyPhysicalStateMonitor: @unchecked Sendable {
    typealias StateChangeHandler = @Sendable (Bool) -> Void

    private let queue = DispatchQueue(
        label: "com.nimclip.hotkey-state",
        qos: .userInteractive
    )
    private var timer: DispatchSourceTimer?
    private var shortcut: GlobalHotKeyShortcut
    private var transitionState = GlobalHotKeyPhysicalTransitionState()
    private let onStateChange: StateChangeHandler

    init(
        shortcut: GlobalHotKeyShortcut,
        onStateChange: @escaping StateChangeHandler
    ) {
        self.shortcut = shortcut
        self.onStateChange = onStateChange
    }

    deinit {
        timer?.setEventHandler {}
        timer?.cancel()
    }

    func start() {
        queue.async { [weak self] in
            guard let self, timer == nil else { return }
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(
                deadline: .now(),
                repeating: .milliseconds(25),
                leeway: .milliseconds(5)
            )
            timer.setEventHandler { [weak self] in
                self?.poll()
            }
            self.timer = timer
            timer.resume()
        }
    }

    func update(shortcut: GlobalHotKeyShortcut) {
        queue.async { [weak self] in
            guard let self else { return }
            self.shortcut = shortcut
            transitionState.reset()
            onStateChange(false)
        }
    }

    func registeredHotKeyEventReceived() {
        queue.async { [weak self] in
            self?.transitionState.registeredHotKeyEventReceived()
        }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self, let timer else { return }
            timer.setEventHandler {}
            timer.cancel()
            self.timer = nil
            transitionState.reset()
        }
    }

    private func poll() {
        let keyIsPressed = CGEventSource.keyState(
            .combinedSessionState,
            key: CGKeyCode(shortcut.keyCode)
        )
        let activeModifiers = Self.carbonModifiers(
            from: CGEventSource.flagsState(.combinedSessionState)
        )
        let isPressed = shortcut.matchesPhysicalState(
            keyIsPressed: keyIsPressed,
            activeModifiers: activeModifiers
        )
        guard let stateChange = transitionState.update(isPressed: isPressed) else {
            return
        }
        onStateChange(stateChange)
    }

    private static func carbonModifiers(from flags: CGEventFlags) -> UInt32 {
        var modifiers: UInt32 = 0
        if flags.contains(.maskCommand) { modifiers |= UInt32(cmdKey) }
        if flags.contains(.maskShift) { modifiers |= UInt32(shiftKey) }
        if flags.contains(.maskAlternate) { modifiers |= UInt32(optionKey) }
        if flags.contains(.maskControl) { modifiers |= UInt32(controlKey) }
        return modifiers
    }
}

struct GlobalHotKeyPhysicalTransitionState {
    private(set) var lastIsPressed = false
    private var registeredEventNeedsRelease = false

    mutating func registeredHotKeyEventReceived() {
        registeredEventNeedsRelease = true
    }

    mutating func update(isPressed: Bool) -> Bool? {
        if isPressed != lastIsPressed {
            lastIsPressed = isPressed
            if !isPressed {
                registeredEventNeedsRelease = false
            }
            return isPressed
        }

        // Carbon can deliver a complete press before the physical-state timer
        // samples it. Emit the missing release so the shared latch cannot stay
        // stuck and suppress every later shortcut.
        if !isPressed, registeredEventNeedsRelease {
            registeredEventNeedsRelease = false
            return false
        }
        return nil
    }

    mutating func reset() {
        lastIsPressed = false
        registeredEventNeedsRelease = false
    }
}

public struct GlobalHotKeyShortcut: Equatable, Hashable, Sendable {
    public static let defaultPaste = GlobalHotKeyShortcut(
        keyCode: UInt32(kVK_ANSI_V),
        modifiers: UInt32(cmdKey | shiftKey)
    )
    public static let defaultSelectionTranslate = GlobalHotKeyShortcut(
        keyCode: UInt32(kVK_ANSI_D),
        modifiers: UInt32(optionKey)
    )
    public static let defaultScreenshotTranslate = GlobalHotKeyShortcut(
        keyCode: UInt32(kVK_ANSI_S),
        modifiers: UInt32(optionKey)
    )
    public static let defaultInputTranslate = GlobalHotKeyShortcut(
        keyCode: UInt32(kVK_ANSI_A),
        modifiers: UInt32(optionKey)
    )

    public let keyCode: UInt32
    public let modifiers: UInt32

    public init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    func matchesPhysicalState(
        keyIsPressed: Bool,
        activeModifiers: UInt32
    ) -> Bool {
        keyIsPressed && activeModifiers == modifiers
    }
}

public enum GlobalHotKeyAction: UInt32, CaseIterable, Hashable, Identifiable, Sendable {
    case showClipboard = 1
    case selectionTranslate = 2
    case screenshotTranslate = 3
    case inputTranslate = 4

    public var id: UInt32 { rawValue }

    public var defaultShortcut: GlobalHotKeyShortcut {
        switch self {
        case .showClipboard:
            return .defaultPaste
        case .selectionTranslate:
            return .defaultSelectionTranslate
        case .screenshotTranslate:
            return .defaultScreenshotTranslate
        case .inputTranslate:
            return .defaultInputTranslate
        }
    }
}

struct GlobalHotKeyChordLatch {
    private(set) var isPressed = false

    mutating func update(isPressed: Bool) -> Bool {
        guard isPressed else {
            self.isPressed = false
            return false
        }
        guard !self.isPressed else { return false }
        self.isPressed = true
        return true
    }

    mutating func acceptRegisteredHotKeyEvent() -> Bool {
        guard !isPressed else { return false }
        isPressed = true
        return true
    }

    mutating func reset() {
        isPressed = false
    }
}

public enum GlobalHotKeyError: LocalizedError, Equatable {
    case conflict
    case eventHandlerInstallationFailed(OSStatus)
    case registrationFailed(OSStatus)

    public var errorDescription: String? {
        switch self {
        case .conflict:
            return "The keyboard shortcut is already in use."
        case let .eventHandlerInstallationFailed(status):
            return "The hot key event handler could not be installed (OSStatus \(status))."
        case let .registrationFailed(status):
            return "The global hot key could not be registered (OSStatus \(status))."
        }
    }
}

@MainActor
public final class GlobalHotKeyManager {
    public typealias TriggerHandler = @MainActor () -> Void

    public var onTrigger: TriggerHandler?
    public private(set) var shortcut: GlobalHotKeyShortcut

    private static let signature: OSType = 0x434C5054 // "CLPT"
    private static let identifier: UInt32 = 1

    // Carbon owns these opaque registrations. Access is main-thread confined except
    // for synchronous teardown in this class's nonisolated deinitializer.
    nonisolated(unsafe) private var eventHandlerReference: EventHandlerRef?
    nonisolated(unsafe) private var hotKeyReference: EventHotKeyRef?
    private var physicalStateMonitor: GlobalHotKeyPhysicalStateMonitor?
    private var chordLatch = GlobalHotKeyChordLatch()

    public init(shortcut: GlobalHotKeyShortcut = .defaultPaste) throws {
        self.shortcut = shortcut
        try installEventHandler()

        do {
            hotKeyReference = try register(shortcut)
        } catch {
            if let eventHandlerReference {
                RemoveEventHandler(eventHandlerReference)
            }
            throw error
        }

        startPhysicalStateMonitor()
    }

    deinit {
        physicalStateMonitor?.stop()
        if let hotKeyReference {
            UnregisterEventHotKey(hotKeyReference)
        }
        if let eventHandlerReference {
            RemoveEventHandler(eventHandlerReference)
        }
    }

    public func reconfigure(to newShortcut: GlobalHotKeyShortcut) throws {
        guard newShortcut != shortcut else { return }

        let previousShortcut = shortcut
        if let hotKeyReference {
            UnregisterEventHotKey(hotKeyReference)
            self.hotKeyReference = nil
        }

        do {
            hotKeyReference = try register(newShortcut)
            shortcut = newShortcut
            chordLatch.reset()
            physicalStateMonitor?.update(shortcut: newShortcut)
        } catch {
            hotKeyReference = try? register(previousShortcut)
            chordLatch.reset()
            throw error
        }
    }

    private func startPhysicalStateMonitor() {
        physicalStateMonitor?.stop()
        let monitor = GlobalHotKeyPhysicalStateMonitor(
            shortcut: shortcut
        ) { [weak self] isPressed in
            Task { @MainActor [weak self] in
                self?.handlePhysicalStateChange(isPressed)
            }
        }
        physicalStateMonitor = monitor
        monitor.start()
    }

    private func handlePhysicalStateChange(_ isPressed: Bool) {
        if chordLatch.update(isPressed: isPressed) {
            onTrigger?()
        }
    }

    private func installEventHandler() throws {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let context = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            Self.eventHandler,
            1,
            &eventType,
            context,
            &eventHandlerReference
        )

        guard status == noErr else {
            throw GlobalHotKeyError.eventHandlerInstallationFailed(status)
        }
    }

    private func register(_ shortcut: GlobalHotKeyShortcut) throws -> EventHotKeyRef {
        var reference: EventHotKeyRef?
        let identifier = EventHotKeyID(
            signature: Self.signature,
            id: Self.identifier
        )
        let status = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.modifiers,
            identifier,
            GetApplicationEventTarget(),
            0,
            &reference
        )

        guard status == noErr, let reference else {
            if status == eventHotKeyExistsErr {
                throw GlobalHotKeyError.conflict
            }
            throw GlobalHotKeyError.registrationFailed(status)
        }
        return reference
    }

    private func handlePressedHotKey(_ identifier: EventHotKeyID) -> Bool {
        guard identifier.signature == Self.signature,
              identifier.id == Self.identifier else {
            return false
        }
        physicalStateMonitor?.registeredHotKeyEventReceived()
        guard chordLatch.acceptRegisteredHotKeyEvent() else { return true }
        onTrigger?()
        return true
    }

    private nonisolated static let eventHandler: EventHandlerUPP = {
        _, event, context in
        guard let event, let context else { return OSStatus(eventNotHandledErr) }

        var identifier = EventHotKeyID()
        let status = GetEventParameter(
            event,
            EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID),
            nil,
            MemoryLayout<EventHotKeyID>.size,
            nil,
            &identifier
        )
        guard status == noErr else { return status }

        let manager = Unmanaged<GlobalHotKeyManager>
            .fromOpaque(context)
            .takeUnretainedValue()
        let handled = MainActor.assumeIsolated {
            manager.handlePressedHotKey(identifier)
        }
        return handled ? noErr : OSStatus(eventNotHandledErr)
    }
}

private final class GlobalHotKeyMultiPhysicalStateMonitor: @unchecked Sendable {
    typealias StateChangeHandler = @Sendable (GlobalHotKeyAction, Bool) -> Void

    private let queue = DispatchQueue(
        label: "com.nimclip.hotkey-registry-state",
        qos: .userInteractive
    )
    private var timer: DispatchSourceTimer?
    private var shortcuts: [GlobalHotKeyAction: GlobalHotKeyShortcut] = [:]
    private var transitionStates: [GlobalHotKeyAction: GlobalHotKeyPhysicalTransitionState] = [:]
    private let onStateChange: StateChangeHandler

    init(onStateChange: @escaping StateChangeHandler) {
        self.onStateChange = onStateChange
    }

    deinit {
        timer?.setEventHandler {}
        timer?.cancel()
    }

    func start() {
        queue.async { [weak self] in
            guard let self, timer == nil else { return }
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(
                deadline: .now(),
                repeating: .milliseconds(25),
                leeway: .milliseconds(5)
            )
            timer.setEventHandler { [weak self] in
                self?.poll()
            }
            self.timer = timer
            timer.resume()
        }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self, let timer else { return }
            timer.setEventHandler {}
            timer.cancel()
            self.timer = nil
            for action in transitionStates.keys {
                transitionStates[action]?.reset()
            }
        }
    }

    func setShortcut(
        _ shortcut: GlobalHotKeyShortcut?,
        for action: GlobalHotKeyAction
    ) {
        queue.async { [weak self] in
            guard let self else { return }
            if let shortcut {
                shortcuts[action] = shortcut
                transitionStates[action] = GlobalHotKeyPhysicalTransitionState()
            } else {
                shortcuts.removeValue(forKey: action)
                transitionStates.removeValue(forKey: action)
            }
            onStateChange(action, false)
        }
    }

    func registeredHotKeyEventReceived(for action: GlobalHotKeyAction) {
        queue.async { [weak self] in
            self?.transitionStates[action, default: GlobalHotKeyPhysicalTransitionState()]
                .registeredHotKeyEventReceived()
        }
    }

    private func poll() {
        guard !shortcuts.isEmpty else { return }
        let activeModifiers = Self.carbonModifiers(
            from: CGEventSource.flagsState(.combinedSessionState)
        )
        for (action, shortcut) in shortcuts {
            let keyIsPressed = CGEventSource.keyState(
                .combinedSessionState,
                key: CGKeyCode(shortcut.keyCode)
            )
            let isPressed = shortcut.matchesPhysicalState(
                keyIsPressed: keyIsPressed,
                activeModifiers: activeModifiers
            )
            var transitionState = transitionStates[action] ?? GlobalHotKeyPhysicalTransitionState()
            let stateChange = transitionState.update(isPressed: isPressed)
            transitionStates[action] = transitionState
            if let stateChange {
                onStateChange(action, stateChange)
            }
        }
    }

    private static func carbonModifiers(from flags: CGEventFlags) -> UInt32 {
        var modifiers: UInt32 = 0
        if flags.contains(.maskCommand) { modifiers |= UInt32(cmdKey) }
        if flags.contains(.maskShift) { modifiers |= UInt32(shiftKey) }
        if flags.contains(.maskAlternate) { modifiers |= UInt32(optionKey) }
        if flags.contains(.maskControl) { modifiers |= UInt32(controlKey) }
        return modifiers
    }
}

@MainActor
public final class GlobalHotKeyRegistry {
    public typealias TriggerHandler = @MainActor () -> Void

    public static let defaultSignature: OSType = 0x434C5054 // "CLPT"

    private let signature: OSType
    nonisolated(unsafe) private var eventHandlerReference: EventHandlerRef?
    nonisolated(unsafe) private var hotKeyReferences: [GlobalHotKeyAction: EventHotKeyRef] = [:]
    private var shortcuts: [GlobalHotKeyAction: GlobalHotKeyShortcut] = [:]
    private var handlers: [GlobalHotKeyAction: TriggerHandler] = [:]
    private var chordLatches: [GlobalHotKeyAction: GlobalHotKeyChordLatch] = [:]
    private var physicalStateMonitor: GlobalHotKeyMultiPhysicalStateMonitor?
    public private(set) var isSuspended = false

    public init(signature: OSType = GlobalHotKeyRegistry.defaultSignature) throws {
        self.signature = signature
        try installEventHandler()
        let monitor = GlobalHotKeyMultiPhysicalStateMonitor { [weak self] action, isPressed in
            Task { @MainActor [weak self] in
                self?.handlePhysicalStateChange(action: action, isPressed: isPressed)
            }
        }
        physicalStateMonitor = monitor
        monitor.start()
    }

    deinit {
        physicalStateMonitor?.stop()
        for reference in hotKeyReferences.values {
            UnregisterEventHotKey(reference)
        }
        if let eventHandlerReference {
            RemoveEventHandler(eventHandlerReference)
        }
    }

    public func shortcut(for action: GlobalHotKeyAction) -> GlobalHotKeyShortcut? {
        shortcuts[action]
    }

    public func conflictingAction(
        for shortcut: GlobalHotKeyShortcut,
        excluding action: GlobalHotKeyAction
    ) -> GlobalHotKeyAction? {
        shortcuts.first { key, existing in
            key != action && existing == shortcut
        }?.key
    }

    public func register(
        _ shortcut: GlobalHotKeyShortcut,
        for action: GlobalHotKeyAction,
        onTrigger: @escaping TriggerHandler
    ) throws {
        guard conflictingAction(for: shortcut, excluding: action) == nil else {
            throw GlobalHotKeyError.conflict
        }

        let previousShortcut = shortcuts[action]
        let previousHandler = handlers[action]

        if let existingRef = hotKeyReferences.removeValue(forKey: action) {
            UnregisterEventHotKey(existingRef)
        }

        do {
            if !isSuspended {
                hotKeyReferences[action] = try registerCarbonHotKey(
                    shortcut,
                    for: action
                )
            }
            shortcuts[action] = shortcut
            handlers[action] = onTrigger
            chordLatches[action] = GlobalHotKeyChordLatch()
            physicalStateMonitor?.setShortcut(shortcut, for: action)
        } catch {
            if let previousShortcut {
                if !isSuspended {
                    hotKeyReferences[action] = try? registerCarbonHotKey(
                        previousShortcut,
                        for: action
                    )
                }
                shortcuts[action] = previousShortcut
                handlers[action] = previousHandler
                chordLatches[action] = GlobalHotKeyChordLatch()
                physicalStateMonitor?.setShortcut(previousShortcut, for: action)
            }
            throw error
        }
    }

    public func reconfigure(
        to newShortcut: GlobalHotKeyShortcut,
        for action: GlobalHotKeyAction
    ) throws {
        guard let handler = handlers[action] else { return }
        if shortcuts[action] == newShortcut { return }
        try register(newShortcut, for: action, onTrigger: handler)
    }

    public func unregister(_ action: GlobalHotKeyAction) {
        if let reference = hotKeyReferences.removeValue(forKey: action) {
            UnregisterEventHotKey(reference)
        }
        shortcuts.removeValue(forKey: action)
        handlers.removeValue(forKey: action)
        chordLatches.removeValue(forKey: action)
        physicalStateMonitor?.setShortcut(nil, for: action)
    }

    public func setSuspended(_ suspended: Bool) {
        guard isSuspended != suspended else { return }
        isSuspended = suspended

        if suspended {
            physicalStateMonitor?.stop()
            for reference in hotKeyReferences.values {
                UnregisterEventHotKey(reference)
            }
            hotKeyReferences.removeAll()
            for action in chordLatches.keys {
                chordLatches[action]?.reset()
            }
        } else {
            for (action, shortcut) in shortcuts {
                if let reference = try? registerCarbonHotKey(shortcut, for: action) {
                    hotKeyReferences[action] = reference
                }
                chordLatches[action]?.reset()
            }
            physicalStateMonitor?.start()
        }
    }

    private func handlePhysicalStateChange(
        action: GlobalHotKeyAction,
        isPressed: Bool
    ) {
        guard !isSuspended, handlers[action] != nil else { return }
        var latch = chordLatches[action] ?? GlobalHotKeyChordLatch()
        let shouldTrigger = latch.update(isPressed: isPressed)
        chordLatches[action] = latch
        if shouldTrigger {
            handlers[action]?()
        }
    }

    private func installEventHandler() throws {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let context = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            Self.eventHandler,
            1,
            &eventType,
            context,
            &eventHandlerReference
        )

        guard status == noErr else {
            throw GlobalHotKeyError.eventHandlerInstallationFailed(status)
        }
    }

    private func registerCarbonHotKey(
        _ shortcut: GlobalHotKeyShortcut,
        for action: GlobalHotKeyAction
    ) throws -> EventHotKeyRef {
        var reference: EventHotKeyRef?
        let identifier = EventHotKeyID(
            signature: signature,
            id: action.rawValue
        )
        let status = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.modifiers,
            identifier,
            GetApplicationEventTarget(),
            0,
            &reference
        )

        guard status == noErr, let reference else {
            if status == eventHotKeyExistsErr {
                throw GlobalHotKeyError.conflict
            }
            throw GlobalHotKeyError.registrationFailed(status)
        }
        return reference
    }

    private func handlePressedHotKey(_ identifier: EventHotKeyID) -> Bool {
        guard identifier.signature == signature,
              let action = GlobalHotKeyAction(rawValue: identifier.id),
              !isSuspended,
              let handler = handlers[action] else {
            return false
        }

        physicalStateMonitor?.registeredHotKeyEventReceived(for: action)
        var latch = chordLatches[action] ?? GlobalHotKeyChordLatch()
        let shouldTrigger = latch.acceptRegisteredHotKeyEvent()
        chordLatches[action] = latch
        if shouldTrigger {
            handler()
        }
        return true
    }

    private nonisolated static let eventHandler: EventHandlerUPP = {
        _, event, context in
        guard let event, let context else { return OSStatus(eventNotHandledErr) }

        var identifier = EventHotKeyID()
        let status = GetEventParameter(
            event,
            EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID),
            nil,
            MemoryLayout<EventHotKeyID>.size,
            nil,
            &identifier
        )
        guard status == noErr else { return status }

        let registry = Unmanaged<GlobalHotKeyRegistry>
            .fromOpaque(context)
            .takeUnretainedValue()
        let handled = MainActor.assumeIsolated {
            registry.handlePressedHotKey(identifier)
        }
        return handled ? noErr : OSStatus(eventNotHandledErr)
    }
}
