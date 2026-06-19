import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Main application entry point
@main
struct TransmuteApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appState)
                .frame(minWidth: 800, minHeight: 600)
                .preferredColorScheme(appState.settings.themeMode.colorScheme)
                .onAppear {
                    appDelegate.appState = appState
                    if appState.documents.isEmpty {
                        appState.newDocument()
                    }
                }
                .background(WindowAccessor { window in
                    // Save original SwiftUI delegate, then install our proxy
                    appDelegate.windowDelegate.originalDelegate = window.delegate
                    window.delegate = appDelegate.windowDelegate
                })
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)
        .commands {
            // File menu
            CommandGroup(replacing: .newItem) {
                Button("New Document") {
                    appState.newDocument()
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("Open…") {
                    openFileDialog()
                }
                .keyboardShortcut("o", modifiers: .command)

                Divider()

                Button("Close") {
                    handleClose()
                }
                .keyboardShortcut("w", modifiers: .command)
            }

            CommandGroup(replacing: .saveItem) {
                Button("Save") {
                    guard let doc = appState.activeDocument else { return }
                    appState.saveActiveDocument(format: doc.format(for: doc.editingPane))
                }
                .keyboardShortcut("s", modifiers: .command)

                Menu("Save As…") {
                    ForEach(DocumentFormat.allCases) { format in
                        Button("\(format.rawValue)…") {
                            guard let doc = appState.activeDocument else { return }
                            appState.saveDocumentAs(doc: doc, format: format)
                        }
                    }
                }

                Button("Save As…") {
                    guard let doc = appState.activeDocument else { return }
                    appState.saveDocumentAs(doc: doc, format: doc.format(for: doc.editingPane))
                }
                .keyboardShortcut("S", modifiers: [.command, .shift])

                Divider()

                Button("Pretty Print") {
                    appState.activeDocument?.prettyPrint()
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])
            }

            // Tabs menu
            CommandMenu("Tabs") {
                Button("Next Tab") {
                    navigateTab(forward: true)
                }
                .keyboardShortcut("\t", modifiers: .command)

                Button("Previous Tab") {
                    navigateTab(forward: false)
                }
                .keyboardShortcut("\t", modifiers: [.command, .shift])
            }

            // View menu additions
            CommandMenu("View") {
                Button("Toggle Auto-Convert") {
                    appState.activeDocument?.autoConvert.toggle()
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])

                Divider()

                Button("Show Left Pane Only") {
                    guard let doc = appState.activeDocument else { return }
                    withAnimation(.easeInOut(duration: 0.25)) {
                        if doc.showLeftPane && !doc.showRightPane {
                            // Left already solo — restore both
                            doc.showRightPane = true
                        } else {
                            doc.showLeftPane = true
                            doc.showRightPane = false
                        }
                    }
                }
                .keyboardShortcut("1", modifiers: [.command, .option])

                Button("Show Right Pane Only") {
                    guard let doc = appState.activeDocument else { return }
                    withAnimation(.easeInOut(duration: 0.25)) {
                        if doc.showRightPane && !doc.showLeftPane {
                            // Right already solo — restore both
                            doc.showLeftPane = true
                        } else {
                            doc.showRightPane = true
                            doc.showLeftPane = false
                        }
                    }
                }
                .keyboardShortcut("2", modifiers: [.command, .option])
            }

            // Help menu
            CommandGroup(replacing: .help) {
                Button("Transmute Help") {
                    showHelp()
                }
                .keyboardShortcut("?", modifiers: .command)
            }
        }

        // Settings window
        #if os(macOS)
        Settings {
            SettingsView()
                .environmentObject(appState)
        }
        #endif
    }

    // MARK: - Close handling

    /// Cmd+W or menu File > Close
    private func handleClose() {
        appState.closeCurrentTab {
            NSApp.keyWindow?.close()
        }
    }

    // MARK: - Helpers

    private func openFileDialog() {
        let panel = NSOpenPanel()
        panel.title = "Open Document"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [
            .yaml,
            UTType(filenameExtension: "yml")!,
            .json,
            UTType(filenameExtension: "toml")!,
            UTType(filenameExtension: "toon")!,
        ]

        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            appState.openDocument(from: url)
        }
    }

    private func navigateTab(forward: Bool) {
        guard let activeID = appState.activeDocumentID,
              let idx = appState.documents.firstIndex(where: { $0.id == activeID })
        else { return }

        let newIdx: Int
        if forward {
            newIdx = (idx + 1) % appState.documents.count
        } else {
            newIdx = (idx - 1 + appState.documents.count) % appState.documents.count
        }
        appState.activeDocumentID = appState.documents[newIdx].id
    }

    private func showHelp() {
        let alert = NSAlert()
        alert.messageText = "Transmute"
        alert.informativeText = """
        A live converter for YAML, JSON, TOML, and TOON.

        • Pick each pane's format from its header menu — convert any format to any other
        • Type in either pane to see live conversion
        • Use Pretty Print (⇧⌘P) to format documents
        • Drag and drop YAML, JSON, TOML, or TOON files onto the window
        • ⌘N for new document (uses clipboard content if available)
        • ⌘S to save, ⇧⌘S for Save As (editing pane's format)
        • Toggle theme via the status bar
        • ⌘O to open files
        • ⌘W close tab / close window
        • Navigate tabs with ⌘⇥ and ⇧⌘⇥
        """
        alert.addButton(withTitle: "OK")
        alert.alertStyle = .informational
        alert.runModal()
    }
}

// MARK: - Window delegate installer

/// Uses a custom NSView that sets the window delegate when it moves to a window
final class DelegateInstaller: NSView {
    var onWindow: ((NSWindow) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window = self.window {
            onWindow?(window)
        }
    }
}

struct WindowAccessor: NSViewRepresentable {
    let onWindow: (NSWindow) -> Void

    func makeNSView(context: Context) -> DelegateInstaller {
        let view = DelegateInstaller()
        view.onWindow = onWindow
        return view
    }

    func updateNSView(_ nsView: DelegateInstaller, context: Context) {
        nsView.onWindow = onWindow
    }
}
