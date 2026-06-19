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
    let pane: Pane
    @EnvironmentObject var appState: AppState

    @State private var showCopiedToast = false
    @State private var toastWorkItem: DispatchWorkItem?
    @State private var isActive: Bool = false

    /// The format this pane currently displays.
    private var format: DocumentFormat { document.format(for: pane) }

    var body: some View {
        VStack(spacing: 0) {
            // Tab header — per-pane format picker plus copy / pretty-print actions.
            // Tapping empty header space activates the pane; the controls handle
            // their own taps.
            HStack(spacing: 6) {
                Picker("", selection: Binding(
                    get: { document.format(for: pane) },
                    set: { document.changeFormat(of: pane, to: $0) }
                )) {
                    ForEach(DocumentFormat.allCases) { fmt in
                        Text(fmt.rawValue).tag(fmt)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .fixedSize()
                .font(.system(size: 12, weight: isActive ? .bold : .regular))
                .help("Format for this pane")

                Spacer()

                Image(systemName: "doc.on.doc")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
                    .highPriorityGesture(TapGesture().onEnded { copyToClipboard() })
                    .help("Copy \(format.rawValue) to Clipboard")

                if !format.isBinary {
                    Image(systemName: "text.alignleft")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                        .highPriorityGesture(TapGesture().onEnded { activate(); document.prettyPrint() })
                        .help("Pretty Print \(format.rawValue)")
                } else {
                    // Binary: show byte count instead of pretty-print button.
                    let byteCount = (try? Data(compactHex: document.text(for: pane)))?.count ?? 0
                    Text("\(byteCount) B")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .monospacedDigit()
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
            .onTapGesture { activate() }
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

            // Editor — text for text formats, hex dump for binary formats
            ZStack(alignment: .topTrailing) {
                let textBinding = Binding(
                    get: { document.text(for: pane) },
                    set: { newValue in document.paneDidChange(pane, newValue) }
                )

                if format.isBinary {
                    BinaryHexView(
                        text: textBinding,
                        format: format,
                        fontSize: appState.settings.fontSize,
                        fontName: appState.settings.fontName,
                        onTextChange: { _ in },
                        onBecomeActive: { activate() },
                        onCopyAction: { showCopyToast() },
                        onPasteIntercepted: { pastedString in
                            handleSmartPaste(pastedString)
                        }
                    )
                } else {
                    HighlightedEditor(
                        text: textBinding,
                        format: format,
                        fontSize: appState.settings.fontSize,
                        fontName: appState.settings.fontName,
                        onTextChange: { _ in },
                        onBecomeActive: { activate() },
                        onCopyAction: {
                            showCopyToast()
                        },
                        onPasteIntercepted: { pastedString in
                            handleSmartPaste(pastedString)
                        }
                    )
                }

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
            isActive = document.editingPane == pane
        }
        .onChange(of: document.editingPane) { _, newPane in
            withAnimation(.easeInOut(duration: 0.15)) {
                isActive = newPane == pane
            }
        }
    }

    private func activate() {
        isActive = true
        document.editingPane = pane
    }

    private func copyToClipboard() {
        let content = document.text(for: pane)
        guard !content.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(content, forType: .string)
        showCopyToast()
    }

    /// Smart paste: if pasted content doesn't parse as this pane's format but does
    /// parse as the opposite pane's format, redirect it there.
    /// Returns true if the paste was handled (redirected).
    private func handleSmartPaste(_ pastedString: String) -> Bool {
        let trimmed = pastedString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        // If it parses as this pane's own format, let the default paste proceed.
        if (try? ConversionEngine.parse(trimmed, as: format)) != nil {
            return false
        }

        // Otherwise, if it parses as the opposite pane's format, redirect it there.
        let otherFormat = document.format(for: pane.opposite)
        guard otherFormat != format,
              (try? ConversionEngine.parse(trimmed, as: otherFormat)) != nil
        else {
            return false // can't place it — let the default paste handle it
        }

        document.setText(trimmed, for: pane.opposite)
        document.paneDidChange(pane.opposite, trimmed)
        document.editingPane = pane.opposite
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
