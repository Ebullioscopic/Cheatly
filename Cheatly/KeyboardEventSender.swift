//
//  KeyboardEventSender.swift
//  Cheatly
//
//  Created by GitHub Copilot on 07/10/25.
//

import Foundation
import ApplicationServices
import Carbon.HIToolbox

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
    private let eventSource: CGEventSource?

    init() {
        layout = KeyboardLayout()
        eventSource = CGEventSource(stateID: .combinedSessionState)
    }

    func send(character: Character) -> Bool {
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

    private func send(stroke: KeyStroke) -> Bool {
        guard let source = eventSource else { return false }

        for modifier in stroke.modifierKeyCodes {
            guard let down = CGEvent(keyboardEventSource: source, virtualKey: modifier, keyDown: true) else { return false }
            down.flags = flags(forModifierKeyCode: modifier)
            down.post(tap: .cghidEventTap)
        }

        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: stroke.keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: stroke.keyCode, keyDown: false) else {
            return false
        }

        keyDown.flags = stroke.flags
        keyUp.flags = stroke.flags
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)

        for modifier in stroke.modifierKeyCodes.reversed() {
            guard let up = CGEvent(keyboardEventSource: source, virtualKey: modifier, keyDown: false) else { return false }
            up.flags = []
            up.post(tap: .cghidEventTap)
        }

        return true
    }

    private func sendKeyCode(_ keyCode: CGKeyCode) -> Bool {
        guard let source = eventSource,
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else {
            return false
        }

        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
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
            keyUp.post(tap: .cghidEventTap)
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
}
