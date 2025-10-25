import Foundation

actor UserPreferencesStore {
    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private let preferencesKey = "preferences"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> UserPreferences {
        guard let data = defaults.data(forKey: preferencesKey),
              let preferences = try? decoder.decode(UserPreferences.self, from: data) else {
            return UserPreferences()
        }
        return preferences
    }

    func save(_ preferences: UserPreferences) {
        if let data = try? encoder.encode(preferences) {
            defaults.set(data, forKey: preferencesKey)
        }
    }

    func reset() {
        defaults.removeObject(forKey: preferencesKey)
    }
}

actor UserStatsStore {
    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private let statsKey = "user-stats"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> UserStats {
        guard let data = defaults.data(forKey: statsKey),
              let stats = try? decoder.decode(UserStats.self, from: data) else {
            return UserStats()
        }
        return stats
    }

    func save(_ stats: UserStats) {
        if let data = try? encoder.encode(stats) {
            defaults.set(data, forKey: statsKey)
        }
    }

    func recordDeletion(count: Int, bytes: Int64) async -> UserStats {
        var current = load()
        current.lifetimeDeletedCount += count
        current.lifetimeReclaimedBytes += bytes
        save(current)
        return current
    }

    func reset() {
        defaults.removeObject(forKey: statsKey)
    }
}
