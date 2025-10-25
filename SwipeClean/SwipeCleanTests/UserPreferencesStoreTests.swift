import Foundation
import Testing
@testable import SwipeClean

struct UserPreferencesStoreTests {
    @Test func roundTripPreferences() async throws {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let store = UserPreferencesStore(defaults: defaults)
        var prefs = UserPreferences()
        prefs.includeScreenshots = false
        prefs.autoAdvanceSpeed = .medium
        await store.save(prefs)

        let loaded = await store.load()
        #expect(loaded.includeScreenshots == false)
        #expect(loaded.autoAdvanceSpeed == .medium)
    }

    @Test func statsAccumulate() async throws {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let store = UserStatsStore(defaults: defaults)
        let updated = await store.recordDeletion(count: 3, bytes: 1_024)
        #expect(updated.lifetimeDeletedCount == 3)
        #expect(updated.lifetimeReclaimedBytes == 1_024)
    }
}
