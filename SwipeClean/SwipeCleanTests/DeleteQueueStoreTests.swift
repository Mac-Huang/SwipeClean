import Foundation
import Testing
@testable import SwipeClean

struct DeleteQueueStoreTests {
    @Test func togglePersistsAcrossSnapshots() async throws {
        let tempDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = DeleteQueueStore(fileManager: .default, directory: tempDirectory)

        let added = await store.toggle(id: "asset1")
        #expect(added == true)
        #expect(await store.contains(id: "asset1"))

        let snapshot = await store.snapshot()
        #expect(snapshot.first?.id == "asset1")

        let removed = await store.toggle(id: "asset1")
        #expect(removed == false)
        #expect(await store.contains(id: "asset1") == false)
    }

    @Test func persistenceWithLargeDataset() async throws {
        let tempDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = DeleteQueueStore(fileManager: .default, directory: tempDirectory)
        for index in 0..<600 {
            _ = await store.toggle(id: "asset-\(index)")
        }
        let snapshot = await store.snapshot()
        #expect(snapshot.count == 600)

        let reloaded = DeleteQueueStore(fileManager: .default, directory: tempDirectory)
        try? await Task.sleep(nanoseconds: 50_000_000)
        let reloadedSnapshot = await reloaded.snapshot()
        #expect(reloadedSnapshot.count == 600)
    }
}
