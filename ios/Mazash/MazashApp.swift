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
        .modelContainer(for: [IdentifiedVerse.self, SermonNote.self])
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            ListenView()
                .tabItem {
                    Label("Listen", systemImage: "waveform")
                }

            BibleView()
                .tabItem {
                    Label("Bible", systemImage: "book.fill")
                }

            SermonNotesView()
                .tabItem {
                    Label("Notes", systemImage: "note.text")
                }

            HistoryView()
                .tabItem {
                    Label("History", systemImage: "clock")
                }

            SavedView()
                .tabItem {
                    Label("Saved", systemImage: "bookmark.fill")
                }
        }
        .tint(MazashTheme.accent)
    }
}
