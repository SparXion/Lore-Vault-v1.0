//
//  LLMResponse.swift
//  Project 417 Vault
//
//  Created by John Violette on 1/25/26.
//

import Foundation

struct LLMQueryRequest: Codable {
    let query: String
    let context: [String]?
    let maxTokens: Int?
    let temperature: Double?
    
    enum CodingKeys: String, CodingKey {
        case query
        case context
        case maxTokens = "max_tokens"
        case temperature
    }
}

struct LLMResponse: Codable {
    let response: String
    let sources: [String]?
    let tokensUsed: Int?
    let model: String?
    
    enum CodingKeys: String, CodingKey {
        case response
        case sources
        case tokensUsed = "tokens_used"
        case model
    }
}
