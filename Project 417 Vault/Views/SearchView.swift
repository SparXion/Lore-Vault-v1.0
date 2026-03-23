//
//  SearchView.swift
//  Project 417 Vault
//

import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#endif

struct SearchView: View {
    @EnvironmentObject private var apiClient: APIClient
    @EnvironmentObject private var sessionManager: SessionManager
    @EnvironmentObject private var onDeviceVault: OnDeviceVaultStore

    @State private var tab: SearchTab = .search
    @State private var queryText = ""
    @State private var topK = 6
    @State private var chunks: [VaultChunk] = []
    @State private var ragAnswer: String?
    @State private var ragSources: [String] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var selectedChunk: VaultChunk?
#if os(iOS)
    /// On iPhone, `NavigationSplitView` otherwise opens the sidebar first, so users only see sessions with no path to Search/Ask.
    @State private var preferredCompactColumn = NavigationSplitViewColumn.detail
#endif

#if os(iOS)
    @State private var exportSharePayload: JSONSessionExport?
    @State private var showExportShareSheet = false
#endif
#if !os(macOS)
    @State private var showSettings = false
    @State private var settingsImportMarkdownFolder = false
    @State private var settingsImportMarkdownFiles = false
    /// Document picker may not present while Settings is showing; dismiss sheet first, then trigger importer on next tick.
    @State private var pendingMarkdownFolderImportAfterSettingsDismiss = false
    @State private var pendingMarkdownFilesImportAfterSettingsDismiss = false
#endif
    @State private var showImportPanel = false
    @State private var importAlertMessage: String?

    @FocusState private var queryFieldFocused: Bool

    enum SearchTab: String, CaseIterable {
        case search = "Search"
        case ask = "Ask"
    }

    var body: some View {
        Group {
            #if os(iOS)
            NavigationSplitView(preferredCompactColumn: $preferredCompactColumn) {
                sessionSidebar
            } detail: {
                mainDetail
            }
            #else
            NavigationSplitView {
                sessionSidebar
            } detail: {
                mainDetail
            }
            #endif
        }
        .sheet(item: $selectedChunk) { chunk in
            chunkDetailSheet(chunk)
        }
#if os(iOS)
        .sheet(isPresented: $showExportShareSheet) {
            NavigationStack {
                VStack(spacing: 16) {
                    Text("Export sessions")
                        .font(.headline)
                    if let payload = exportSharePayload {
                        ShareLink(
                            item: payload,
                            preview: SharePreview("Vault-Sessions.json", icon: Image(systemName: "doc.text"))
                        ) {
                            Label("Share / Save JSON", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    Text("Use Share to save to Files, AirDrop, or another app.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding()
                .navigationTitle("Save sessions")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") {
                            showExportShareSheet = false
                            exportSharePayload = nil
                        }
                    }
                }
            }
            .presentationDetents([.medium])
        }
#endif
        .fileImporter(
            isPresented: $showImportPanel,
            allowedContentTypes: [.json]
        ) { result in
            importCompletion(result)
        }
        .alert("Sessions", isPresented: importAlertBinding) {
            Button("OK", role: .cancel) { importAlertMessage = nil }
        } message: {
            Text(importAlertMessage ?? "")
        }
#if !os(macOS)
        .fileImporter(
            isPresented: $settingsImportMarkdownFolder,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            settingsMarkdownFolderImportCompletion(result)
        }
        .fileImporter(
            isPresented: $settingsImportMarkdownFiles,
            allowedContentTypes: [.plainText, UTType(filenameExtension: "md") ?? .plainText],
            allowsMultipleSelection: true
        ) { result in
            settingsMarkdownFilesImportCompletion(result)
        }
        .onChange(of: showSettings) { _, presented in
            guard !presented else { return }
            if pendingMarkdownFolderImportAfterSettingsDismiss {
                pendingMarkdownFolderImportAfterSettingsDismiss = false
                DispatchQueue.main.async {
                    settingsImportMarkdownFolder = true
                }
            } else if pendingMarkdownFilesImportAfterSettingsDismiss {
                pendingMarkdownFilesImportAfterSettingsDismiss = false
                DispatchQueue.main.async {
                    settingsImportMarkdownFiles = true
                }
            }
        }
#endif
    }

    private var importAlertBinding: Binding<Bool> {
        Binding(
            get: { importAlertMessage != nil },
            set: { if !$0 { importAlertMessage = nil } }
        )
    }

    private func importCompletion(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            do {
                let accessing = url.startAccessingSecurityScopedResource()
                defer {
                    if accessing { url.stopAccessingSecurityScopedResource() }
                }
                let data = try Data(contentsOf: url)
                try sessionManager.importArchiveData(data)
                importAlertMessage = "Sessions loaded successfully."
            } catch {
                importAlertMessage = error.localizedDescription
            }
        case .failure(let error):
            importAlertMessage = error.localizedDescription
        }
    }

#if !os(macOS)
    private func settingsMarkdownFolderImportCompletion(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            do {
                try onDeviceVault.importMarkdownTree(from: url)
            } catch {
                onDeviceVault.lastMessage = error.localizedDescription
            }
        case .failure(let error):
            onDeviceVault.lastMessage = error.localizedDescription
        }
    }

