import SwiftUI

/// Split view for YAML + JSON editors. Must be a proper View struct so
/// @Published changes to the Document are observed correctly.
struct EditorSplitView: View {
    @ObservedObject var document: Document

    var body: some View {
        HStack(spacing: 0) {
            if document.showLeftPane {
                EditorPane(document: document, pane: .left)
                    .frame(minWidth: 200)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }

            if document.showRightPane {
                if document.showLeftPane {
                    Rectangle()
                        .fill(Color(NSColor.separatorColor).opacity(0.5))
                        .frame(width: 1)
                }
                EditorPane(document: document, pane: .right)
                    .frame(minWidth: 200)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color(NSColor.separatorColor).opacity(0.5), lineWidth: 1)
        )
        .padding(8)
    }
}
