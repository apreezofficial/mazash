import SwiftUI
import SwiftData

@main
struct MazashApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .scrollDismissesKeyboard(.interactively)
        }
        .modelContainer(for: [IdentifiedVerse.self])
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            ListenView()
                .tabItem {
                    Label("Listen", systemImage: "waveform")
                }

            HistoryView()
                .tabItem {
                    Label("History", systemImage: "clock")
                }

            SavedView()
                .tabItem {
                    Label("Saved", systemImage: "bookmark.fill")
                }

            BrowseView()
                .tabItem {
                    Label("Browse", systemImage: "book.closed")
                }
        }
        .tint(MazashTheme.accent)
    }
}