    private func settingsMarkdownFilesImportCompletion(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            do {
                try onDeviceVault.importMarkdownFiles(urls: urls)
            } catch {
                onDeviceVault.lastMessage = error.localizedDescription
            }
        case .failure(let error):
            onDeviceVault.lastMessage = error.localizedDescription
        }
    }
#endif

    // MARK: - Sidebar

    private var sessionSidebar: some View {
        VStack(alignment: .leading, spacing: 12) {
            SessionManagerView(
                currentSession: sessionManager.currentSession,
                allSessions: sessionManager.sessions,
                onSessionChange: { sessionManager.selectSession($0) },
                onNewSession: { sessionManager.newSession() },
                onDeleteSession: { sessionManager.deleteSession(id: $0) },
                onRenameSession: { id, name in sessionManager.renameSession(id: id, newName: name) }
            )

            HStack(spacing: 8) {
                Button(action: prepareExport) {
                    Label("Save sessions…", systemImage: "square.and.arrow.down")
                }
                .help("Export all sessions to a JSON file for backup.")

                Button { showImportPanel = true } label: {
                    Label("Load sessions…", systemImage: "square.and.arrow.up")
                }
                .help("Replace sessions from a previously exported JSON file.")
            }
            .labelStyle(.iconOnly)
#if os(macOS)
            .buttonStyle(.bordered)
#endif

            Text("Recent")
                .font(.caption)
                .foregroundStyle(.secondary)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    ForEach(sessionManager.currentSession.queryHistory) { item in
                        QueryHistoryButton(item: item, isSelected: false) {
                            queryText = item.query
                        }
                    }
                }
            }
        }
        .padding()
#if os(macOS)
        .navigationTitle("")
        .toolbar {
            ToolbarItem(placement: .principal) {
                HStack(spacing: 8) {
                    appToolbarIcon
                    Text("Sessions")
                        .font(.headline)
                }
            }
        }
#else
        .navigationTitle("Sessions")
        .navigationBarTitleDisplayMode(.inline)
#if os(iOS)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    preferredCompactColumn = .detail
                } label: {
                    Text("Search & Ask")
                }
            }
        }
#endif
#endif
    }

    // MARK: - Detail

    private var mainDetail: some View {
        VStack(spacing: 0) {
            Picker("", selection: $tab) {
                ForEach(SearchTab.allCases, id: \.self) { t in
                    Text(t.rawValue).tag(t)
                }
            }
            .pickerStyle(.segmented)
            .padding()

            queryInputRow

            Group {
                if onDeviceVault.isOnDeviceMode {
                    Text("On-device demo: keyword search over imported markdown — not cloud embeddings or a real LLM.")
                } else {
                    Text("Return runs the query · Shift-Return new line")
                }
            }
            .font(.caption2)
            .foregroundStyle(.tertiary)
            .padding(.horizontal)
            .padding(.top, 2)

            if let err = errorMessage {
                Text(err)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(.horizontal)
            }

            Divider()

            Group {
                if tab == .search {
                    searchResults
                } else {
                    askResults
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
#if os(macOS)
        .navigationTitle("")
        .toolbar {
            ToolbarItem(placement: .principal) {
                HStack(spacing: 10) {
                    appToolbarIcon
                    Text("417 Vault")
                        .font(.headline)
                }
            }
        }
#else
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
#if os(iOS)
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    preferredCompactColumn = .sidebar
                } label: {
                    Label("Sessions", systemImage: "sidebar.left")
                }
                .accessibilityLabel("Sessions")
            }
#endif
            ToolbarItem(placement: .principal) {
                HStack(spacing: 8) {
                    appToolbarIcon
                    Text("417 Vault")
                        .font(.headline)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { showSettings = true } label: {
                    Image(systemName: "gearshape")
                }
            }
        }
        .sheet(isPresented: $showSettings) {
            NavigationStack {
                SettingsView(
                    onRequestImportFolder: {
                        pendingMarkdownFolderImportAfterSettingsDismiss = true
                        showSettings = false
                    },
                    onRequestImportFiles: {
                        pendingMarkdownFilesImportAfterSettingsDismiss = true
                        showSettings = false
                    }
                )
                    .environmentObject(apiClient)
                    .environmentObject(onDeviceVault)
                    .navigationTitle("Settings")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { showSettings = false }
                        }
                    }
            }
        }
