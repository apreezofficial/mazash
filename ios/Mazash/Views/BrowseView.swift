import SwiftUI
import SwiftData

struct BrowseView: View {
    @Environment(\.modelContext) private var context
    @State private var searchText = ""
    @State private var testament = "All"
    @State private var selectedMatch: VerseMatch?

    private let matcher = VerseMatcher()
    private let testaments = ["All", "Old", "New"]

    private var verses: [BibleVerse] {
        let base = testament == "All"
            ? VerseCorpus.shared
            : VerseCorpus.shared.filter { $0.testament == testament }

        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return base }

        let ranked = matcher.match(trimmed, limit: 20, minConfidence: 0.22).map(\.verse)
        let direct = base.filter {
            $0.reference.localizedCaseInsensitiveContains(trimmed)
                || $0.text.localizedCaseInsensitiveContains(trimmed)
                || $0.category.localizedCaseInsensitiveContains(trimmed)
        }
        var seen = Set<String>()
        return (ranked + direct).filter { verse in
            guard testament == "All" || verse.testament == testament else { return false }
            return seen.insert(verse.id).inserted
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("Testament", selection: $testament) {
                        ForEach(testaments, id: \.self) { t in
                            Text(t == "All" ? "All" : "\(t) Testament").tag(t)
                        }
                    }
                    .pickerStyle(.segmented)

                    ForEach(verses) { verse in
                        Button {
                            selectedMatch = VerseMatch(verse: verse, confidence: 1.0, matchedQuery: "")
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(verse.reference)
                                        .font(.headline)
                                    Spacer()
                                    Text(verse.category)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(MazashTheme.accent)
                                }
                                Text("“\(verse.text)”")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.leading)
                            }
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(MazashTheme.card, in: RoundedRectangle(cornerRadius: 16))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(20)
            }
            .background(MazashTheme.canvas)
            .navigationTitle("Browse")
            .searchable(text: $searchText, prompt: "Search verses, books, or phrases")
            .sheet(item: $selectedMatch) { match in
                VerseMatchSheet(match: match, alternates: [], onSelectAlternate: { _ in })
            }
        }
    }
}
