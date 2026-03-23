//
//  SettingsView.swift
//  Project 417 Vault
//

import SwiftUI
#if os(macOS)
import AppKit
#endif

struct SettingsView: View {
    @EnvironmentObject private var apiClient: APIClient
    @EnvironmentObject private var onDeviceVault: OnDeviceVaultStore
    @State private var urlText: String = ""

    /// Parent dismisses Settings first, then presents `fileImporter` — iOS cannot show the document picker while a sheet is already up.
    var onRequestImportFolder: (() -> Void)? = nil
    var onRequestImportFiles: (() -> Void)? = nil

    var body: some View {
        Form {
            Section {
                Toggle("On-device only (no server)", isOn: $onDeviceVault.isOnDeviceMode)
                Text("Search and Ask run on this device over bundled demo text plus any markdown you import. No Mac, no Wi‑Fi API required.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("Indexed chunks: \(onDeviceVault.indexedChunkCount) · Imported files: \(onDeviceVault.importedFileCount)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Vault mode")
            }

            Section {
                TextField("API base URL", text: $urlText)
                    .disabled(onDeviceVault.isOnDeviceMode)
                    .textContentType(.URL)
                    .autocorrectionDisabled()
#if os(iOS)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
#endif
                VStack(alignment: .leading, spacing: 6) {
                    Text("Used only when “On-device only” is off.")
                    Text("Simulator or Mac: http://127.0.0.1:8000 (no trailing slash).")
                    Text("Physical iPhone: your Mac’s LAN IP, e.g. http://192.168.1.23:8000 — not 127.0.0.1.")
                    Text("API must listen on all interfaces, e.g. uvicorn … --host 0.0.0.0 --port 8000.")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            } header: {
                Text("417 Vault backend")
            }

            Section {
#if os(iOS)
                Button("Import markdown folder…") {
                    onRequestImportFolder?()
                }
                .disabled(!onDeviceVault.isOnDeviceMode)

                Button("Import markdown files…") {
                    onRequestImportFiles?()
                }
                .disabled(!onDeviceVault.isOnDeviceMode)
#else
                Button("Import markdown folder…") {
                    pickFolderMac()
                }
                .disabled(!onDeviceVault.isOnDeviceMode)
#endif

                Button("Clear imported markdown", role: .destructive) {
                    try? onDeviceVault.clearImportedMarkdown()
                }
                .disabled(!onDeviceVault.isOnDeviceMode || onDeviceVault.importedFileCount == 0)

                Text("On iPhone: Settings closes briefly, then the Files picker opens (iOS cannot stack both at once). Pick your iCloud folder (e.g. 449); files are copied into the app.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Text("On-device corpus")
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 400, minHeight: 120)
        .onAppear {
            urlText = apiClient.baseURL
        }
        .onChange(of: urlText) { _, newValue in
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                apiClient.baseURL = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            }
        }
        .alert("Vault", isPresented: Binding(
            get: { onDeviceVault.lastMessage != nil },
            set: { if !$0 { onDeviceVault.lastMessage = nil } }
        )) {
            Button("OK", role: .cancel) { onDeviceVault.lastMessage = nil }
        } message: {
            Text(onDeviceVault.lastMessage ?? "")
        }
    }

#if os(macOS)
    private func pickFolderMac() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try onDeviceVault.importMarkdownTree(from: url)
            } catch {
                onDeviceVault.lastMessage = error.localizedDescription
            }
        }
    }
#endif
}

#Preview {
    SettingsView()
        .environmentObject(APIClient())
        .environmentObject(OnDeviceVaultStore())
}
