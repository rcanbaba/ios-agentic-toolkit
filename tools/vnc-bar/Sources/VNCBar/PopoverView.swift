import SwiftUI

struct PopoverView: View {
    let store: ServerStore
    let accessibility: Accessibility
    let connect: (Server) -> Void
    let typePassword: (Server) -> Void
    @State private var editing: EditTarget?
    @State private var showingInfo: Server?

    @State private var showingSettings = false
    @State var reordering = false
    @State private var moveError: String?

    enum EditTarget: Equatable {
        case new
        case existing(Server)
    }

    var body: some View {
        Group {
            if let editing {
                ServerEditor(store: store, target: editing) { self.editing = nil }
            } else if let showingInfo {
                ServerInfoView(store: store, server: showingInfo) { self.showingInfo = nil }
            } else if showingSettings {
                SettingsView { showingSettings = false }
            } else {
                list
            }
        }
        .padding()
        .frame(width: 400)
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("VNCBar").font(.headline)
                Spacer()
                if reordering {
                    Button("Done") { reordering = false }
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button { reordering = true } label: { Image(systemName: "arrow.up.arrow.down") }
                        .help("Change the order")
                        .disabled(store.servers.count < 2)
                    Button { showingSettings = true } label: { Image(systemName: "gearshape") }
                        .help("Settings")
                    Button { editing = .new } label: { Image(systemName: "plus") }
                        .help("Add a server")
                }
            }
            if !accessibility.isTrusted {
                HStack {
                    Label("Password and auto-login type into Screen Sharing; that needs the Accessibility permission.", systemImage: "hand.raised")
                        .font(.caption)
                    Spacer()
                    Button("Grant…") { accessibility.request() }
                }
                .padding(8)
                .background(.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 6))
            }
            if let error = store.loadError {
                Text(error).font(.caption).foregroundStyle(.red)
            }
            if let moveError {
                Text(moveError).font(.caption).foregroundStyle(.red)
            }
            if reordering {
                reorderList
            } else if store.servers.isEmpty {
                Text("No servers yet. Add one with +.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 80)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(store.servers) { server in
                            ServerRow(server: server, hasPassword: store.withPassword.contains(server.id),
                                      hasInfo: store.withInfo.contains(server.id),
                                      connect: { connect(server) }, typePassword: { typePassword(server) },
                                      edit: { editing = .existing(server) }, showInfo: { showingInfo = server })
                            if server.id != store.servers.last?.id { Divider() }
                        }
                    }
                    .padding(.trailing, 14)  // a gutter for the scroller, so it never covers the row buttons
                }
                .frame(maxHeight: 420)
                .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
            }
        }
    }
}

extension PopoverView {
    /// Drag a row, or use its arrows; every move is saved at once.
    private var reorderList: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Drag servers, or use the arrows.").font(.caption).foregroundStyle(.secondary)
            List {
                ForEach(Array(store.servers.enumerated()), id: \.element.id) { index, server in
                    HStack(spacing: 8) {
                        Image(systemName: "line.3.horizontal").foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(server.name).fontWeight(.medium).lineLimit(1)
                            Text(server.address).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Button { move(index, by: -1) } label: { Image(systemName: "chevron.up") }
                            .buttonStyle(.borderless)
                            .disabled(index == 0)
                            .help("Move up")
                        Button { move(index, by: 1) } label: { Image(systemName: "chevron.down") }
                            .buttonStyle(.borderless)
                            .disabled(index == store.servers.count - 1)
                            .help("Move down")
                    }
                    .padding(.vertical, 2)
                }
                .onMove { source, destination in apply { try store.move(fromOffsets: source, toOffset: destination) } }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .frame(height: min(CGFloat(store.servers.count) * 44 + 8, 420))
        }
    }

    private func move(_ index: Int, by step: Int) {
        let target = index + step
        guard store.servers.indices.contains(target) else { return }
        // `move(toOffset:)` counts the destination before removal, so moving down needs one more.
        apply { try store.move(fromOffsets: [index], toOffset: step > 0 ? target + 1 : target) }
    }

    private func apply(_ change: () throws -> Void) {
        do {
            try change()
            moveError = nil
        } catch {
            moveError = "Could not save the order: \(error.localizedDescription)"
        }
    }
}

private struct ServerRow: View {
    let server: Server
    let hasPassword: Bool
    let hasInfo: Bool
    let connect: () -> Void
    let typePassword: () -> Void
    let edit: () -> Void
    let showInfo: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(server.name).fontWeight(.medium)
                Text(server.address).font(.caption).foregroundStyle(.secondary)
                if !hasPassword {
                    Label("No password saved", systemImage: "exclamationmark.triangle")
                        .font(.caption2).foregroundStyle(.orange)
                }
            }
            Spacer()
            Button("Connect", action: connect)
            Button("Password", action: typePassword).disabled(!hasPassword)
            Button(action: edit) { Image(systemName: "pencil") }
                .buttonStyle(.borderless)
                .help("Edit")
            Button(action: showInfo) { Image(systemName: hasInfo ? "info.circle.fill" : "info.circle") }
                .buttonStyle(.borderless)
                .help("Info: Apple account, phone, notes")
        }
        .padding(.vertical, 6)
    }
}
