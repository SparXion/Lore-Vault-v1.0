//
//  DateExtensions.swift
//  Project 417 Vault
//
//  Created by John Violette on 1/25/26.
//

import Foundation

extension Date {
    func formatted(date: Date.FormatStyle.DateStyle, time: Date.FormatStyle.TimeStyle) -> String {
        let formatter = DateFormatter()
        
        // Map DateStyle to DateFormatter.DateStyle
        switch date {
        case .abbreviated:
            formatter.dateStyle = .short
        case .complete:
            formatter.dateStyle = .full
        case .long:
            formatter.dateStyle = .long
        case .numeric:
            formatter.dateStyle = .medium
        case .omitted:
            formatter.dateStyle = .none
        default:
            formatter.dateStyle = .medium
        }
        
        // Map TimeStyle to DateFormatter.TimeStyle
        switch time {
        case .complete:
            formatter.timeStyle = .full
        case .shortened:
            formatter.timeStyle = .short
        case .standard:
            formatter.timeStyle = .medium
        case .omitted:
            formatter.timeStyle = .none
        default:
            formatter.timeStyle = .none
        }
        
        return formatter.string(from: self)
    }
}
