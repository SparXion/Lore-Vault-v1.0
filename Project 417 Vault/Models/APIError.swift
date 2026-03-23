//
//  APIError.swift
//  Project 417 Vault
//
//  Created by John Violette on 1/25/26.
//

import Foundation

struct APIError: Codable, Error, LocalizedError {
    let message: String
    let code: String?
    let details: [String: String]?
    
    var errorDescription: String? {
        return message
    }
}

enum NetworkError: LocalizedError {
    case invalidURL
    case noData
    case decodingError(Error)
    case serverError(Int, String?)
    case unauthorized
    case networkError(Error)
    
    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid URL"
        case .noData:
            return "No data received"
        case .decodingError(let error):
            return "Decoding error: \(error.localizedDescription)"
        case .serverError(let code, let message):
            return "Server error \(code): \(message ?? "Unknown error")"
        case .unauthorized:
            return "Unauthorized. Please check your credentials."
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        }
    }
}
