//
//  Session.swift
//  Project 417 Vault
//

import Foundation

struct Session: Identifiable, Codable, Hashable {
    let id: String
    var name: String
    var updatedAt: Date
    var queryCount: Int
    var queryHistory: [QueryHistoryItem]

    static func new(name: String = "Session") -> Session {
        Session(
            id: UUID().uuidString,
            name: name,
            updatedAt: Date(),
            queryCount: 0,
            queryHistory: []
        )
    }
}

struct QueryHistoryItem: Identifiable, Codable, Hashable {
    let id: String
    let query: String
    let timestamp: Date

    init(query: String) {
        self.id = UUID().uuidString
        self.query = query
        self.timestamp = Date()
    }
}
