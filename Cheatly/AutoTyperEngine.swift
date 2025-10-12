//
//  AutoTyperEngine.swift
//  Cheatly
//
//  Created by GitHub Copilot on 07/10/25.
//

import Foundation
import ApplicationServices
import Combine

struct TypingSettings: Equatable {
    var charactersPerSecond: Double = 12.0
    var codeFriendlyMode: Bool = true
    var skipPythonAutoIndent: Bool = true
    var pythonIndentWidth: Int = 4
    var vmwareCompatibilityMode: Bool = false

    var typingInterval: TimeInterval {
        let minimumInterval = 0.02
        let cps = max(charactersPerSecond, 0.5)
        let base = max(1.0 / cps, minimumInterval)
        if vmwareCompatibilityMode {
            return max(base * 4.0, 0.12)
        }
        return base
    }

    var startDelay: TimeInterval {
        vmwareCompatibilityMode ? 0.8 : 0
    }

    var interEventPause: TimeInterval {
        vmwareCompatibilityMode ? 0.06 : 0
    }

    var keyHoldDuration: TimeInterval {
        vmwareCompatibilityMode ? 0.07 : 0
    }

    var shouldSkipAutoIndent: Bool {
        skipPythonAutoIndent && !vmwareCompatibilityMode
    }

    var shouldUseCodeFriendlyMode: Bool {
        codeFriendlyMode && !vmwareCompatibilityMode
    }
}

final class AutoTyperEngine: ObservableObject {
    enum State: Equatable {
        case idle
        case preparing
        case running
        case paused
        case completed
        case error(String)
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var charactersTyped: Int = 0
    @Published private(set) var totalCommands: Int = 0

    private let queue = DispatchQueue(label: "com.githubcopilot.cheatly.autotyper", qos: .userInitiated)
    private var timer: DispatchSourceTimer?
    private var commands: [TypingCommand] = []
    private var currentIndex: Int = 0
    private var settings: TypingSettings
    private let keyboardSender = KeyboardEventSender()
    private let autoClosingPairs: [Character: Character] = [
        "(": ")",
        "[": "]",
        "{": "}",
        "\"": "\"",
        "'": "'"
    ]

    init(settings: TypingSettings = TypingSettings()) {
        self.settings = settings
        keyboardSender.configure(keyHoldDuration: settings.keyHoldDuration,
                                 emissionMode: settings.vmwareCompatibilityMode ? .unicodePreferred : .standard)
    }

    func update(settings: TypingSettings) {
        queue.async { [weak self] in
            guard let self else { return }
            let intervalChanged = abs(settings.typingInterval - self.settings.typingInterval) > .ulpOfOne
            self.settings = settings
            self.keyboardSender.configure(keyHoldDuration: settings.keyHoldDuration,
                                          emissionMode: settings.vmwareCompatibilityMode ? .unicodePreferred : .standard)
            if intervalChanged, self.timer != nil {
                self.scheduleTimer()
            }
        }
    }

    func prepare(with text: String) {
        queue.async { [weak self] in
            guard let self else { return }
            self.cancelTimer()
            self.commands = self.buildCommands(for: text)
            self.totalCommands = self.commands.count
            self.currentIndex = 0
            self.charactersTyped = 0
            DispatchQueue.main.async {
                self.state = self.commands.isEmpty ? .idle : .preparing
            }
        }
    }

    func start() {
        queue.async { [weak self] in
            guard let self else { return }
            guard !self.commands.isEmpty else {
                DispatchQueue.main.async {
                    self.state = .completed
                }
                return
            }
            self.scheduleTimer()
            DispatchQueue.main.async {
                self.state = .running
            }
        }
    }

    func pause() {
        queue.async { [weak self] in
            guard let self else { return }
            self.cancelTimer()
            DispatchQueue.main.async {
                self.state = .paused
            }
        }
    }

    func resume() {
        queue.async { [weak self] in
            guard let self else { return }
            guard self.currentIndex < self.commands.count else { return }
            self.scheduleTimer()
            DispatchQueue.main.async {
                self.state = .running
            }
        }
    }

