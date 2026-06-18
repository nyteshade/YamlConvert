import SwiftUI
import AppKit

// MARK: - Highlighted editor (NSTextView wrapper)

struct HighlightedEditor: NSViewRepresentable {
    @Binding var text: String
    var format: DocumentFormat
    var fontSize: CGFloat
    var fontName: String
    var isEditable: Bool = true
    var onTextChange: ((String) -> Void)?
    var onBecomeActive: (() -> Void)?
    var onCopyAction: (() -> Void)?
    var onPasteIntercepted: ((String) -> Bool)?

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false

        let textView = CopyReportingTextView()
        textView.onCopy = { context.coordinator.parent.onCopyAction?() }
        textView.onPasteDetected = { str in
            context.coordinator.parent.onPasteIntercepted?(str) ?? false
        }
        textView.onBecomeFirstResponder = {
            context.coordinator.parent.onBecomeActive?()
        }
        textView.delegate = context.coordinator
        textView.isEditable = isEditable
        textView.isSelectable = true
        textView.allowsUndo = true
        textView.isRichText = false
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.smartInsertDeleteEnabled = false
        textView.textContainer?.widthTracksTextView = false
        textView.textContainer?.containerSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
        textView.isHorizontallyResizable = true
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)

        scrollView.documentView = textView
        context.coordinator.textView = textView
        context.coordinator.scrollView = scrollView

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }

        let currentText = textView.string
        if currentText != text {
            let selectedRanges = textView.selectedRanges
            let attributed = SyntaxHighlighter.highlight(
                text, format: format, fontSize: fontSize, fontName: fontName
            )
            textView.textStorage?.setAttributedString(attributed)
            textView.selectedRanges = selectedRanges
        } else {
            let selectedRanges = textView.selectedRanges
            let attributed = SyntaxHighlighter.highlight(
                text, format: format, fontSize: fontSize, fontName: fontName
            )
            textView.textStorage?.setAttributedString(attributed)
            textView.selectedRanges = selectedRanges
        }

        let font = NSFont(name: fontName, size: fontSize)
            ?? NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        textView.font = font
    }

    class Coordinator: NSObject, NSTextViewDelegate {
        var parent: HighlightedEditor
        weak var textView: NSTextView?
        weak var scrollView: NSScrollView?

        init(_ parent: HighlightedEditor) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = textView else { return }
            parent.text = textView.string
            parent.onTextChange?(textView.string)
        }

        func textDidBeginEditing(_ notification: Notification) {
            parent.onBecomeActive?()
        }
    }
}

// MARK: - Editor pane with header, active border, copy button, toast

struct EditorPane: View {
    @ObservedObject var document: Document
    let format: DocumentFormat
    @EnvironmentObject var appState: AppState

