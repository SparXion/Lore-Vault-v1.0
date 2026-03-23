//
//  Project_417_VaultApp.swift
//  Project 417 Vault
//
//  Created by John Violette on 1/25/26.
//

import SwiftUI

@main
struct Project_417_VaultApp: App {
    @StateObject private var apiClient = APIClient()
    @StateObject private var sessionManager = SessionManager()
    @StateObject private var onDeviceVault = OnDeviceVaultStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(apiClient)
                .environmentObject(sessionManager)
                .environmentObject(onDeviceVault)
        }
        .commands {
            CommandGroup(replacing: .newItem) {}
        }

        #if os(macOS)
        Settings {
            SettingsView()
                .environmentObject(apiClient)
                .environmentObject(onDeviceVault)
        }
        #endif
    }
}
