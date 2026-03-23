//
//  QueryHistoryButton.swift
//  Project 417 Vault
//
//  Created by John Violette on 1/25/26.
//

import SwiftUI

struct QueryHistoryButton: View {
    let item: QueryHistoryItem
    let isSelected: Bool
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.query)
                    .font(.caption)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .foregroundColor(isSelected ? .blue : .primary)
                
                Text(formatTime(item.timestamp))
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .frame(width: 150, alignment: .leading)
            .padding(8)
            .background(isSelected ? Color.blue.opacity(0.1) : Color.vaultControlBackground)
            .cornerRadius(6)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isSelected ? Color.blue : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
    
    private func formatTime(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}
