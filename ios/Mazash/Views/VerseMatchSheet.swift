import SwiftUI
import SwiftData

struct VerseMatchSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \IdentifiedVerse.identifiedAt, order: .reverse) private var records: [IdentifiedVerse]
    @Query(sort: \SermonNote.date, order: .reverse) private var sermonNotes: [SermonNote]

    let match: VerseMatch
    let alternates: [VerseMatch]
    let onSelectAlternate: (VerseMatch) -> Void
    var initialTranslation: BibleAPIService.Translation = .kjv

    @State private var copied = false
    @State private var addedToSermonNote = false
    @State private var selectedTranslation: BibleAPIService.Translation = .kjv
    @State private var displayedText: String = ""
    @State private var loadingTranslation = false

    private var latestRecord: IdentifiedVerse? {
        records.first(where: { $0.verseId == match.verse.id })
    }

    private var isSaved: Bool {
        latestRecord?.isSaved ?? false
    }

    private var activeText: String {
        displayedText.isEmpty ? match.verse.text : displayedText
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Gradient verse hero card
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text("\(match.confidencePercent)% MATCH")
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color.black.opacity(0.28), in: Capsule())

                            Spacer()

                            Menu {
                                ForEach(BibleAPIService.Translation.allCases) { t in
                                    Button("\(t.label) — \(t.fullName)") {
                                        switchTranslation(to: t)
                                    }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    if loadingTranslation {
                                        ProgressView().tint(.white).scaleEffect(0.7)
                                    }
                                    Text(selectedTranslation.label)
                                    Image(systemName: "chevron.down").font(.caption2)
                                }
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color.white.opacity(0.18), in: Capsule())
                            }
                        }

                        Text(match.verse.reference)
                            .font(.largeTitle.bold())

                        Text("“\(activeText)”")
                            .font(.title3.weight(.medium))
                            .lineSpacing(5)

                        HStack {
                            Label(match.verse.category, systemImage: "tag.fill")
                            Spacer()
                            Text("\(match.verse.testament) Testament")
                        }
                        .font(.caption.weight(.semibold))
                        .opacity(0.88)
                        .padding(.top, 4)
                    }
                    .foregroundStyle(.white)
                    .padding(22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(MazashTheme.gradient(for: match.verse.themeIndex), in: RoundedRectangle(cornerRadius: 24))

                    // Action buttons
                    HStack(spacing: 12) {
                        Button {
                            toggleSave()
                        } label: {
                            Label(isSaved ? "Saved" : "Save", systemImage: isSaved ? "bookmark.fill" : "bookmark")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(isSaved ? MazashTheme.accent : MazashTheme.card, in: RoundedRectangle(cornerRadius: 14))
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)

                        Button {
                            UIPasteboard.general.string = "\(match.verse.reference) (\(selectedTranslation.label)) — \(activeText)"
                            copied = true
                        } label: {
                            Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(MazashTheme.card, in: RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)

                        ShareLink(item: "\(match.verse.reference) (\(selectedTranslation.label))\n“\(activeText)”\n— Found with Mazash") {
                            Label("Share", systemImage: "square.and.arrow.up")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(MazashTheme.card, in: RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                    }

                    // One-tap add to latest Sermon Note
                    Button {
                        addToLatestSermonNote()
                    } label: {
                        Label(
                            addedToSermonNote ? "Added to Sermon Note" : "Add to Sermon Note",
                            systemImage: addedToSermonNote ? "checkmark.circle.fill" : "note.text.badge.plus"
                        )
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(MazashTheme.card, in: RoundedRectangle(cornerRadius: 14))
                        .foregroundStyle(addedToSermonNote ? .green : MazashTheme.accent)
                    }
                    .buttonStyle(.plain)

                    if let explanation = match.aiExplanation {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("AI REASONING", systemImage: "sparkles")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(MazashTheme.accent)
                            Text(explanation)
                                .font(.subheadline)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(MazashTheme.card, in: RoundedRectangle(cornerRadius: 16))
                    }

                    if !match.matchedQuery.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Heard")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                            Text("“\(match.matchedQuery)”")
                                .font(.subheadline)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(MazashTheme.card, in: RoundedRectangle(cornerRadius: 16))
                    }

                    if !alternates.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Did you mean")
                                .font(.title3.bold())
                            ForEach(alternates) { alt in
                                Button {
                                    onSelectAlternate(alt)
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(alt.verse.reference)
                                                .font(.headline)
                                            Text(alt.verse.text)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(2)
                                        }
                                        Spacer()
                                        Text("\(alt.confidencePercent)%")
                                            .font(.caption.bold())
                                            .foregroundStyle(MazashTheme.accent)
                                    }
                                    .padding(14)
                                    .background(MazashTheme.card, in: RoundedRectangle(cornerRadius: 16))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(20)
            }
            .background(MazashTheme.canvas)
            .navigationTitle("Verse Found")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                if initialTranslation != .kjv && selectedTranslation != initialTranslation {
                    switchTranslation(to: initialTranslation)
                }
            }
        }
    }

    private func switchTranslation(to translation: BibleAPIService.Translation) {
        selectedTranslation = translation
        if translation == .kjv {
            displayedText = match.verse.text
            return
        }
        loadingTranslation = true
        Task {
            defer { loadingTranslation = false }
            if let fetched = try? await BibleAPIService.fetchVerse(reference: match.verse.reference, translation: translation) {
                displayedText = fetched
            }
        }
    }

    private func addToLatestSermonNote() {
        let targetNote: SermonNote
        if let latest = sermonNotes.first, Calendar.current.isDateInToday(latest.date) {
            targetNote = latest
        } else {
            let fresh = SermonNote(
                title: "Sermon — \(Date.now.formatted(date: .abbreviated, time: .omitted))",
                date: .now
            )
            context.insert(fresh)
            targetNote = fresh
        }

        if !targetNote.attachedVerses.contains(match.verse.reference) {
            targetNote.attachedVerses.append(match.verse.reference)
        }
        let quoteBlock = "\n\(match.verse.reference) (\(selectedTranslation.label)): “\(activeText)”"
        if !targetNote.body.contains(match.verse.reference) {
            targetNote.body = (targetNote.body.trimmingCharacters(in: .whitespacesAndNewlines) + "\n" + quoteBlock)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        try? context.save()
        addedToSermonNote = true
    }

    private func toggleSave() {
        if let existing = latestRecord {
            existing.isSaved.toggle()
        } else {
            let entry = IdentifiedVerse(
                verse: match.verse,
                heardSnippet: match.matchedQuery,
                confidence: match.confidence,
                identifiedAt: .now,
                isSaved: true
            )
            context.insert(entry)
        }
        try? context.save()
    }
}