#endif
    }

    /// App icon in the navigation/toolbar (window title area on Mac, nav bar on iOS).
    @ViewBuilder
    private var appToolbarIcon: some View {
        #if os(macOS)
        if let icon = NSApplication.shared.applicationIconImage {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: 24, height: 24)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
        #else
        Image("AppLogo")
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: 26, height: 26)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        #endif
    }

    private var queryInputRow: some View {
        HStack(alignment: .top, spacing: 8) {
            ZStack(alignment: .topLeading) {
                if queryText.isEmpty {
                    Text(tab == .search ? "Search lore…" : "Ask a question…")
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 10)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $queryText)
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .focused($queryFieldFocused)
                    .frame(minHeight: 72, maxHeight: 140)
                    .padding(4)
                    .background(Color.vaultControlBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.secondary.opacity(0.35), lineWidth: 1)
                    )
                    .onKeyPress(.return, phases: .down) { keyPress in
                        if keyPress.modifiers.contains(.shift) {
                            return .ignored
                        }
                        runAction()
                        return .handled
                    }
            }

            Button(action: runAction) {
                if isLoading {
                    ProgressView()
                } else {
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.title2)
                }
            }
            .disabled(queryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isLoading)
            .help("Run search or ask (Return). Shift-Return adds a line.")
        }
        .padding(.horizontal)
    }

    @ViewBuilder
    private func chunkDetailSheet(_ chunk: VaultChunk) -> some View {
        NavigationStack {
            ScrollView {
                Text(chunk.content)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding()
            }
            .navigationTitle(chunk.metadata?.file_name ?? "Chunk")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { selectedChunk = nil }
                }
            }
        }
#if os(macOS)
        .frame(minWidth: 500, minHeight: 400)
#endif
    }

    private func prepareExport() {
        do {
            let data = try sessionManager.exportArchiveData()
#if os(macOS)
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.json]
            panel.nameFieldStringValue = "Vault-Sessions.json"
            panel.canCreateDirectories = true
            panel.begin { response in
                guard response == .OK, let url = panel.url else { return }
                do {
                    try data.write(to: url, options: .atomic)
                    importAlertMessage = "Saved to \(url.lastPathComponent)."
                } catch {
                    importAlertMessage = error.localizedDescription
                }
            }
#else
            exportSharePayload = JSONSessionExport(data: data)
            showExportShareSheet = true
#endif
        } catch {
            importAlertMessage = error.localizedDescription
        }
    }

    @ViewBuilder
    private var searchResults: some View {
        if chunks.isEmpty && !isLoading {
            ContentUnavailableView("No results", systemImage: "magnifyingglass", description: Text("Run a search to see matching chunks."))
        } else {
            List(chunks) { chunk in
                VStack(alignment: .leading, spacing: 6) {
                    Text(chunk.metadata?.file_name ?? chunk.id)
                        .font(.headline)
                        .lineLimit(1)
                    Text(chunk.content)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(8)
                        .textSelection(.enabled)
                    if let s = chunk.score {
                        Text(String(format: "Score: %.3f", s))
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
                .padding(.vertical, 4)
                .contentShape(Rectangle())
                .onTapGesture { selectedChunk = chunk }
            }
        }
    }

    @ViewBuilder
    private var askResults: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let answer = ragAnswer {
                    Text(answer)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                if !ragSources.isEmpty {
                    Text("Sources")
                        .font(.headline)
                    ForEach(ragSources, id: \.self) { s in
                        Text(s)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
            }
            .padding()
        }
    }

    private func runAction() {
        let q = queryText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        errorMessage = nil
        isLoading = true
        sessionManager.recordQuery(q)

        if onDeviceVault.isOnDeviceMode {
            if tab == .search {
                let res = onDeviceVault.search(query: q, topK: topK)
                chunks = res.chunks
                ragAnswer = nil
                ragSources = []
            } else {
                let res = onDeviceVault.extractiveAsk(query: q, topK: topK)
                ragAnswer = res.response
                ragSources = res.sources
                chunks = []
            }
            isLoading = false
            return
        }

        Task {
            do {
                if tab == .search {
                    let res = try await apiClient.search(query: q, topK: topK)
                    chunks = res.chunks
                    ragAnswer = nil
                    ragSources = []
                } else {
                    let res = try await apiClient.ragQuery(query: q, topK: topK)
                    ragAnswer = res.response
                    ragSources = res.sources
                    chunks = []
                }
            } catch {
                errorMessage = error.localizedDescription
            }
            isLoading = false
        }
    }
}

#Preview {
    SearchView()
        .environmentObject(APIClient())
        .environmentObject(SessionManager())
        .environmentObject(OnDeviceVaultStore())
}
