//
//  OnDeviceVaultStore.swift
//  Project 417 Vault
//
//  Demo / POC: search and “Ask” over markdown on device — no FastAPI server.
//

import Combine
import Foundation

private struct LocalChunk {
    let id: String
    let fileName: String
    let content: String
    let chunkIndex: Int
}

@MainActor
final class OnDeviceVaultStore: ObservableObject {
    @Published var isOnDeviceMode: Bool {
        didSet {
            UserDefaults.standard.set(isOnDeviceMode, forKey: Self.modeKey)
        }
    }

    @Published private(set) var indexedChunkCount: Int = 0
    @Published private(set) var importedFileCount: Int = 0
    @Published var lastMessage: String?

    private static let modeKey = "vault.onDeviceMode"
    private static let importedSubdir = "VaultImportedMarkdown"

    private var chunks: [LocalChunk] = []

    init() {
        if UserDefaults.standard.object(forKey: Self.modeKey) != nil {
            isOnDeviceMode = UserDefaults.standard.bool(forKey: Self.modeKey)
        } else {
            #if os(iOS)
            isOnDeviceMode = true
            #else
            isOnDeviceMode = false
            #endif
        }
        rebuildIndex()
    }

    /// Bundled copy so the app works with zero import (demo / first launch).
    private static let bundledDemoMarkdown = """
    # 417 Vault — On-device demo

    This text lives **inside the app**. Turn off “On-device only” in Settings if you want to use your Mac’s Vault API instead.

    ## What you can do here

    - **Search** finds paragraphs whose words overlap your query (offline keyword scoring, not cloud embeddings).
    - **Ask** stitches the best-matching chunks into a single answer — a stand-in for real RAG so you can demo the UI without a server.

    ## Your own notes

    Use **Import markdown** in Settings to copy `.md` files from iCloud (for example your `449` folder) into the app. Everything stays on this device.
    """

    private var importedDirectoryURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent(Self.importedSubdir, isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    func rebuildIndex() {
        var next: [LocalChunk] = []
        next.append(contentsOf: splitIntoChunks(text: Self.bundledDemoMarkdown, logicalFileName: "Demo — On-device.md"))

        let fm = FileManager.default
        let mdFiles = Self.allMarkdownFiles(under: importedDirectoryURL)
        importedFileCount = mdFiles.count
        guard !mdFiles.isEmpty else {
            chunks = next
            indexedChunkCount = next.count
            return
        }
        for url in mdFiles {
            guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) else { continue }
            next.append(contentsOf: splitIntoChunks(text: text, logicalFileName: url.lastPathComponent))
        }

        chunks = next
        indexedChunkCount = next.count
    }

    private static func allMarkdownFiles(under root: URL) -> [URL] {
        var out: [URL] = []
        guard let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) else {
            return []
        }
        for case let u as URL in e {
            guard (try? u.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
            if u.pathExtension.lowercased() == "md" { out.append(u) }
        }
        return out.sorted { $0.path < $1.path }
    }

    /// Split markdown into ~paragraph / section chunks for search.
    private func splitIntoChunks(text: String, logicalFileName: String) -> [LocalChunk] {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        let pieces = normalized.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var result: [LocalChunk] = []
        var buffer = ""
        var partIndex = 0

        func flushBuffer() {
            let t = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty else { return }
            let id = "\(logicalFileName)#\(partIndex)"
            result.append(LocalChunk(id: id, fileName: logicalFileName, content: t, chunkIndex: partIndex))
            partIndex += 1
            buffer = ""
        }

        let maxLen = 1_200
        for piece in pieces {
            if piece.count > maxLen {
                flushBuffer()
                var start = piece.startIndex
                while start < piece.endIndex {
                    let end = piece.index(start, offsetBy: maxLen, limitedBy: piece.endIndex) ?? piece.endIndex
                    let slice = String(piece[start ..< end])
                    let id = "\(logicalFileName)#\(partIndex)"
                    result.append(LocalChunk(id: id, fileName: logicalFileName, content: slice, chunkIndex: partIndex))
                    partIndex += 1
                    start = end
                }
                continue
            }
            if buffer.isEmpty {
                buffer = piece
            } else if buffer.count + piece.count + 2 <= maxLen {
                buffer += "\n\n" + piece
            } else {
                flushBuffer()
                buffer = piece
            }
        }
        flushBuffer()
        return result
    }