    @State private var showCopiedToast = false
    @State private var toastWorkItem: DispatchWorkItem?
    @State private var isActive: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            // Tab header — full-width button to switch panes, inner actions use high-priority gestures
            Button(action: {
                isActive = true
                document.editingPane = format
            }) {
                HStack(spacing: 6) {
                    Text(format.rawValue)
                        .font(.system(size: 12, weight: isActive ? .bold : .regular))
                        .foregroundColor(isActive ? .primary : .secondary)

                    Spacer()

                    Image(systemName: "doc.on.doc")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                        .highPriorityGesture(TapGesture().onEnded { copyToClipboard() })
                        .help("Copy \(format.rawValue) to Clipboard")

                    Image(systemName: "text.alignleft")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                        .highPriorityGesture(TapGesture().onEnded { document.prettyPrint() })
                        .help("Pretty Print \(format.rawValue)")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .background(
                isActive
                    ? Color.accentColor.opacity(0.12)
                    : Color(NSColor.controlBackgroundColor).opacity(0.4)
            )

            // Active indicator bar at top of tab
            if isActive {
                Rectangle()
                    .fill(Color.accentColor)
                    .frame(height: 2)
            } else {
                Rectangle()
                    .fill(Color.clear)
                    .frame(height: 2)
            }

            // Subtle separator
            Rectangle()
                .fill(Color(NSColor.separatorColor).opacity(0.3))
                .frame(height: 1)

            // Editor
            ZStack(alignment: .topTrailing) {
                let textBinding = Binding(
                    get: {
                        format == .yaml ? document.yamlText : document.jsonText
                    },
                    set: { newValue in
                        if format == .yaml {
                            document.yamlDidChange(newValue)
                        } else {
                            document.jsonDidChange(newValue)
                        }
                    }
                )

                HighlightedEditor(
                    text: textBinding,
                    format: format,
                    fontSize: appState.settings.fontSize,
                    fontName: appState.settings.fontName,
                    onTextChange: { _ in },
                    onBecomeActive: {
                        isActive = true
                        document.editingPane = format
                    },
                    onCopyAction: {
                        showCopyToast()
                    },
                    onPasteIntercepted: { pastedString in
                        handleSmartPaste(pastedString)
                    }
                )

                // Error overlay
                if let error = document.lastError {
                    VStack {
                        Spacer()
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.red)
                            Text(error)
                                .font(.caption)
                                .foregroundColor(.red)
                                .lineLimit(3)
                            Spacer()
                            Button("Dismiss") { document.lastError = nil }
                                .font(.caption)
                        }
                        .padding(6)
                        .background(Color.red.opacity(0.1))
                        .cornerRadius(6)
                        .padding(4)
                    }
                }

                // Copy toast
                if showCopiedToast {
                    VStack {
                        Spacer()
                        HStack(spacing: 6) {
                            Image(systemName: "doc.on.clipboard")
                                .foregroundColor(.white)
                            Text("\(format.rawValue) copied")
                                .font(.caption)
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.black.opacity(0.75)))
                        .padding(8)
                    }
                    .transition(.opacity.combined(with: .scale))
                    .animation(.easeInOut(duration: 0.25), value: showCopiedToast)
                }
            }
        }

        .background(
            // Pasteboard source notice
            Group {
                if document.showPasteboardNotice {
                    PasteboardNoticeOverlay(document: document)
                }
            }
        )
        .onAppear {
            isActive = document.editingPane == format
        }
        .onChange(of: document.editingPane) { _, newPane in
            withAnimation(.easeInOut(duration: 0.15)) {
                isActive = newPane == format
            }
        }
    }

    private func copyToClipboard() {
        let content = format == .yaml ? document.yamlText : document.jsonText
        guard !content.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(content, forType: .string)
        showCopyToast()
    }

    /// Smart paste: if pasted content is valid for the OTHER format, redirect it there.
    /// Returns true if the paste was handled (redirected).
    private func handleSmartPaste(_ pastedString: String) -> Bool {
        let trimmed = pastedString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        let detectedFormat: DocumentFormat
        if (try? ConversionEngine.parseJSON(trimmed)) != nil {
            detectedFormat = .json
        } else if (try? ConversionEngine.parseYAML(trimmed)) != nil {
            detectedFormat = .yaml
        } else {
            return false // can't parse as either — let default paste handle it
        }

        // If the pasted content matches the current pane's format, let default paste proceed
        if detectedFormat == format {
            return false
        }

        // Content is the opposite format — redirect it
        switch detectedFormat {
        case .json:
            document.jsonText = trimmed
            document.jsonDidChange(trimmed)
        case .yaml:
            document.yamlText = trimmed
            document.yamlDidChange(trimmed)
        }

        // Switch focus to the pane that received the content
        document.editingPane = detectedFormat
        showCopyToast() // feedback
        return true
    }

    private func showCopyToast() {
        toastWorkItem?.cancel()
        withAnimation { showCopiedToast = true }
        let work = DispatchWorkItem {
            withAnimation { showCopiedToast = false }
        }
        toastWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }
}

// MARK: - Pasteboard notice overlay

struct PasteboardNoticeOverlay: View {
    @ObservedObject var document: Document
    @State private var permanentlyHide = false
    @State private var opacity: Double = 0

    var body: some View {
        VStack {
            Spacer()
            HStack(spacing: 12) {
                Image(systemName: "doc.on.clipboard")
                    .font(.title2)
                    .foregroundColor(.accentColor)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Content pasted from clipboard")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                    Text("Auto-dismissing in a moment")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                Toggle("Don't show again", isOn: $permanentlyHide)
                    .font(.caption)
                    .toggleStyle(.checkbox)

                Button("Dismiss") {
                    dismissOverlay()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(.ultraThinMaterial)
                    .shadow(color: .black.opacity(0.12), radius: 8, x: 0, y: 2)
            )
            .padding(12)
        }
        .opacity(opacity)
        .onAppear {
            withAnimation(.easeIn(duration: 0.3)) { opacity = 1 }
            // Auto-dismiss after 5 seconds
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
                dismissOverlay()
            }
        }
    }

    private func dismissOverlay() {
        if permanentlyHide {
            PreferencesStore.hidePasteboardNotice = true
        }
        withAnimation(.easeOut(duration: 0.25)) { opacity = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            document.showPasteboardNotice = false
        }
    }
}

// MARK: - Custom NSTextView that reports copy via Cmd+C

final class CopyReportingTextView: NSTextView {
    var onCopy: (() -> Void)?
    var onPasteDetected: ((String) -> Bool)?
    var onBecomeFirstResponder: (() -> Void)?

    override func becomeFirstResponder() -> Bool {
        let result = super.becomeFirstResponder()
        if result {
            onBecomeFirstResponder?()
        }
        return result
    }

    override func copy(_ sender: Any?) {
        super.copy(sender)
        onCopy?()
    }

    override func paste(_ sender: Any?) {
        if let pasteString = NSPasteboard.general.string(forType: .string),
           onPasteDetected?(pasteString) == true {
            return
        }
        super.paste(sender)
        onCopy?()
    }
}
