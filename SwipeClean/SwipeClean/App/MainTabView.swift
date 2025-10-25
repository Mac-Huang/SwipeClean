import SwiftUI

struct MainTabView: View {
    @EnvironmentObject private var environment: AppEnvironment

    var body: some View {
        TabView {
            SwipeDeckRootView(environment: environment)
                .tabItem {
                    Label(String(localized: "tab_clean"), systemImage: "wand.and.stars")
                }

            TrashReviewRootView(environment: environment)
                .tabItem {
                    Label(String(localized: "tab_trash_review"), systemImage: "trash")
                }

            StatsRootView(environment: environment)
                .tabItem {
                    Label(String(localized: "tab_stats"), systemImage: "chart.bar.xaxis")
                }

            SettingsRootView(environment: environment)
                .tabItem {
                    Label(String(localized: "tab_settings"), systemImage: "gearshape")
                }
        }
        .task {
            if environment.availableMonths.isEmpty {
                await environment.refreshMonths()
            }
        }
    }
}