    func restart() {
        queue.async { [weak self] in
            guard let self else { return }
            self.cancelTimer()
            self.currentIndex = 0
            self.charactersTyped = 0
            guard !self.commands.isEmpty else {
                DispatchQueue.main.async {
                    self.state = .idle
                }
                return
            }
            self.scheduleTimer()
            DispatchQueue.main.async {
                self.state = .running
            }
        }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            self.cancelTimer()
            self.commands = []
            self.currentIndex = 0
            self.charactersTyped = 0
            DispatchQueue.main.async {
                self.state = .idle
            }
        }
    }

    // MARK: - Internal helpers

    private func scheduleTimer() {
        if let timer {
            timer.setEventHandler {}
            timer.cancel()
        }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        let initialDelay = settings.startDelay
        timer.schedule(deadline: .now() + initialDelay, repeating: settings.typingInterval)
        timer.setEventHandler { [weak self] in
            self?.tick()
        }
        self.timer = timer
        timer.resume()
    }

    private func tick() {
        guard currentIndex < commands.count else {
            cancelTimer()
            DispatchQueue.main.async {
                self.state = .completed
            }
            return
        }

        let command = commands[currentIndex]
        let success = post(command: command)
        currentIndex += 1

        if success {
            DispatchQueue.main.async {
                self.charactersTyped = self.currentIndex
            }
        } else {
            cancelTimer()
            DispatchQueue.main.async {
                self.state = .error("Failed to post keyboard event. Ensure Cheatly is granted Accessibility permissions.")
            }
        }
    }

    private func cancelTimer() {
        timer?.setEventHandler {}
        timer?.cancel()
        timer = nil
    }

    private func buildCommands(for text: String) -> [TypingCommand] {
    var commands: [TypingCommand] = []
    var stack: [Character] = []
    let useCodeFriendly = settings.shouldUseCodeFriendlyMode
        var index = text.startIndex
        var skipIndentCount = 0

        while index < text.endIndex {
            let char = text[index]

            if skipIndentCount > 0, char == " " || char == "\t" {
                skipIndentCount -= 1
                index = text.index(after: index)
                continue
            }

            switch char {
            case "\r":
                // ignore carriage return, newline handler will process
                break
            case "\n":
                commands.append(.key(.return))
                skipIndentCount = 0

                guard settings.skipPythonAutoIndent else { break } // deliberate fallthrough out of switch

                let lineStart = startOfLine(in: text, before: index)
                let previousIndent = leadingIndentation(in: text, startingAt: lineStart)
                let previousLineEndedWithColon = previousSignificantCharacter(in: text, before: index) == ":"
                let nextIndex = text.index(after: index)

                guard nextIndex < text.endIndex else { break }

                let nextIndent = leadingIndentation(in: text, startingAt: nextIndex)
                let indentUnit = previousIndent.character == "\t" ? 1 : max(1, settings.pythonIndentWidth)
                var expectedIndent = previousIndent.count
                if previousLineEndedWithColon {
                    expectedIndent += indentUnit
                }

                if expectedIndent > nextIndent.count {
                    let diff = expectedIndent - nextIndent.count
                    let unit = max(1, indentUnit)
                    let steps = diff / unit
                    for _ in 0..<steps {
                        commands.append(.key(.shiftTab))
                    }
                    let remainder = diff % unit
                    if remainder > 0 {
                        for _ in 0..<remainder {
                            commands.append(.key(.backspace))
                        }
                    }
                    skipIndentCount = nextIndent.count
                } else {
                    skipIndentCount = min(nextIndent.count, expectedIndent)
                }
            case "\t":
                commands.append(.key(.tab))
            default:
                if useCodeFriendly,
                   handleQuoteIfNeeded(char, in: text, at: index, stack: &stack, commands: &commands) {
                    index = text.index(after: index)
                    continue
                }

                if useCodeFriendly,
                   let expected = stack.last,
                   expected == char {
                    commands.append(.key(.rightArrow))
                    stack.removeLast()
                    index = text.index(after: index)
                    continue
                }

                commands.append(.text(String(char)))
                if useCodeFriendly, let closing = autoClosingPairs[char] {
                    stack.append(closing)
                }
            }

            index = text.index(after: index)
        }

        return commands
    }

