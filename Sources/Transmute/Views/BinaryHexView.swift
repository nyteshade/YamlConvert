import SwiftUI
import AppKit

/// A two-panel view for binary formats (MessagePack, CBOR).
///
/// Top panel: read-only xxd-style hex dump of the current binary content.
/// Bottom panel: editable compact hex string (what the codec stores as text).
///
/// The split is user-resizable. The dump panel updates reactively whenever the
/// editable hex changes.
struct BinaryHexView: View {
    @Binding var text: String
    var format: DocumentFormat
    var fontSize: CGFloat
    var fontName: String
    var onTextChange: ((String) -> Void)?
    var onBecomeActive: (() -> Void)?
    var onCopyAction: (() -> Void)?
    var onPasteIntercepted: ((String) -> Bool)?

    private var hexDumpText: String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "(empty)" }
        guard let data = try? Data(compactHex: trimmed) else {
            return "(invalid hex)"
        }
        return data.hexDump
    }

    private var byteCount: Int {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let data = try? Data(compactHex: trimmed) else { return 0 }
        return data.count
    }

    var body: some View {
        VSplitView {
            // Top: xxd dump — monospaced, read-only, horizontally scrollable.
            VStack(spacing: 0) {
                HStack {
                    Text("Hex dump")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .padding(.leading, 8)
                    Spacer()
                    if byteCount > 0 {
                        Text("\(byteCount) bytes")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .padding(.trailing, 8)
                    }
                }
                .padding(.vertical, 3)
                .background(Color(NSColor.windowBackgroundColor).opacity(0.6))

                Rectangle()
                    .fill(Color(NSColor.separatorColor).opacity(0.3))
                    .frame(height: 1)

                ScrollView([.horizontal, .vertical]) {
                    Text(hexDumpText)
                        .font(Font.custom(fontName, size: max(fontSize - 2, 10)).monospaced())
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .textSelection(.enabled)
                }
                .background(Color(NSColor.controlBackgroundColor).opacity(0.5))
            }
            .frame(minHeight: 100)

            // Bottom: editable compact hex string.
            VStack(spacing: 0) {
                HStack {
                    Text("Hex data  ·  edit here")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .padding(.leading, 8)
                    Spacer()
                }
                .padding(.vertical, 3)
                .background(Color(NSColor.windowBackgroundColor).opacity(0.6))

                Rectangle()
                    .fill(Color(NSColor.separatorColor).opacity(0.3))
                    .frame(height: 1)

                HighlightedEditor(
                    text: $text,
                    format: format,
                    fontSize: fontSize,
                    fontName: fontName,
                    onTextChange: onTextChange,
                    onBecomeActive: onBecomeActive,
                    onCopyAction: onCopyAction,
                    onPasteIntercepted: onPasteIntercepted
                )
            }
            .frame(minHeight: 60)
        }
    }
}
