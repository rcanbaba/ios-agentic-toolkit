import AppKit
import SwiftUI

/// Notes for one server (Apple account, its password, phone, free text), each copyable.
/// Stored in `info.json`; see `ServerInfo`.
struct ServerInfoView: View {
    let store: ServerStore
    let server: Server
    let done: () -> Void

    @State private var info: ServerInfo
    @State private var saved: ServerInfo
    @State private var copied: String?
    @State private var error: String?

    init(store: ServerStore, server: Server, done: @escaping () -> Void) {
        self.store = store
        self.server = server
        self.done = done
        let info = store.info(for: server.id)
        _info = State(initialValue: info)
        _saved = State(initialValue: info)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(server.name).font(.headline)
                Spacer()
                Text("Info").foregroundStyle(.secondary)
            }
            Form {
                row("Apple account", value: info.appleAccount) {
                    TextField("Apple account", text: $info.appleAccount, prompt: Text("name@example.com"))
                }
                row("Apple password", value: info.applePassword) {
                    TextField("Apple password", text: $info.applePassword)
                }
                row("Phone", value: info.phone) {
                    TextField("Phone", text: $info.phone, prompt: Text("+1 555 0100"))
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Notes").font(.subheadline)
                    Spacer()
                    copyButton("Notes", value: info.notes)
                }
                TextEditor(text: $info.notes)
                    .font(.body)
                    .frame(height: 110)
                    .scrollContentBackground(.hidden)
                    .padding(4)
                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.primary.opacity(0.15)))
            }
            if let error {
                Text(error).font(.caption).foregroundStyle(.red)
            } else if let copied {
                Text("\(copied) copied").font(.caption).foregroundStyle(.secondary)
            } else {
                Text("Saved on this Mac, not in the server list.").font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button(info == saved ? "Done" : "Cancel", action: done).keyboardShortcut(.cancelAction)
                Button("Save", action: save).keyboardShortcut(.defaultAction).disabled(info == saved)
            }
        }
    }

    private func row<Field: View>(_ label: String, value: String, @ViewBuilder field: () -> Field) -> some View {
        HStack(spacing: 6) {
            field()
            copyButton(label, value: value)
        }
    }

    private func copyButton(_ label: String, value: String) -> some View {
        Button { copy(label, value) } label: { Image(systemName: "doc.on.doc") }
            .buttonStyle(.borderless)
            .disabled(value.isEmpty)
            .help("Copy \(label.lowercased())")
    }

    private func copy(_ label: String, _ value: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        copied = label
    }

    private func save() {
        do {
            try store.saveInfo(info, for: server)
            saved = info
            copied = nil
            error = nil
            done()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
