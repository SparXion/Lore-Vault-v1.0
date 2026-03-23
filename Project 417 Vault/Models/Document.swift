//
//  Document.swift
//  Project 417 Vault
//
//  Created by John Violette on 1/25/26.
//

import Foundation

struct Document: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let content: String
    let filePath: String
    let fileType: String
    let createdAt: Date?
    let updatedAt: Date?
    let metadata: DocumentMetadata?
    let isCanon: Bool?
    
    enum CodingKeys: String, CodingKey {
        case id
        case title
        case content
        case filePath = "file_path"
        case fileType = "file_type"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case metadata
        case isCanon = "is_canon"
    }
}

struct DocumentMetadata: Codable, Hashable {
    let author: String?
    let tags: [String]?
    let source: String?
    let wordCount: Int?
    let language: String?
    
    enum CodingKeys: String, CodingKey {
        case author
        case tags
        case source
        case wordCount = "word_count"
        case language
    }
}
