import AppKit
import Foundation

/// `VNCBar --import < servers.tsv`: adds servers in bulk, one per line, tab-separated:
///
///     name <TAB> host[:port][ | extra text] <TAB> username <TAB> password
///
/// Servers are appended after the existing ones; a name that already exists is skipped. Passwords go
/// to the Keychain through the app itself (so its access rules belong to VNCBar), text after `|` in
/// the host column goes to the server's info notes. Reads stdin so passwords never touch a file;
/// prints server names only. Refuses to run while VNCBar is open, since the running app would write
/// its own copy of the list back.
@MainActor
enum Import {
    static func run() -> Int32 {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: Keychain.service)
            .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
        if !running.isEmpty {
            print("VNCBar is running; quit it first.")
            return 1
        }
        let store = ServerStore()
        var added = 0, failed = 0
        while let line = readLine() {
            let fields = line.components(separatedBy: "\t").map { $0.trimmingCharacters(in: .whitespaces) }
            guard fields.count >= 4, !fields[0].isEmpty else {
                if !line.trimmingCharacters(in: .whitespaces).isEmpty { print("skipped a line without 4 columns"); failed += 1 }
                continue
            }
            let name = fields[0]
            let parts = fields[1].split(separator: "|", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard let address = ParsedAddress.parse(parts[0]) else {
                print("skipped \(name): host is not an address"); failed += 1; continue
            }
            if store.server(named: name) != nil {
                print("skipped \(name): already in the list"); continue
            }
            let server = Server(name: name, host: address.host, port: address.port ?? Server.defaultPort, username: fields[2])
            do {
                try store.save(server, password: fields[3].isEmpty ? nil : fields[3])
                if parts.count == 2, !parts[1].isEmpty {
                    try store.saveInfo(ServerInfo(notes: parts[1]), for: server)
                }
                print("added \(name)")
                added += 1
            } catch {
                print("skipped \(name): \(error.localizedDescription)"); failed += 1
            }
        }
        print("\(added) added, \(failed) failed")
        return failed == 0 ? 0 : 1
    }
}
