//
//  SessionArchive.swift
//  Project 417 Vault
//
//  JSON snapshot for Export / Import sessions (backup & restore).
//

import CoreTransferable
import Foundation
import UniformTypeIdentifiers

struct SessionArchive: Codable {
    static let currentVersion = 1

    var version: Int
    var exportedAt: Date
    var sessions: [Session]
    var currentSessionId: String?

    init(sessions: [Session], currentSessionId: String?) {
        self.version = Self.currentVersion
        self.exportedAt = Date()
        self.sessions = sessions
        self.currentSessionId = currentSessionId
    }
}

/// Used with `ShareLink` on iOS when saving session JSON.
struct JSONSessionExport: Transferable {
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(contentType: .json) { item in
            item.data
        } importing: { data in
            JSONSessionExport(data: data)
        }
    }
}
