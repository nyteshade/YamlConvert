import SwiftUI

/// Custom tab bar for document tabs
struct TabBarView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                ForEach(appState.documents) { doc in
                    TabButton(
                        document: doc,
                        isActive: appState.activeDocumentID == doc.id,
                        onSelect: { appState.activeDocumentID = doc.id },
                        onClose: {
                            appState.closeCurrentTab {
                                NSApp.keyWindow?.close()
                            }
                        }
                    )
                }

                // New tab button
                Button(action: { appState.newDocument() }) {
                    Image(systemName: "plus")
                        .font(.caption)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .contentShape(Rectangle())
                .help("New Document")
            }
            .padding(.horizontal, 4)
        }
        .frame(height: 32)
        .background(Color(NSColor.windowBackgroundColor).opacity(0.5))
    }
}

struct TabButton: View {
    @ObservedObject var document: Document
    let isActive: Bool
    let onSelect: () -> Void
    let onClose: () -> Void

    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 4) {
            // Dirty indicator
            if document.isDirty {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 7, height: 7)
            } else {
                Circle()
                    .fill(Color.clear)
                    .frame(width: 7, height: 7)
            }

            Text(document.title)
                .font(.system(size: 12))
                .lineLimit(1)
                .truncationMode(.tail)

            // Close button
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
            }
            .buttonStyle(.plain)
            .opacity(isHovering || isActive ? 1 : 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(isActive ? Color(NSColor.controlBackgroundColor) : Color.clear)
        )
        .onHover { hovering in
            isHovering = hovering
        }
        .onTapGesture { onSelect() }
        .help(document.fileURL?.path ?? "Untitled")
    }
}
