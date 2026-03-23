//
//  SessionManager.swift
//  Project 417 Vault
//

import Combine
import Foundation
import SwiftUI

@MainActor
final class SessionManager: ObservableObject {
    private let storageKey = "vault.sessions.v1"
    private let currentIdKey = "vault.currentSessionId"

    @Published var sessions: [Session] = []
    @Published var currentSessionId: String?

    var currentSession: Session {
        if let id = currentSessionId, let s = sessions.first(where: { $0.id == id }) {
            return s
        }
        let first = sessions.first ?? Session.new()
        if sessions.isEmpty {
            sessions = [first]
        }
        currentSessionId = first.id
        return first
    }

    init() {
        load()
        if sessions.isEmpty {
            let s = Session.new()
            sessions = [s]
            currentSessionId = s.id
            save()
        }
    }

    func selectSession(_ session: Session) {
        currentSessionId = session.id
        save()
    }

    func newSession() {
        let s = Session.new(name: "Session \(sessions.count + 1)")
        sessions.insert(s, at: 0)
        currentSessionId = s.id
        save()
    }

    func deleteSession(id: String) {
        sessions.removeAll { $0.id == id }
        if currentSessionId == id {
            currentSessionId = sessions.first?.id
        }
        if sessions.isEmpty {
            let s = Session.new()
            sessions = [s]
            currentSessionId = s.id
        }
        save()
    }

    func renameSession(id: String, newName: String) {
        guard let i = sessions.firstIndex(where: { $0.id == id }) else { return }
        sessions[i].name = newName
        sessions[i].updatedAt = Date()
        save()
    }

    func recordQuery(_ query: String) {
        guard let i = sessions.firstIndex(where: { $0.id == currentSession.id }) else { return }
        let item = QueryHistoryItem(query: query)
        sessions[i].queryHistory.insert(item, at: 0)
        if sessions[i].queryHistory.count > 100 {
            sessions[i].queryHistory = Array(sessions[i].queryHistory.prefix(100))
        }
        sessions[i].queryCount += 1
        sessions[i].updatedAt = Date()
        save()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([Session].self, from: data)
        else { return }
        sessions = decoded
        currentSessionId = UserDefaults.standard.string(forKey: currentIdKey)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(sessions) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
        if let id = currentSessionId {
            UserDefaults.standard.set(id, forKey: currentIdKey)
        }
    }

    // MARK: - Export / Import (backup & restore)

    /// Encodes all sessions + current selection for a `.json` file.
    func exportArchiveData() throws -> Data {
        let archive = SessionArchive(sessions: sessions, currentSessionId: currentSessionId)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        return try enc.encode(archive)
    }

    /// Replaces in-memory state from an exported file. Persists to UserDefaults.
    func importArchiveData(_ data: Data) throws {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let archive = try dec.decode(SessionArchive.self, from: data)
        guard !archive.sessions.isEmpty else {
            throw SessionImportError.emptyArchive
        }
        sessions = archive.sessions
        currentSessionId = archive.currentSessionId
        if currentSessionId == nil || sessions.first(where: { $0.id == currentSessionId }) == nil {
            currentSessionId = sessions.first?.id
        }
        save()
    }
}

enum SessionImportError: LocalizedError {
    case emptyArchive

    var errorDescription: String? {
        switch self {
        case .emptyArchive:
            return "The file contains no sessions."
        }
    }
}
