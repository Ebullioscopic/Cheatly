# Cheatly

Cheatly is a macOS SwiftUI utility that types text for you, character-by-character, into any focused field. Paste code snippets or boilerplate text, configure how quickly it should type, and Cheatly will replay the keystrokes — perfect for coding challenge sites that auto-complete braces or manage indentation for you.

## Features

- **System-wide auto typer** – Streams characters into the currently focused macOS or browser text field using Accessibility events.
- **Playback controls** – Play, pause, resume, restart, and stop typing sessions without losing your position.
- **Code-friendly mode** – Skips redundant closing braces/brackets/quotes when an editor auto-inserts them (LeetCode, HackerRank, etc.).
- **Python indentation guard** – Avoids double-indenting after a `:` when the editor adds spaces or a tab for you.
- **Adjustable speed** – Tune characters-per-second from a slider to match the target editor.
- **Quick snippets** – Paste from the clipboard or drop in bundled sample scripts for fast testing.
- **Permission guidance** – Inline status banner and alert helpers to guide users through granting Accessibility access.

## Requirements

- macOS 15.6 or later (matches the current deployment target).
- Xcode 16 or newer.
- Accessibility permission for Cheatly (System Settings → Privacy & Security → Accessibility).

## Getting started

1. Open `Cheatly.xcodeproj` in Xcode.
2. Build and run the `Cheatly` scheme.
3. On first launch, grant Accessibility permission when prompted:
   - Click **Open Settings** in the alert, or go to **System Settings → Privacy & Security → Accessibility**.
   - Enable Cheatly in the list and restart the app if needed.

## Using the auto typer

1. Paste or type the script into the **Script** editor (or choose a sample from **Samples** → *Python loop / Swift greeting*).
2. Focus the destination text field (e.g., the LeetCode editor, a chat input, etc.).
3. Press **Play** (Spacebar shortcut works too). 
4. Use **Pause** to temporarily stop, **Play** to resume, **Restart** to replay from the beginning, and **Stop** to cancel.
5. Adjust typing speed, toggle code-friendly mode, or tweak Python indentation handling in **Typing Preferences**.

## Manual verification checklist

Use these quick checks before relying on Cheatly for important tasks:

1. **Basic typing** – With code-friendly features **off**, paste "Hello world" and ensure the exact text appears in TextEdit.
2. **Brace skipping** – Enable **Code-friendly pair handling**, paste `function solve() {\n    return 0;\n}` into LeetCode, then run the typer. Confirm it does **not** duplicate closing `)` or `}`.
3. **Python indent guard** – Enable both code-friendly mode and **Python auto-indentation guard**. Paste:
   ```python
   for i in range(3):
       print(i)
   ```
   into HackerRank and run the typer. Verify only a single level of indentation appears after the colon.
4. **Pause / resume** – Start typing a long snippet, hit **Pause**, move the caret, then **Resume** to confirm it continues without replaying earlier characters.
5. **Debug command plan (optional)** – In a debug build, call `AutoTyperEngine().debugCommandSymbols(for: "{\n    }")` from a breakpoint to inspect the generated keystroke sequence (`TEXT({)`, `KEY(RIGHT)`, etc.).

## Development notes

- `AutoTyperEngine` handles character-to-keystroke conversion, timing, and command queueing.
- `AutoTyperViewModel` bridges the engine to the SwiftUI interface, keeping state, permissions, and controls in sync.
- `AccessibilityPermissionManager` wraps the Accessibility trust check and deep-links to System Settings when access is missing.
- Debug-only helpers surface the command sequence so you can reason about how transformations behave without posting actual key events.

## Troubleshooting

- **Nothing types after pressing Play** – Confirm the destination field has focus and Accessibility permission is enabled.
- **Duplicate braces still appear** – Ensure the editor actually auto-inserts closings; otherwise disable code-friendly mode so Cheatly types them for you.
- **Indentation still doubles** – Some editors insert tabs instead of spaces; adjust the "Auto-indent width" stepper to match the editor's behaviour.
- **Permission dialog keeps popping up** – Remove Cheatly from System Settings, relaunch the app, and grant access again. macOS sometimes caches stale signatures.

Feel free to open issues or extend the UI — the auto typer engine is modular and ready for more advanced behaviours (per-character delays, randomisation, scripting, etc.).
