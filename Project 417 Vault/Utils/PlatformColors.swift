//
//  PlatformColors.swift
//  Project 417 Vault
//

import SwiftUI

#if canImport(AppKit)
import AppKit
#endif
#if canImport(UIKit)
import UIKit
#endif

extension Color {
    /// Control / secondary background for list rows and menus (macOS + iOS).
    static var vaultControlBackground: Color {
        #if os(macOS)
        Color(NSColor.controlBackgroundColor)
        #elseif os(iOS)
        Color(uiColor: .secondarySystemBackground)
        #else
        Color.gray.opacity(0.15)
        #endif
    }
}
