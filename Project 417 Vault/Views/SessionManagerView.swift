//
//  SessionManagerView.swift
//  Project 417 Vault
//
//  Created by John Violette on 1/25/26.
//

import SwiftUI

struct SessionManagerView: View {
    let currentSession: Session
    let allSessions: [Session]
    let onSessionChange: (Session) -> Void
    let onNewSession: () -> Void
    let onDeleteSession: (String) -> Void
    let onRenameSession: (String, String) -> Void
    
    @State private var isOpen = false
    @State private var editingId: String?
    @State private var editName = ""
    
    var body: some View {
        Menu {
            Button(action: onNewSession) {
                Label("New Session", systemImage: "plus")
            }
            
            Divider()
            
            ForEach(allSessions) { session in
                Button(action: {
                    onSessionChange(session)
                    isOpen = false
                }) {
                    HStack {
                        if session.id == currentSession.id {
                            Image(systemName: "checkmark")
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(session.name)
                                .font(.system(size: 13, weight: session.id == currentSession.id ? .semibold : .regular))
                            Text(formatDate(session.updatedAt))
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        Text("\(session.queryCount)")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
            }
            
            Divider()
            
            Menu("Manage") {
                ForEach(allSessions) { session in
                    Menu(session.name) {
                        Button(action: {
                            editingId = session.id
                            editName = session.name
                        }) {
                            Label("Rename", systemImage: "pencil")
                        }
                        
                        Button(role: .destructive, action: {
                            onDeleteSession(session.id)
                        }) {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "clock")
                    .font(.system(size: 12))
                Text(currentSession.name)
                    .font(.system(size: 13))
                    .lineLimit(1)
                    .frame(maxWidth: 150)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.vaultControlBackground)
            .cornerRadius(6)
        }
        .sheet(item: Binding(
            get: { editingId.map { EditSessionWrapper(id: $0) } },
            set: { editingId = $0?.id }
        )) { wrapper in
            EditSessionSheet(
                sessionId: wrapper.id,
                currentName: editName,
                onSave: { newName in
                    onRenameSession(wrapper.id, newName)
                    editingId = nil
                    editName = ""
                },
                onCancel: {
                    editingId = nil
                    editName = ""
                }
            )
        }
    }
    
    private func formatDate(_ date: Date) -> String {
        let now = Date()
        let diff = now.timeIntervalSince(date)
        let days = Int(diff / 86400)
        
        if days == 0 { return "Today" }
        if days == 1 { return "Yesterday" }
        if days < 7 { return "\(days)d ago" }
        return DateFormatter.localizedString(from: date, dateStyle: .short, timeStyle: .none)
    }
}

struct EditSessionWrapper: Identifiable {
    let id: String
}

struct EditSessionSheet: View {
    let sessionId: String
    @State var currentName: String
    let onSave: (String) -> Void
    let onCancel: () -> Void
    @FocusState private var isFocused: Bool
    
    var body: some View {
        VStack(spacing: 20) {
            Text("Rename Session")
                .font(.headline)
            
            TextField("Session name", text: $currentName)
                .textFieldStyle(.roundedBorder)
                .focused($isFocused)
                .onSubmit {
                    if !currentName.trimmingCharacters(in: .whitespaces).isEmpty {
                        onSave(currentName.trimmingCharacters(in: .whitespaces))
                    }
                }
            
            HStack {
                Button("Cancel", role: .cancel) {
                    onCancel()
                }
                
                Button("Save") {
                    if !currentName.trimmingCharacters(in: .whitespaces).isEmpty {
                        onSave(currentName.trimmingCharacters(in: .whitespaces))
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(currentName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding()
        .frame(width: 400)
        .onAppear {
            isFocused = true
        }
    }
}
