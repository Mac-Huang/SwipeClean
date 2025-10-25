import Foundation

public protocol NowProvider {
    var now: Date { get }
}

public struct SystemNow: NowProvider {
    public static let shared = SystemNow()

    private init() { }

    public var now: Date {
        Date()
    }
}

public struct FixedNow: NowProvider {
    public let now: Date

    public init(now: Date) {
        self.now = now
    }
}
