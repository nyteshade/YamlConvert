import SwiftUI
import AppKit

/// Settings panel for font, theme, and behavior preferences
struct SettingsView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            // Title bar
            HStack {
                Text("Settings")
                    .font(.title2)
                    .fontWeight(.semibold)
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }
            .padding()

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Font section
                    GroupBox(label: Label("Font", systemImage: "textformat")) {
                        VStack(alignment: .leading, spacing: 12) {
                            // Font family
                            Picker("Font Family:", selection: $appState.settings.fontName) {
                                ForEach(appState.settings.availableMonospaceFonts, id: \.self) { font in
                                    Text(font)
                                        .font(.custom(font, size: 12))
                                        .tag(font)
                                }
                            }
                            .pickerStyle(.menu)

                            // Font size
                            HStack {
                                Text("Font Size:")
                                Slider(value: $appState.settings.fontSize, in: 8...32, step: 1)
                                    .frame(width: 200)
                                Text("\(Int(appState.settings.fontSize)) pt")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .frame(width: 40, alignment: .trailing)
                            }

                            // Tab width
                            HStack {
                                Text("Tab Width:")
                                Picker("", selection: $appState.settings.tabWidth) {
                                    Text("2").tag(2)
                                    Text("4").tag(4)
                                    Text("8").tag(8)
                                }
                                .pickerStyle(.segmented)
                                .frame(width: 120)
                            }

                            // Preview
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Preview:")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Text("name: Example\nversion: 1.0.0\ntags:\n  - yaml\n  - json\n  - converter")
                                    .font(.custom(appState.settings.fontName, size: appState.settings.fontSize))
                                    .padding(8)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(Color(NSColor.textBackgroundColor))
                                    .cornerRadius(6)
                            }
                        }
                        .padding(8)
                    }

                    // Appearance section
                    GroupBox(label: Label("Appearance", systemImage: "paintpalette")) {
                        VStack(alignment: .leading, spacing: 12) {
                            Picker("Theme:", selection: $appState.settings.themeMode) {
                                ForEach(ThemeMode.allCases) { mode in
                                    Text(mode.rawValue).tag(mode)
                                }
                            }
                            .pickerStyle(.radioGroup)
                            .horizontalRadioGroupLayout()

                            Text("System: follows your macOS appearance setting")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .padding(8)
                    }

                    // Behavior section
                    GroupBox(label: Label("Behavior", systemImage: "gearshape.2")) {
                        VStack(alignment: .leading, spacing: 12) {
                            Toggle("Auto-convert on edit", isOn: $appState.settings.autoConvert)
                                .help("When enabled, the other format updates live as you type")

                            Picker("Default format:", selection: $appState.settings.defaultFormat) {
                                ForEach(DocumentFormat.allCases) { fmt in
                                    Text(fmt.rawValue).tag(fmt)
                                }
                            }
                            .pickerStyle(.radioGroup)
                            .horizontalRadioGroupLayout()
                        }
                        .padding(8)
                    }
                }
                .padding()
            }
        }
        .frame(width: 520, height: 580)
    }
}
