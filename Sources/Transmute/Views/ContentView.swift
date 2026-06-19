import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Main window content with split editors and tab bar
struct ContentView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack(spacing: 0) {
            TabBarView()
                .padding(.horizontal, 6)
                .padding(.top, 4)

            Divider()

            // Main content
            if let document = appState.activeDocument {
                editorContent(for: document)
            } else {
                welcomeView
            }

            // Status bar
            statusBar
        }
        .frame(minWidth: 800, minHeight: 600)
        .onDrop(of: [.fileURL, .utf8PlainText, .text], isTargeted: nil) { providers, _ in
            handleDrop(providers: providers)
            return true
        }
    }

    @ViewBuilder
    private func editorContent(for document: Document) -> some View {
        EditorSplitView(document: document)
    }

    private var welcomeView: some View {
        VStack(spacing: 24) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 48))
                .foregroundColor(.secondary)

            Text("YAML · JSON · TOML · TOON Converter")
                .font(.largeTitle)
                .fontWeight(.bold)

            Text("Open a document or create a new one to get started")
                .foregroundColor(.secondary)

            HStack(spacing: 16) {
                Button("New Document") {
                    appState.newDocument()
                }
                .buttonStyle(.borderedProminent)

                Button("Open File…") {
                    openFileDialog()
                }
                .buttonStyle(.bordered)
            }

            VStack(spacing: 4) {
                Text("Tip: Drag and drop YAML, JSON, TOML, or TOON files here")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text("Tip: Copy YAML or JSON to clipboard, then ⌘N")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(20)
        .background(Color(NSColor.textBackgroundColor).opacity(0.3))
        .onDrop(of: [.fileURL, .utf8PlainText, .text], isTargeted: nil) { providers, _ in
            handleDrop(providers: providers)
            return true
        }
    }

    private var statusBar: some View {
        HStack(spacing: 0) {
            if let doc = appState.activeDocument {
                HStack(spacing: 6) {
                    Circle()
                        .fill(doc.isDirty ? Color.orange : Color.green)
                        .frame(width: 7, height: 7)
                    Text(doc.fileURL?.path ?? "Untitled")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.head)
                }

                Spacer()

                HStack(spacing: 16) {
                    Text("Editing: \(doc.format(for: doc.editingPane).rawValue)")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    if let error = doc.lastError {
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.red)
                            .lineLimit(1)
                    }
                }
            } else {
                Text("No document open")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            // Auto-convert toggle
            if let doc = appState.activeDocument {
                Toggle(isOn: Binding(
                    get: { doc.autoConvert },
                    set: { doc.autoConvert = $0 }
                )) {
                    Text("Auto")
                        .font(.caption)
                }
                .toggleStyle(.switch)
                .controlSize(.mini)
                .help("Auto-convert between formats")
                .padding(.trailing, 8)
            }

            // Theme picker
            Picker("", selection: $appState.settings.themeMode) {
                ForEach(ThemeMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .controlSize(.mini)
            .frame(width: 180)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(NSColor.windowBackgroundColor).opacity(0.9))
        .overlay(Divider(), alignment: .top)
    }

    // MARK: - Drop handling

    private func handleDrop(providers: [NSItemProvider]) {
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    guard let data = item as? Data,
                          let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                    DispatchQueue.main.async {
                        appState.openDocument(from: url.standardizedFileURL)
                    }
                }
                continue
            }

            if provider.hasItemConformingToTypeIdentifier(UTType.utf8PlainText.identifier) ||
               provider.hasItemConformingToTypeIdentifier(UTType.text.identifier) {
                // Capture the advertised UTIs so the detector can trust an explicit
                // type (e.g. public.json) before falling back to content sniffing.
                let typeIDs = provider.registeredTypeIdentifiers
                provider.loadItem(forTypeIdentifier: UTType.utf8PlainText.identifier, options: nil) { item, _ in
                    if let text = item as? String, !text.isEmpty {
                        DispatchQueue.main.async {
                            appState.openDocument(from: text, title: "Dropped Content", typeIdentifiers: typeIDs)
                        }
                    }
                }
            }
        }
    }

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
}
