import SwiftUI

struct StatsRootView: View {
    @ObservedObject private var environment: AppEnvironment
    private let byteFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter
    }()

    init(environment: AppEnvironment) {
        _environment = ObservedObject(wrappedValue: environment)
    }

    var body: some View {
        NavigationView {
            List {
                Section(String(localized: "stats_lifetime_section")) {
                    HStack {
                        Text(String(localized: "stats_lifetime_deleted"))
                        Spacer()
                        Text("\(environment.stats.lifetimeDeletedCount)")
                            .font(.title3.bold())
                    }
                    HStack {
                        Text(String(localized: "stats_storage_saved"))
                        Spacer()
                        Text(byteFormatter.string(fromByteCount: environment.stats.lifetimeReclaimedBytes))
                            .font(.title3.bold())
                    }
                }

                Section(String(localized: "stats_upcoming_features")) {
                    Label(String(localized: "stats_todo_chart"), systemImage: "chart.bar")
                    Label(String(localized: "stats_todo_duplicates"), systemImage: "square.stack.3d.up")
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .navigationTitle(String(localized: "stats_title"))
        }
    }
}
