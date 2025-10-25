import Foundation
#if DEBUG
import OSLog
#endif

actor DeleteQueueStore {
    private var items: [String: DeleteQueueItem] = [:]
    private let fileURL: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private let fileManager: FileManager
#if DEBUG
    private let logger = Logger(subsystem: "ai.xuming.swpi", category: "DeleteQueue")
#endif

    init(fileManager: FileManager = .default, directory: URL? = nil) {
        self.fileManager = fileManager
        let baseDirectory: URL
        if let directory {
            baseDirectory = directory
        } else {
            baseDirectory = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? fileManager.temporaryDirectory
        }
        if !fileManager.fileExists(atPath: baseDirectory.path) {
            try? fileManager.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        }
        self.fileURL = baseDirectory.appendingPathComponent("delete-queue.json")
        Task { await loadFromDiskIfNeeded() }
    }

    func enqueue(id: String) async {
        guard items[id] == nil else { return }
        items[id] = DeleteQueueItem(id: id)
        await persist()
    }

    func toggle(id: String) async -> Bool {
        if items[id] != nil {
            items[id] = nil
            await persist()
            return false
        } else {
            items[id] = DeleteQueueItem(id: id)
            await persist()
            return true
        }
    }

    func remove(id: String) async {
        guard items[id] != nil else { return }
        items[id] = nil
        await persist()
    }

    func remove(ids: [String]) async {
        var changed = false
        for id in ids where items[id] != nil {
            items[id] = nil
            changed = true
        }
        if changed {
            await persist()
        }
    }

    func contains(id: String) -> Bool {
        items[id] != nil
    }

    func snapshot() -> [DeleteQueueItem] {
        items.values.sorted { $0.addedAt < $1.addedAt }
    }

    func clear() async {
        items.removeAll()
        await persist()
    }

    func replace(with identifiers: [String]) async {
        let newItems = identifiers.reduce(into: [String: DeleteQueueItem]()) { partialResult, identifier in
            partialResult[identifier] = DeleteQueueItem(id: identifier)
        }
        items = newItems
        await persist()
    }

    func reset() async {
        items.removeAll()
        try? fileManager.removeItem(at: fileURL)
    }

    private func loadFromDiskIfNeeded() async {
        guard fileManager.fileExists(atPath: fileURL.path) else { return }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoded = try decoder.decode([DeleteQueueItem].self, from: data)
            items = decoded.reduce(into: [:]) { dictionary, item in
                dictionary[item.id] = item
            }
        } catch {
            items = [:]
#if DEBUG
            logger.error("Failed to load delete queue from disk: \(error.localizedDescription, privacy: .public)")
#endif
        }
    }

    private func persist() async {
        do {
            let data = try encoder.encode(items.values.sorted { $0.addedAt < $1.addedAt })
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            // TODO: Route to diagnostics logger.
#if DEBUG
            logger.error("Failed to persist delete queue: \(error.localizedDescription, privacy: .public)")
#endif
        }
    }
}
