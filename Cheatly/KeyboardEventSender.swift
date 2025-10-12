//
//  KeyboardEventSender.swift
//  Cheatly
//
//  Created by GitHub Copilot on 07/10/25.
//

import Foundation
import ApplicationServices
import Carbon.HIToolbox

@_silgen_name("AXUIElementPostKeyboardEvent")
private func AXUIElementPostKeyboardEventShim(_ application: AXUIElement, _ keyChar: CGCharCode, _ virtualKey: CGKeyCode, _ keyDown: Bool) -> AXError

enum KeyboardEmissionMode {
    case standard
    case unicodePreferred
}

struct KeyStroke {
    let keyCode: CGKeyCode
    let flags: CGEventFlags
    let modifierKeyCodes: [CGKeyCode]
}

final class KeyboardLayout {
    private let mapping: [Character: KeyStroke]

    init() {
        mapping = KeyboardLayout.buildMapping()
    }

    func keyStroke(for character: Character) -> KeyStroke? {
        mapping[character]
    }

    private static func buildMapping() -> [Character: KeyStroke] {
        guard let inputSource = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let rawLayoutData = TISGetInputSourceProperty(inputSource, kTISPropertyUnicodeKeyLayoutData) else {
            return [:]
        }

        let layoutData = unsafeBitCast(rawLayoutData, to: CFData.self)
        guard let dataPointer = CFDataGetBytePtr(layoutData) else {
            return [:]
        }

        let keyboardType = UInt32(LMGetKbdType())
        let shiftMask = UInt32(shiftKey) >> 8
        let optionMask = UInt32(optionKey) >> 8
        let modifierCombos: [(mask: UInt32, flags: CGEventFlags, keyCodes: [CGKeyCode])] = [
            (0, [], []),
            (shiftMask, .maskShift, [CGKeyCode(kVK_Shift)]),
            (optionMask, .maskAlternate, [CGKeyCode(kVK_Option)]),
            (shiftMask | optionMask, [.maskShift, .maskAlternate], [CGKeyCode(kVK_Shift), CGKeyCode(kVK_Option)])
        ]

        return dataPointer.withMemoryRebound(to: UCKeyboardLayout.self, capacity: 1) { keyboardLayout in
            var mapping: [Character: (stroke: KeyStroke, weight: Int)] = [:]

            func weight(for combo: (mask: UInt32, flags: CGEventFlags, keyCodes: [CGKeyCode])) -> Int {
                var value = combo.keyCodes.count * 10
                if combo.flags.contains(.maskAlternate) {
                    value += 100
                }
                if combo.flags.contains(.maskShift) {
                    value += 1
                }
                return value
            }

            for keyCode in 0..<UInt16(128) {
                for combo in modifierCombos {
                    var deadKeyState: UInt32 = 0
                    var chars: [UniChar] = Array(repeating: 0, count: 4)
                    var length: Int = 0

                    let result = UCKeyTranslate(
                        keyboardLayout,
                        keyCode,
                        UInt16(kUCKeyActionDisplay),
                        combo.mask,
                        keyboardType,
                        OptionBits(kUCKeyTranslateNoDeadKeysBit),
                        &deadKeyState,
                        chars.count,
                        &length,
                        &chars
                    )

                    guard result == noErr, length > 0 else { continue }
                    let string = String(utf16CodeUnits: chars, count: length)
                    guard string.count == 1, let character = string.first else { continue }

                    let stroke = KeyStroke(keyCode: CGKeyCode(keyCode), flags: combo.flags, modifierKeyCodes: combo.keyCodes)
                    let candidateWeight = weight(for: combo)

                    if let existing = mapping[character] {
                        if candidateWeight < existing.weight {
                            mapping[character] = (stroke, candidateWeight)
                        }
                    } else {
                        mapping[character] = (stroke, candidateWeight)
                    }
                }
            }

            var resolved: [Character: KeyStroke] = [:]
            for (character, value) in mapping {
                resolved[character] = value.stroke
            }

            return resolved
        }
    }
}

