import os.log

enum AppLogger {
    static let core = Logger(subsystem: "com.sw-clean.app", category: "core")
    static let photokit = Logger(subsystem: "com.sw-clean.app", category: "PhotoKit")
}
