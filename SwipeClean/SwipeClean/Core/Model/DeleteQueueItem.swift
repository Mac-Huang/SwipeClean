import Foundation

struct DeleteQueueItem: Identifiable, Codable, Hashable {
    let id: String
    let addedAt: Date

    init(id: String, addedAt: Date = Date()) {
        self.id = id
        self.addedAt = addedAt
    }
}