final class KeyboardEventSender {
    private let layout: KeyboardLayout
    private var eventSource: CGEventSource?
    private var keyHoldDuration: TimeInterval = 0
    private var emissionMode: KeyboardEmissionMode = .standard
    private let systemWideElement: AXUIElement

    init() {
        layout = KeyboardLayout()
        systemWideElement = AXUIElementCreateSystemWide()
        configure(keyHoldDuration: 0, emissionMode: .standard)
    }

    func configure(keyHoldDuration: TimeInterval, emissionMode: KeyboardEmissionMode) {
        self.keyHoldDuration = max(0, keyHoldDuration)
        self.emissionMode = emissionMode

        let stateID: CGEventSourceStateID = (emissionMode == .unicodePreferred) ? .hidSystemState : .combinedSessionState
        if let source = CGEventSource(stateID: stateID) {
            source.localEventsSuppressionInterval = 0
            source.keyboardType = CGEventSourceKeyboardType(UInt32(LMGetKbdType()))
            eventSource = source
        } else {
            eventSource = nil
        }
    }

    func send(character: Character) -> Bool {
        switch emissionMode {
        case .standard:
            return sendStandard(character)
        case .unicodePreferred:
            return sendUnicodePreferred(character)
        }
    }

    private func sendStandard(_ character: Character) -> Bool {
        if character == "\n" {
            return sendKeyCode(CGKeyCode(kVK_Return))
        }

        if character == "\t" {
            return sendKeyCode(CGKeyCode(kVK_Tab))
        }

        if let stroke = layout.keyStroke(for: character) {
            return send(stroke: stroke)
        }

        return sendUnicodeFallback(character)
    }

    private func sendUnicodePreferred(_ character: Character) -> Bool {
        if character == "\n" {
            return sendAccessibilityKey(CGKeyCode(kVK_Return), unicode: UniChar(0x000D))
        }

        if character == "\t" {
            return sendAccessibilityKey(CGKeyCode(kVK_Tab), unicode: UniChar(0x0009))
        }

        if let stroke = layout.keyStroke(for: character) {
            return sendAccessibilityStroke(stroke)
        }

        return sendAccessibilityCharacter(character)
    }

    private func send(stroke: KeyStroke, unicodeCharacter: Character? = nil) -> Bool {
        guard let source = eventSource else { return false }

        for modifier in stroke.modifierKeyCodes {
            guard let down = CGEvent(keyboardEventSource: source, virtualKey: modifier, keyDown: true) else { return false }
            down.flags = flags(forModifierKeyCode: modifier)
            down.post(tap: .cghidEventTap)
            holdIfNeeded()
        }

        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: stroke.keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: stroke.keyCode, keyDown: false) else {
            return false
        }

        if let unicodeCharacter {
            let utf16 = Array(String(unicodeCharacter).utf16)
            utf16.withUnsafeBufferPointer { buffer in
                keyDown.keyboardSetUnicodeString(stringLength: buffer.count, unicodeString: buffer.baseAddress)
                keyUp.keyboardSetUnicodeString(stringLength: buffer.count, unicodeString: buffer.baseAddress)
            }
        }

        keyDown.flags = stroke.flags
        keyUp.flags = stroke.flags
        keyDown.post(tap: .cghidEventTap)
        holdIfNeeded()
        keyUp.post(tap: .cghidEventTap)
        holdIfNeeded()

        for modifier in stroke.modifierKeyCodes.reversed() {
            guard let up = CGEvent(keyboardEventSource: source, virtualKey: modifier, keyDown: false) else { return false }
            up.flags = []
            up.post(tap: .cghidEventTap)
        }

