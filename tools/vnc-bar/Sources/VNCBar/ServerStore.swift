import Foundation
import Observation

/// The server list in `~/Library/Application Support/VNCBar/servers.json`, plus which servers
/// have a password in the Keychain. Passwords are never written to the file.
@MainActor
@Observable
final class ServerStore {
    private(set) var servers: [Server] = []
    private(set) var withPassword: Set<UUID> = []
    private(set) var loadError: String?
    let fileURL: URL

    private struct File: Codable {
        var version = 1
        var servers: [Server]
    }

    static var defaultURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VNCBar/servers.json")
    }

    /// Server info (Apple account, phone, notes) lives in `info.json` next to the server list, not in
    /// `servers.json`: tools that read the server list (the remote-mac skill) never see it.
    private var infos: [UUID: ServerInfo] = [:]
    private let infoURL: URL
    private let persistInfo: Bool

    /// `passwordIDs` replaces the Keychain lookup and `demoInfo` the info file (synthetic screenshots, tests).
    init(fileURL: URL = ServerStore.defaultURL, passwordIDs: Set<UUID>? = nil, demoInfo: [UUID: ServerInfo]? = nil) {
        self.fileURL = fileURL
        infoURL = fileURL.deletingLastPathComponent().appendingPathComponent("info.json")
        persistInfo = demoInfo == nil
        infos = demoInfo ?? [:]
        load(passwordIDs: passwordIDs)
    }

    func load(passwordIDs: Set<UUID>? = nil) {
        withPassword = passwordIDs ?? Keychain.idsWithPassword()
        if persistInfo { loadInfo() }
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            servers = try JSONDecoder().decode(File.self, from: Data(contentsOf: fileURL)).servers
        } catch {
            loadError = "Could not read \(fileURL.path): \(error.localizedDescription)"
        }
    }

    func server(named name: String) -> Server? {
        servers.first { $0.name.compare(name, options: .caseInsensitive) == .orderedSame }
    }

    /// Nil if the server can be saved; otherwise what is wrong with it.
    func problem(with server: Server) -> String? {
        if server.name.trimmingCharacters(in: .whitespaces).isEmpty { return "Name is required." }
        if let other = self.server(named: server.name), other.id != server.id { return "Another server has this name." }
        if ParsedAddress.parse(server.host).map({ $0.host == server.host && $0.port == nil }) != true {
            return "Host must be a name or an IP address, without a port."
        }
        if !(1...65535).contains(server.port) { return "Port must be between 1 and 65535." }
        if server.username.isEmpty { return "Username is required." }
        return nil
    }

    /// Adds or updates a server. `password` nil keeps the stored one.
    func save(_ server: Server, password: String?) throws {
        if let problem = problem(with: server) { throw StoreError(message: problem) }
        if let password, !password.isEmpty {
            try Keychain.setPassword(password, for: server.id, label: "VNCBar: \(server.name)")
            withPassword.insert(server.id)
        }
        var updated = servers
        if let index = updated.firstIndex(where: { $0.id == server.id }) {
            updated[index] = server
        } else {
            updated.append(server)
        }
        try write(updated)
        servers = updated
    }

    /// Reorders the list (the popover shows servers in this order).
    func move(fromOffsets source: IndexSet, toOffset destination: Int) throws {
        var updated = servers
        updated.move(fromOffsets: source, toOffset: destination)
        guard updated != servers else { return }
        try write(updated)
        servers = updated
    }

    /// Remembers the title of the Screen Sharing window that `id` opened (or clears it with nil).
    func setWindowTitle(_ title: String?, for id: UUID) throws {
        guard let index = servers.firstIndex(where: { $0.id == id }), servers[index].windowTitle != title else { return }
        var updated = servers
        updated[index].windowTitle = title
        try write(updated)
        servers = updated
    }

    /// The server whose Screen Sharing window has this title: learned title, then host, then name.
    /// Nil unless exactly one server matches at the first rule that matches any.
    func server(forWindowTitle title: String) -> Server? {
        let rules: [(Server) -> Bool] = [
            { $0.windowTitle == title },
            { title.contains($0.host) },
            { title.localizedCaseInsensitiveContains($0.name) },
        ]
        for rule in rules {
            let hits = servers.filter(rule)
            if !hits.isEmpty { return hits.count == 1 ? hits[0] : nil }
        }
        return nil
    }

    func delete(_ server: Server) throws {
        let updated = servers.filter { $0.id != server.id }
        try write(updated)
        servers = updated
        Keychain.deletePassword(for: server.id)
        withPassword.remove(server.id)
        if infos[server.id] != nil { try saveInfo(ServerInfo(), for: server) }
    }

    var withInfo: Set<UUID> { Set(infos.filter { !$0.value.isEmpty }.keys) }

    func info(for id: UUID) -> ServerInfo { infos[id] ?? ServerInfo() }

    /// Saves the info; empty info removes the entry.
    func saveInfo(_ info: ServerInfo, for server: Server) throws {
        var updated = infos
        updated[server.id] = info.isEmpty ? nil : info
        if persistInfo { try writeInfo(updated) }
        infos = updated
    }

    private func loadInfo() {
        if let data = try? Data(contentsOf: infoURL) {
            if let byID = try? JSONDecoder().decode([String: ServerInfo].self, from: data) {
                infos = Dictionary(uniqueKeysWithValues: byID.compactMap { key, info in UUID(uuidString: key).map { ($0, info) } })
            } else {
                // The first version wrote [UUID: ServerInfo], which JSONEncoder encodes as [key, value, ...].
                infos = (try? JSONDecoder().decode([UUID: ServerInfo].self, from: data)) ?? [:]
            }
        }
        // Earlier versions kept info in the Keychain: move it to the file once (real data file only,
        // so a test store never takes the user's items).
        guard fileURL == ServerStore.defaultURL else { return }
        let legacy = Keychain.ids(service: Keychain.infoService)
        guard !legacy.isEmpty else { return }
        var updated = infos
        for id in legacy where updated[id] == nil {
            if let data = Keychain.data(for: id, service: Keychain.infoService),
               let info = try? JSONDecoder().decode(ServerInfo.self, from: data) {
                updated[id] = info
            }
        }
        if (try? writeInfo(updated)) != nil {
            infos = updated
            legacy.forEach { Keychain.delete($0, service: Keychain.infoService) }
        }
    }

    private func writeInfo(_ infos: [UUID: ServerInfo]) throws {
        try FileManager.default.createDirectory(at: infoURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let byID = Dictionary(uniqueKeysWithValues: infos.map { ($0.key.uuidString, $0.value) })
        try encoder.encode(byID).write(to: infoURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: infoURL.path)
    }

    private func write(_ servers: [Server]) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(File(servers: servers)).write(to: fileURL, options: .atomic)
    }
}

struct StoreError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
