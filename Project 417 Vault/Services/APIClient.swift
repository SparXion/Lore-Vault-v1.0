//
//  APIClient.swift
//  Project 417 Vault
//

import Combine
import Foundation

/// Matches FastAPI backend: `/api/search`, `/api/query`.
@MainActor
final class APIClient: ObservableObject {
    @Published var baseURL: String {
        didSet {
            UserDefaults.standard.set(baseURL, forKey: Self.baseURLKey)
        }
    }

    private static let baseURLKey = "vault.apiBaseURL"

    init(baseURL: String? = nil) {
        if let b = baseURL {
            self.baseURL = b.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        } else if let saved = UserDefaults.standard.string(forKey: Self.baseURLKey), !saved.isEmpty {
            self.baseURL = saved.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        } else {
            self.baseURL = "http://127.0.0.1:8000"
        }
    }

    private func url(_ path: String) throws -> URL {
        let root = baseURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let u = URL(string: root + path) else { throw NetworkError.invalidURL }
        return u
    }

    func search(query: String, topK: Int = 6) async throws -> VaultSearchResponse {
        var c = URLComponents(url: try url("/api/search"), resolvingAgainstBaseURL: false)!
        c.queryItems = [
            URLQueryItem(name: "query", value: query),
            URLQueryItem(name: "top_k", value: String(topK))
        ]
        guard let requestURL = c.url else { throw NetworkError.invalidURL }
        var req = URLRequest(url: requestURL)
        req.httpMethod = "GET"
        let (data, response) = try await URLSession.shared.data(for: req)
        try throwIfHTTPError(response, data: data)
        return try JSONDecoder().decode(VaultSearchResponse.self, from: data)
    }

    func ragQuery(query: String, topK: Int = 6) async throws -> VaultQueryResponse {
        var req = URLRequest(url: try url("/api/query"))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body = VaultQueryRequest(query: query, top_k: topK)
        req.httpBody = try JSONEncoder().encode(body)
        let (data, response) = try await URLSession.shared.data(for: req)
        try throwIfHTTPError(response, data: data)
        return try JSONDecoder().decode(VaultQueryResponse.self, from: data)
    }

    private func throwIfHTTPError(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200 ... 299).contains(http.statusCode) else {
            let msg = String(data: data, encoding: .utf8)
            throw NetworkError.serverError(http.statusCode, msg)
        }
    }
}

// MARK: - DTOs (417 Vault API)

struct VaultSearchResponse: Codable {
    let chunks: [VaultChunk]
    let count: Int
}

struct VaultChunk: Codable, Identifiable, Hashable {
    let id: String
    let content: String
    let metadata: ChunkMetadata?
    let score: Double?
    let distance: Double?
}

struct ChunkMetadata: Codable, Hashable {
    let source_file: String?
    let file_path: String?
    let file_name: String?
    let canon_status: String?
    let chunk_index: Int?
    let total_chunks: Int?
    let source_type: String?
}

struct VaultQueryRequest: Codable {
    let query: String
    let top_k: Int?
}

struct VaultQueryResponse: Codable {
    let response: String
    let sources: [String]
    let chunks_used: Int
    let raw_chunks: [VaultChunk]?
    let token_usage: TokenUsage?
    let cost: Double?
}

struct TokenUsage: Codable {
    let prompt_tokens: Int?
    let completion_tokens: Int?
    let total_tokens: Int?
}
