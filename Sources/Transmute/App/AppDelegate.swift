import SwiftUI
import AppKit

/// App delegate that handles open-file events, dock drop, and lifecycle
final class AppDelegate: NSObject, NSApplicationDelegate, ObservableObject {

    /// Direct reference to AppState, set by the SwiftUI App on launch
    weak var appState: AppState?

    /// Window delegate that handles the close button (red X)
    let windowDelegate = CloseWindowDelegate()

    func applicationDidFinishLaunching(_ notification: Notification) {
        windowDelegate.appDelegate = self
        // Observe window close attempts — SwiftUI may override window.delegate
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowWillClose(_:)),
            name: NSWindow.willCloseNotification,
            object: nil
        )
    }

    /// Intercept window close to show save dialog for dirty documents.
    /// Since we can't cancel willClose, we pre-check in closeCurrentTab
    /// and reject the close if user cancels.
    @objc private func windowWillClose(_ notification: Notification) {
        // The close is already in progress; we rely on the CloseWindowDelegate
        // to intercept via windowShouldClose. This is a backup.
    }

    /// Handle files opened via Finder, dock drop, or Open With
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            appState?.openDocument(from: url)
        }
    }

    /// Handle the Reopen event (clicking dock icon when windows are closed)
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            // No visible windows — check for fresh pasteboard content
            if let state = appState {
                // Clear stale documents so the new window picks up current pasteboard
                state.documents = []
                state.activeDocumentID = nil

                // Try to create a document from pasteboard (will be empty if clipboard is irrelevant)
                state.newDocument()
            }

            if let window = sender.windows.first {
                window.makeKeyAndOrderFront(nil)
            }
        }
        return true
    }

    /// Terminate confirmation for unsaved documents
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let appState = appState else { return .terminateNow }

        let dirtyDocs = appState.documents.filter { $0.isDirty }
        if dirtyDocs.isEmpty { return .terminateNow }

        let alert = NSAlert()
        alert.messageText = "Unsaved Documents"
        alert.informativeText = "You have \(dirtyDocs.count) unsaved document(s). Do you want to save before quitting?"
        alert.addButton(withTitle: "Review Unsaved…")
        alert.addButton(withTitle: "Discard")
        alert.addButton(withTitle: "Cancel")
        alert.alertStyle = .warning

        let response = alert.runModal()
        switch response {
        case .alertFirstButtonReturn:
            // Don't terminate — let user review
            return .terminateCancel
        case .alertSecondButtonReturn:
            return .terminateNow
        default:
            return .terminateCancel
        }
    }
}

// MARK: - Window close delegate (intercepts red X button, chains with SwiftUI's delegate)

final class CloseWindowDelegate: NSObject, NSWindowDelegate {
    weak var appDelegate: AppDelegate?
    /// The original SwiftUI delegate — we forward unhandled methods to it
    weak var originalDelegate: NSWindowDelegate?

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        // First ask the original delegate (SwiftUI)
        if let orig = originalDelegate,
           orig.responds(to: #selector(NSWindowDelegate.windowShouldClose(_:))) {
            let shouldClose = orig.windowShouldClose?(sender) ?? true
            if !shouldClose {
                return false
            }
        }

        // Then do our dirty-document check
        guard let state = appDelegate?.appState else { return true }

        let dirtyDocs = state.documents.filter { $0.isDirty }
        guard !dirtyDocs.isEmpty else { return true }

        // One dirty doc
        if dirtyDocs.count == 1, let doc = dirtyDocs.first {
            let alert = NSAlert()
            alert.messageText = "Do you want to save the changes made to “\(doc.title)”?"
            alert.informativeText = "Your changes will be lost if you don't save them."
            alert.addButton(withTitle: "Save")
            alert.addButton(withTitle: "Discard")
            alert.addButton(withTitle: "Cancel")
            alert.alertStyle = .warning

            switch alert.runModal() {
            case .alertFirstButtonReturn:
                let format = doc.format(for: doc.editingPane)
                if let url = doc.fileURL {
                    try? doc.save(to: url, as: AppState.format(forExtension: url.pathExtension) ?? format)
                } else {
                    state.saveDocumentAs(doc: doc, format: format)
                    return false
                }
            case .alertSecondButtonReturn:
                break
            default:
                return false
            }
        } else if dirtyDocs.count > 1 {
            let alert = NSAlert()
            alert.messageText = "You have \(dirtyDocs.count) documents with unsaved changes."
            alert.informativeText = "Do you want to review each before closing?"
            alert.addButton(withTitle: "Review…")
            alert.addButton(withTitle: "Discard All")
            alert.addButton(withTitle: "Cancel")
            alert.alertStyle = .warning

            switch alert.runModal() {
            case .alertFirstButtonReturn:
                return false
            case .alertSecondButtonReturn:
                break
            default:
                return false
            }
        }

        return true
    }

    // Forward other delegate methods to original
    override func responds(to aSelector: Selector!) -> Bool {
        if super.responds(to: aSelector) { return true }
        return originalDelegate?.responds(to: aSelector) ?? false
    }

    override func forwardingTarget(for aSelector: Selector!) -> Any? {
        if let orig = originalDelegate, orig.responds(to: aSelector) {
            return orig
        }
        return super.forwardingTarget(for: aSelector)
    }
}