    private func previousSignificantCharacter(in text: String, before index: String.Index) -> Character? {
        var position = index
        while position > text.startIndex {
            position = text.index(before: position)
            let character = text[position]
            if !character.isWhitespace {
                return character
            }
        }
        return nil
    }

    private func leadingIndentation(in text: String, startingAt index: String.Index) -> (character: Character, count: Int) {
        var position = index
        var count = 0
        var indentCharacter: Character = " "

        while position < text.endIndex {
            let character = text[position]
            if character == " " || character == "\t" {
                if count == 0 {
                    indentCharacter = character
                }
                if character == indentCharacter {
                    count += 1
                    position = text.index(after: position)
                    continue
                }
            }
            break
        }

        return (indentCharacter, count)
    }

    private func startOfLine(in text: String, before index: String.Index) -> String.Index {
        var position = index
        while position > text.startIndex {
            let previousIndex = text.index(before: position)
            if text[previousIndex] == "\n" {
                return text.index(after: previousIndex)
            }
            position = previousIndex
        }
        return text.startIndex
    }

    private func handleQuoteIfNeeded(_ character: Character,
                                     in text: String,
                                     at index: String.Index,
                                     stack: inout [Character],
                                     commands: inout [TypingCommand]) -> Bool {
        guard character == "\"" || character == "'" else { return false }
        // Ignore escaped quotes
        if index > text.startIndex {
            let prev = text[text.index(before: index)]
            if prev == "\\" {
                return false
            }
        }

        if let expected = stack.last, expected == character {
            commands.append(.key(.rightArrow))
            stack.removeLast()
        } else {
            commands.append(.text(String(character)))
            stack.append(character)
        }
        return true
    }

    private func post(command: TypingCommand) -> Bool {
        switch command {
        case .text(let string):
            return postUnicode(string)
        case .key(let key):
            if settings.vmwareCompatibilityMode {
                switch key {
                case .return:
                    return postUnicode("\n")
                case .tab:
                    return postUnicode("\t")
                default:
                    break
                }
            }
            return postKey(key.keyCode, flags: key.modifierFlags)
        }
    }

    private func postUnicode(_ string: String) -> Bool {
        for character in string {
            if !keyboardSender.send(character: character) {
                return false
            }
            applyCompatibilityPause()
        }
        return true
    }

    private func postKey(_ keyCode: CGKeyCode, flags: CGEventFlags = []) -> Bool {
        guard let keyDown = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: false) else {
            return false
        }
        keyDown.flags = flags
        keyUp.flags = flags
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
        applyCompatibilityPause()
        return true
    }

    private func applyCompatibilityPause() {
        let pause = settings.interEventPause
        guard pause > 0 else { return }
        Thread.sleep(forTimeInterval: pause)
    }
}

private enum TypingCommand {
    case text(String)
    case key(SpecialKey)
}

private enum SpecialKey {
    case `return`
    case tab
    case rightArrow
    case backspace
    case shiftTab

    var keyCode: CGKeyCode {
        switch self {
        case .return:
            return 36
        case .tab, .shiftTab:
            return 48
        case .rightArrow:
            return 124
        case .backspace:
            return 51
        }
    }

    var modifierFlags: CGEventFlags {
        switch self {
        case .shiftTab:
            return [.maskShift]
        default:
            return []
        }
    }
}

#if DEBUG
extension AutoTyperEngine {
    /// Provides a lightweight description of the generated command sequence for debugging and manual verification.
    func debugCommandSymbols(for text: String) -> [String] {
        buildCommands(for: text).map { $0.debugSymbol }
    }
}

private extension TypingCommand {
    var debugSymbol: String {
        switch self {
        case .text(let string):
            return "TEXT(\(string))"
        case .key(let key):
            switch key {
            case .return:
                return "KEY(RETURN)"
            case .tab:
                return "KEY(TAB)"
            case .rightArrow:
                return "KEY(RIGHT)"
            case .backspace:
                return "KEY(BACKSPACE)"
            case .shiftTab:
                return "KEY(SHIFT+TAB)"
            }
        }
    }
}
#endif
