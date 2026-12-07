import Foundation
import Testing
@testable import VNCBar

@MainActor
struct ReorderTests {
    let file = FileManager.default.temporaryDirectory
        .appendingPathComponent("vncbar-tests-\(UUID().uuidString)/servers.json")

    private func store(_ names: [String]) throws -> ServerStore {
        let store = ServerStore(fileURL: file, passwordIDs: [], demoInfo: [:])
        for (i, name) in names.enumerated() {
            try store.save(Server(name: name, host: "203.0.113.\(10 + i)", username: "alex"), password: nil)
        }
        return store
    }

    @Test func moveIsSavedAndSurvivesReload() throws {
        let store = try store(["A", "B", "C", "D"])
        try store.move(fromOffsets: [3], toOffset: 0)          // D to the top
        #expect(store.servers.map(\.name) == ["D", "A", "B", "C"])
        try store.move(fromOffsets: [0], toOffset: 2)          // D one down (destination counts before removal)
        #expect(store.servers.map(\.name) == ["A", "D", "B", "C"])
        let reopened = ServerStore(fileURL: file, passwordIDs: [], demoInfo: [:])
        #expect(reopened.servers.map(\.name) == ["A", "D", "B", "C"])
    }
}
