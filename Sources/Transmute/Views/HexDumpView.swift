import SwiftUI
import AppKit

/// Read-only xxd-style hex dump for binary format panes (MessagePack, CBOR).
///
/// Renders the hex string stored in the pane text binding as a formatted hex dump.
/// The content is selectable and copyable but not editable from the UI.
struct HexDumpView: NSViewRepresentable {
    let hexString: String
    let fontSize: CGFloat
    let fontName: String

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false

        let textView = NSTextView()
        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = false
        textView.drawsBackground = false
        textView.textContainer?.widthTracksTextView = false
        textView.textContainer?.containerSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
        textView.isHorizontallyResizable = true
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)

        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }

        let font = NSFont(name: fontName, size: fontSize)
            ?? NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)

        let dump: String
        if let data = try? Data(compactHex: hexString), !data.isEmpty {
            dump = data.hexDump
        } else if hexString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            dump = ""
        } else {
            dump = "(invalid hex data)"
        }

        // Only update if content actually changed — avoids resetting scroll position.
        if textView.string != dump {
            let attributed = NSAttributedString(
                string: dump,
                attributes: [
                    .font: font,
                    .foregroundColor: NSColor.textColor,
                ]
            )
            textView.textStorage?.setAttributedString(attributed)
        } else {
            textView.font = font
        }
    }
}