    func search(query: String, topK: Int) -> VaultSearchResponse {
        let terms = tokenize(query)
        guard !terms.isEmpty else {
            return VaultSearchResponse(chunks: [], count: 0)
        }

        let scored = chunks.map { chunk -> (LocalChunk, Double) in
            let s = scoreChunk(chunk.content, terms: terms)
            return (chunk, s)
        }
        .filter { $0.1 > 0 }
        .sorted { $0.1 > $1.1 }
        .prefix(max(1, topK))

        let vaultChunks = scored.map { pair in
            toVaultChunk(pair.0, score: pair.1)
        }
        return VaultSearchResponse(chunks: Array(vaultChunks), count: vaultChunks.count)
    }

    /// Extractive “answer”: no LLM — top chunks stitched for UI demo.
    func extractiveAsk(query: String, topK: Int) -> VaultQueryResponse {
        let res = search(query: query, topK: topK)
        guard !res.chunks.isEmpty else {
            return VaultQueryResponse(
                response: "No matching passages in on-device Vault. Try different words or import more markdown in Settings.",
                sources: [],
                chunks_used: 0,
                raw_chunks: nil,
                token_usage: nil,
                cost: nil
            )
        }

        let body = res.chunks.enumerated().map { i, c in
            "(\(i + 1)) \(c.content)"
        }.joined(separator: "\n\n---\n\n")

        let answer = """
        On-device demo (no server / no LLM). Closest passages to your question:

        \(body)
        """

        let sources = Array(Set(res.chunks.compactMap { $0.metadata?.file_name })).sorted()
        return VaultQueryResponse(
            response: answer,
            sources: sources,
            chunks_used: res.chunks.count,
            raw_chunks: res.chunks,
            token_usage: nil,
            cost: nil
        )
    }

    private func tokenize(_ query: String) -> [String] {
        query.lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
            .filter { $0.count > 1 }
    }

    private func scoreChunk(_ content: String, terms: [String]) -> Double {
        let lower = content.lowercased()
        var score = 0.0
        for t in terms {
            var searchRange = lower.startIndex ..< lower.endIndex
            while let r = lower.range(of: t, range: searchRange) {
                score += 1
                searchRange = r.upperBound ..< lower.endIndex
            }
        }
        return score
    }

    private func toVaultChunk(_ local: LocalChunk, score: Double) -> VaultChunk {
        let meta = ChunkMetadata(
            source_file: local.fileName,
            file_path: nil,
            file_name: local.fileName,
            canon_status: "local",
            chunk_index: local.chunkIndex,
            total_chunks: nil,
            source_type: "markdown"
        )
        return VaultChunk(id: local.id, content: local.content, metadata: meta, score: score, distance: nil)
    }

    // MARK: - Import

    /// Copy every `.md` file under the chosen folder into app support (flat names lastPathComponent — collisions overwrite).
    func importMarkdownTree(from root: URL) throws {
        let accessing = root.startAccessingSecurityScopedResource()
        defer {
            if accessing { root.stopAccessingSecurityScopedResource() }
        }

        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) else {
            throw OnDeviceImportError.cannotReadFolder
        }

        let rootPath = root.standardizedFileURL.path
        var copied = 0
        for case let url as URL in enumerator {
            let isFile = (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) ?? false
            guard isFile, url.pathExtension.lowercased() == "md" else { continue }

            let filePath = url.standardizedFileURL.path
            let relative: String
            if filePath.hasPrefix(rootPath), filePath.count > rootPath.count {
                relative = String(filePath.dropFirst(rootPath.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            } else {
                relative = url.lastPathComponent
            }
            let dest = importedDirectoryURL.appendingPathComponent(relative)
            try? FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.copyItem(at: url, to: dest)
            copied += 1
        }

        lastMessage = copied == 0 ? "No .md files found in that folder." : "Imported \(copied) markdown file(s)."
        rebuildIndex()
    }

    /// Copy selected markdown files into app support.
    func importMarkdownFiles(urls: [URL]) throws {
        var copied = 0
        for url in urls {
            let accessing = url.startAccessingSecurityScopedResource()
            defer {
                if accessing { url.stopAccessingSecurityScopedResource() }
            }
            guard url.pathExtension.lowercased() == "md" else { continue }
            let dest = importedDirectoryURL.appendingPathComponent(url.lastPathComponent)
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.copyItem(at: url, to: dest)
            copied += 1
        }
        lastMessage = copied == 0 ? "No markdown files imported." : "Imported \(copied) markdown file(s)."
        rebuildIndex()
    }

    func clearImportedMarkdown() throws {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(at: importedDirectoryURL, includingPropertiesForKeys: nil) else { return }
        for u in urls {
            try? fm.removeItem(at: u)
        }
        lastMessage = "Removed imported files. Demo text remains."
        rebuildIndex()
    }
}

enum OnDeviceImportError: LocalizedError {
    case cannotReadFolder

    var errorDescription: String? {
        switch self {
        case .cannotReadFolder:
            return "Could not read that folder."
        }
    }
}