        return true
    }

    private func sendAccessibilityStroke(_ stroke: KeyStroke) -> Bool {
        for modifier in stroke.modifierKeyCodes {
            guard postAccessibilityKey(modifier, isKeyDown: true) else { return false }
            holdIfNeeded()
        }

        guard postAccessibilityKey(stroke.keyCode, isKeyDown: true) else { return false }
        holdIfNeeded()
        guard postAccessibilityKey(stroke.keyCode, isKeyDown: false) else { return false }
        holdIfNeeded()

        for modifier in stroke.modifierKeyCodes.reversed() {
            guard postAccessibilityKey(modifier, isKeyDown: false) else { return false }
            holdIfNeeded()
        }

        return true
    }

    private func sendAccessibilityKey(_ keyCode: CGKeyCode, unicode: UniChar? = nil) -> Bool {
        guard postAccessibilityKey(keyCode, isKeyDown: true, unicode: unicode) else { return false }
        holdIfNeeded()
        guard postAccessibilityKey(keyCode, isKeyDown: false, unicode: unicode) else { return false }
        holdIfNeeded()
        return true
    }

    private func sendAccessibilityCharacter(_ character: Character) -> Bool {
        var success = true
        for scalar in character.unicodeScalars {
            let value = UniChar(scalar.value)
            if !postAccessibilityKey(0, isKeyDown: true, unicode: value) {
                success = false
                break
            }
            holdIfNeeded()
            if !postAccessibilityKey(0, isKeyDown: false, unicode: value) {
                success = false
                break
            }
            holdIfNeeded()
        }
        return success
    }

    private func postAccessibilityKey(_ keyCode: CGKeyCode, isKeyDown: Bool, unicode: UniChar? = nil) -> Bool {
        let charCode = unicode.map { CGCharCode($0) } ?? CGCharCode(0)
        let error = AXUIElementPostKeyboardEventShim(systemWideElement, charCode, keyCode, isKeyDown)
        return error == .success
    }

    private func sendKeyCode(_ keyCode: CGKeyCode, unicodeCharacter: Character? = nil) -> Bool {
        guard let source = eventSource,
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else {
            return false
        }

        if let unicodeCharacter {
            let utf16 = Array(String(unicodeCharacter).utf16)
            utf16.withUnsafeBufferPointer { buffer in
                keyDown.keyboardSetUnicodeString(stringLength: buffer.count, unicodeString: buffer.baseAddress)
                keyUp.keyboardSetUnicodeString(stringLength: buffer.count, unicodeString: buffer.baseAddress)
            }
        }

        keyDown.post(tap: .cghidEventTap)
        holdIfNeeded()
        keyUp.post(tap: .cghidEventTap)
        holdIfNeeded()
        return true
    }

    private func sendUnicodeFallback(_ character: Character) -> Bool {
        guard let source = eventSource else { return false }
        let string = String(character)
        for scalar in string.unicodeScalars {
            var value = UniChar(scalar.value)
            guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true),
                  let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) else {
                return false
            }
            withUnsafePointer(to: &value) { pointer in
                keyDown.keyboardSetUnicodeString(stringLength: 1, unicodeString: pointer)
                keyUp.keyboardSetUnicodeString(stringLength: 1, unicodeString: pointer)
            }
            keyDown.post(tap: .cghidEventTap)
            holdIfNeeded()
            keyUp.post(tap: .cghidEventTap)
            holdIfNeeded()
        }
        return true
    }

    private func flags(forModifierKeyCode keyCode: CGKeyCode) -> CGEventFlags {
        switch keyCode {
        case CGKeyCode(kVK_Shift), CGKeyCode(kVK_RightShift):
            return .maskShift
        case CGKeyCode(kVK_Option), CGKeyCode(kVK_RightOption):
            return .maskAlternate
        case CGKeyCode(kVK_Control), CGKeyCode(kVK_RightControl):
            return .maskControl
        case CGKeyCode(kVK_Command), CGKeyCode(kVK_RightCommand):
            return .maskCommand
        default:
            return []
        }
    }

    private func holdIfNeeded() {
        guard keyHoldDuration > 0 else { return }
        Thread.sleep(forTimeInterval: keyHoldDuration)
    }
}
