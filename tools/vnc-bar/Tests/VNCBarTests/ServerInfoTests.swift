import Foundation
import Testing
@testable import VNCBar

@MainActor
struct ServerInfoTests {
    let file = FileManager.default.temporaryDirectory
        .appendingPathComponent("vncbar-tests-\(UUID().uuidString)/servers.json")

    @Test func infoIsSavedApartFromTheServerFile() throws {
        let store = ServerStore(fileURL: file, passwordIDs: [])
        let server = Server(name: "Build 1", host: "203.0.113.10", username: "alex")
        try store.save(server, password: nil)
        let info = ServerInfo(appleAccount: "a@example.com", applePassword: "secret-value", phone: "+1 555 0100", notes: "n")
        try store.saveInfo(info, for: server)

        #expect(store.info(for: server.id) == info)
        #expect(store.withInfo == [server.id])
        let json = try String(contentsOf: file, encoding: .utf8)
        #expect(!json.contains("secret-value"))
        #expect(!json.contains("a@example.com"))

        let reopened = ServerStore(fileURL: file, passwordIDs: [])
        #expect(reopened.info(for: server.id) == info)
        let infoFile = file.deletingLastPathComponent().appendingPathComponent("info.json").path
        let mode = try FileManager.default.attributesOfItem(atPath: infoFile)[.posixPermissions] as? Int
        #expect(mode == 0o600)
    }

    @Test func emptyInfoIsRemoved() throws {
        let store = ServerStore(fileURL: file, passwordIDs: [], demoInfo: [:])
        let server = Server(name: "Build 1", host: "203.0.113.10", username: "alex")
        try store.save(server, password: nil)
        try store.saveInfo(ServerInfo(notes: "x"), for: server)
        try store.saveInfo(ServerInfo(), for: server)
        #expect(store.withInfo.isEmpty)
        #expect(store.info(for: server.id).isEmpty)
    }
}
