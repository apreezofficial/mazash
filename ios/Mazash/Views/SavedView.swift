import SwiftUI
import SwiftData

/// Accomplivo GoalsView-inspired 2-column gradient card grid of saved Bible verses.
struct SavedView: View {
    @Query(
        filter: #Predicate<IdentifiedVerse> { $0.isSaved },
        sort: \IdentifiedVerse.identifiedAt,
        order: .reverse
    ) private var saved: [IdentifiedVerse]

    @State private var filter = "All"

    private var filters: [String] {
        ["All"] + Array(Set(saved.map(\.category))).sorted()
    }

    private var shown: [IdentifiedVerse] {
        filter == "All" ? saved : saved.filter { $0.category == filter }
    }

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if !saved.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 18) {
                                ForEach(filters, id: \.self) { category in
                                    Button(category) {
                                        filter = category
                                    }
                                    .font(.headline)
                                    .foregroundStyle(filter == category ? Color.primary : Color.secondary)
                                }
                            }
                        }
                    }

                    if saved.isEmpty {
                        ContentUnavailableView(
                            "Keep what speaks to you",
                            systemImage: "bookmark",
                            description: Text("Save verses after identifying them or while browsing Scripture.")
                        )
                        .padding(.top, 60)
                    } else {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(shown) { item in
                                NavigationLink {
                                    VerseDetailView(item: item)
                                } label: {
                                    SavedVerseCard(item: item)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(20)
            }
            .background(MazashTheme.canvas)
            .navigationTitle("Saved")
        }
    }
}

struct SavedVerseCard: View {
    let item: IdentifiedVerse

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            MazashTheme.gradient(for: item.themeIndex)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(item.category.uppercased())
                        .font(.caption2.weight(.bold))
                        .opacity(0.85)
                    Spacer()
                    Image(systemName: "bookmark.fill")
                        .font(.caption)
                }
                Spacer()
                Text(item.reference)
                    .font(.headline.bold())
                Text(item.text)
                    .font(.caption2)
                    .lineLimit(2)
                    .opacity(0.9)
            }
            .foregroundStyle(.white)
            .padding(14)
        }
        .frame(height: 132)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}
