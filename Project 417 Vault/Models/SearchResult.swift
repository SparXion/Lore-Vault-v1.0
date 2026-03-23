//
//  SearchResult.swift
//  Project 417 Vault
//
//  Created by John Violette on 1/25/26.
//

import Foundation

struct SearchResult: Codable, Identifiable, Hashable {
    let id: String
    let document: Document
    let score: Double
    let snippet: String?
    let matchType: MatchType
    
    enum CodingKeys: String, CodingKey {
        case id
        case document
        case score
        case snippet
        case matchType = "match_type"
    }
}

enum MatchType: String, Codable {
    case semantic
    case keyword
    case hybrid
}

struct SearchResponse: Codable {
    let results: [SearchResult]
    let total: Int
    let query: String
    let searchTime: Double?
    
    enum CodingKeys: String, CodingKey {
        case results
        case total
        case query
        case searchTime = "search_time"
    }
}

struct SearchRequest: Codable {
    let query: String
    let limit: Int?
    let offset: Int?
    let searchType: SearchType?
    let filters: SearchFilters?
    
    enum CodingKeys: String, CodingKey {
        case query
        case limit
        case offset
        case searchType = "search_type"
        case filters
    }
}

enum SearchType: String, Codable {
    case semantic
    case keyword
    case hybrid
}

struct SearchFilters: Codable {
    let fileTypes: [String]?
    let tags: [String]?
    let isCanon: Bool?
    let dateRange: DateRange?
    
    enum CodingKeys: String, CodingKey {
        case fileTypes = "file_types"
        case tags
        case isCanon = "is_canon"
        case dateRange = "date_range"
    }
}

struct DateRange: Codable {
    let start: Date?
    let end: Date?
}
