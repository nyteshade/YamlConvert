<p align="center">
  <img src="Icons/YamlConverter.png" width="128" alt="YAML Convert icon" />
</p>

<h1 align="center">YAML Convert</h1>

<p align="center">
  <strong>Live YAML ⇄ JSON converter for macOS</strong><br />
  Edit in either format — the other updates in real time.
</p>

---

## Features

- **Live conversion** — Type YAML or JSON; the other side updates as you type (debounced at 250 ms)
- **Dual-pane editor** — YAML on the left, JSON on the right with tab-style headers
- **Syntax highlighting** — Context-aware lexers for both YAML and JSON with distinct token colors
- **Pretty printing** — One click (or ⇧⌘P) to format either document
- **Document tabs** — Work on multiple documents; ⌘N creates a new tab (uses clipboard if YAML or JSON detected)
- **Smart paste** — Paste JSON into the YAML pane and it lands in the correct side with conversion
- **Pane isolation** — Hide either pane (⌥⌘1 / ⌥⌘2) and work single-format; press again to restore both
- **Light / Dark / System** — Theme picker in the status bar follows your macOS appearance
- **Customizable fonts** — Choose any monospace font, size, and tab width in Settings (⌘,)
- **Drag & drop** — Drop `.yaml`, `.yml`, or `.json` files onto the window (or app icon) to open
- **Save / Save As** — Save as YAML or JSON; modify existing files on disk
- **Unsaved change protection** — Save / Discard / Cancel dialogs on close
- **Copy-to-clipboard** — Per-pane copy button with toast notification; ⌘C also triggers feedback
- **Pasteboard detection** — Valid YAML or JSON in your clipboard auto-populates new documents
- **Standard macOS menus** — File, Edit, View, Tabs, Window, Help all present and keyboard-navigable

## Requirements

- macOS 14 (Sonoma) or later
- Xcode 16 or later (or Swift 6.0+ toolchain)

## Quick Start

```bash
# Clone
git clone git@github.com:nyteshade/YamlConvert.git
cd YamlConvert

# Build & run the .app bundle
./build-app.sh
open ".build/YAML Convert.app"
```

To install system-wide:

```bash
cp -R ".build/YAML Convert.app" /Applications/
```

## Development

```bash
# Debug build
swift build

# Run tests (15 unit tests covering conversion, round-tripping, format detection, pretty-printing)
swift test

# Run directly (CLI-hosted GUI)
swift run
```

## Project Structure

```
YamlConvert/
├── Package.swift                  # SPM manifest; depends on Yams 5.x
├── build-app.sh                   # Release build + .app bundle creation
├── Resources/
│   └── Info.plist                 # Bundle metadata, document type associations
├── Icons/
│   ├── YamlConverter.icns         # App icon
│   └── YamlConverter.png          # README icon
├── Sources/YAMLConvert/
│   ├── App/
│   │   ├── YAMLConvertApp.swift   # @main entry, SwiftUI commands, Settings scene
│   │   ├── AppDelegate.swift      # NSApplicationDelegate — dock drops, lifecycle, window close
│   │   └── AppState.swift         # Global state, document/tab/pasteboard management
│   ├── Models/
│   │   ├── ConversionEngine.swift # YAML ↔ JSON parsing, pretty-printing, format detection
│   │   └── Document.swift         # Per-document model — text, dirty state, auto-convert
│   ├── Services/
│   │   ├── SyntaxHighlighter.swift # Context-aware YAML + JSON lexers with token coloring
│   │   └── PreferencesStore.swift  # Persisted preferences to ~/Library/Application Support
│   └── Views/
│       ├── ContentView.swift       # Main window layout, drop handling, status bar
│       ├── EditorPane.swift        # NSTextView wrapper, tab header, copy/paste, toasts
│       ├── EditorSplitView.swift   # Proper View struct for pane visibility toggling
│       ├── TabBarView.swift        # Document tab bar with dirty indicators
│       └── SettingsView.swift      # Font / theme / behavior preferences panel
└── Tests/
    └── YAMLConvertTests/
        └── ConversionEngineTests.swift  # 15 unit tests — all passing
```

## Keyboard Shortcuts

| Shortcut | Action |
|----------|--------|
| ⌘N | New document (uses clipboard if YAML/JSON found) |
| ⌘O | Open file |
| ⌘S | Save |
| ⇧⌘S | Save As YAML |
| ⌘W | Close tab / close window |
| ⌘⇥ | Next tab |
| ⇧⌘⇥ | Previous tab |
| ⇧⌘P | Pretty print |
| ⌥⌘1 | Show YAML only / restore both |
| ⌥⌘2 | Show JSON only / restore both |
| ⌘, | Settings |
| ⌘C | Copy selection (with format toast) |

## Dependencies

- [Yams](https://github.com/jpsim/Yams) 5.x — YAML 1.2 parsing and serialization via Swift Package Manager

## License

MIT
