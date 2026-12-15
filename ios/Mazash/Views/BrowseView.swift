import SwiftUI

/// Full offline 66-book KJV Bible reader + instant full-Bible search.
struct BibleView: View {
    @ObservedObject private var library = BibleLibrary.shared
    @State private var searchText = ""
    @State private var testament = "All"
    @State private var selectedMatch: VerseMatch?

    private let testaments = ["All", "Old", "New"]

    private var filteredBooks: [BibleBook] {
        testament == "All"
            ? library.books
            : library.books.filter { $0.testament == testament }
    }

    private var searchResults: [VerseMatch] {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return library.matcher.match(trimmed, limit: 25, minConfidence: 0.25)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        // Hero header
                        VStack(alignment: .leading, spacing: 6) {
                            Text("HOLY BIBLE")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                            Text("66 books, multiple versions.")
                                .font(.largeTitle.bold())
                            Text("Switch seamlessly across KJV, WEB, BBE, and ASV as you read.")
                                .font(.caption)
                        }
                        .padding(22)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .foregroundStyle(.black)
                        .background(MazashTheme.heroCard, in: RoundedRectangle(cornerRadius: 24))

                        Picker("Testament", selection: $testament) {
                            ForEach(testaments, id: \.self) { t in
                                Text(t == "All" ? "All (66)" : "\(t) Testament").tag(t)
                            }
                        }
                        .pickerStyle(.segmented)

                        if library.books.isEmpty {
                            ProgressView("Loading Bible…")
                                .frame(maxWidth: .infinity)
                                .padding(.top, 40)
                        } else {
                            LazyVStack(spacing: 10) {
                                ForEach(filteredBooks) { book in
                                    NavigationLink {
                                        BibleChapterListView(book: book)
                                    } label: {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(book.name)
                                                    .font(.headline)
                                                Text("\(book.chapterCount) chapters · \(book.testament) Testament")
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                            Spacer()
                                            Image(systemName: "chevron.right")
                                                .font(.caption.bold())
                                                .foregroundStyle(.secondary)
                                        }
                                        .padding(16)
                                        .background(MazashTheme.card, in: RoundedRectangle(cornerRadius: 16))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    } else {
                        Text("\(searchResults.count) matches")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)

                        ForEach(searchResults) { match in
                            Button {
                                selectedMatch = match
                            } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text(match.verse.reference)
                                            .font(.headline)
                                        Spacer()
                                        Text("\(match.confidencePercent)%")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(MazashTheme.accent)
                                    }
                                    Text("“\(match.verse.text)”")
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
                }
                .padding(20)
            }
            .background(MazashTheme.canvas)
            .navigationTitle("Bible")
            .searchable(text: $searchText, prompt: "Search verses, stories, or references")
            .sheet(item: $selectedMatch) { match in
                VerseMatchSheet(match: match, alternates: [], onSelectAlternate: { _ in })
            }
        }
    }
}

struct BibleChapterListView: View {
    let book: BibleBook
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 5)

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(1...book.chapterCount, id: \.self) { chapter in
                    NavigationLink {
                        BibleChapterReaderView(book: book, chapter: chapter)
                    } label: {
                        Text("\(chapter)")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(MazashTheme.card, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
        }
        .background(MazashTheme.canvas)
        .navigationTitle(book.name)
    }
}

struct BibleChapterReaderView: View {
    let book: BibleBook
    @State var chapter: Int
    @State private var selectedMatch: VerseMatch?

    private var verses: [BibleVerse] {
        book.verses(inChapter: chapter)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(verses) { verse in
                    Button {
                        selectedMatch = VerseMatch(verse: verse, confidence: 1.0, matchedQuery: "")
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("\(verse.verse)")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(MazashTheme.accent)
                                .frame(width: 24, alignment: .trailing)
                            Text(verse.text)
                                .font(.body)
                                .lineSpacing(4)
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }

                // Chapter navigation footer
                HStack(spacing: 12) {
                    if chapter > 1 {
                        Button {
                            chapter -= 1
                        } label: {
                            Label("Ch. \(chapter - 1)", systemImage: "chevron.left")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(MazashTheme.card, in: RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                    }
                    if chapter < book.chapterCount {
                        Button {
                            chapter += 1
                        } label: {
                            HStack {
                                Text("Ch. \(chapter + 1)")
                                Image(systemName: "chevron.right")
                            }
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(MazashTheme.accent, in: RoundedRectangle(cornerRadius: 14))
                            .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 12)
            }
            .padding(20)
        }
        .background(MazashTheme.canvas)
        .navigationTitle("\(book.name) \(chapter)")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $selectedMatch) { match in
            VerseMatchSheet(match: match, alternates: [], onSelectAlternate: { _ in })
        }
    }
}
