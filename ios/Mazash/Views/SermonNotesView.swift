import SwiftUI
import SwiftData

/// Accomplivo-inspired Sermon Notes tab for capturing messages & linking Mazashed verses.
struct SermonNotesView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \SermonNote.date, order: .reverse) private var notes: [SermonNote]

    @State private var searchText = ""
    @State private var createdNote: SermonNote?

    private var filteredNotes: [SermonNote] {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return notes }
        return notes.filter {
            $0.title.localizedCaseInsensitiveContains(trimmed)
                || $0.speaker.localizedCaseInsensitiveContains(trimmed)
                || $0.body.localizedCaseInsensitiveContains(trimmed)
                || $0.attachedVerses.joined(separator: " ").localizedCaseInsensitiveContains(trimmed)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Light hero card
                    VStack(alignment: .leading, spacing: 8) {
                        Text("SERMON NOTES")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                        Text("Capture the word as you hear it.")
                            .font(.largeTitle.bold())
                        Text("\(notes.count) sermon \(notes.count == 1 ? "note" : "notes") saved")
                            .font(.caption)
                    }
                    .padding(22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundStyle(.black)
                    .background(MazashTheme.heroCard, in: RoundedRectangle(cornerRadius: 24))

                    if filteredNotes.isEmpty {
                        ContentUnavailableView(
                            notes.isEmpty ? "No sermon notes yet" : "No matching notes",
                            systemImage: "note.text",
                            description: Text(notes.isEmpty ? "Tap + to start taking sermon notes, or attach verses straight from Mazash." : "Try a different search term.")
                        )
                        .padding(.top, 36)
                    } else {
                        LazyVStack(spacing: 12) {
                            ForEach(filteredNotes) { note in
                                NavigationLink {
                                    SermonNoteEditorView(note: note)
                                } label: {
                                    SermonNoteCard(note: note)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button("Delete", role: .destructive) {
                                        context.delete(note)
                                        try? context.save()
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
            .background(MazashTheme.canvas)
            .navigationTitle("Notes")
            .searchable(text: $searchText, prompt: "Search sermon notes, speakers, or verses")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        let newNote = SermonNote(
                            title: "",
                            speaker: "",
                            date: .now,
                            body: "",
                            themeIndex: notes.count % MazashTheme.verseGradients.count
                        )
                        context.insert(newNote)
                        try? context.save()
                        createdNote = newNote
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("New sermon note")
                }
            }
            .navigationDestination(item: $createdNote) { note in
                SermonNoteEditorView(note: note)
            }
        }
    }
}

struct SermonNoteCard: View {
    let note: SermonNote

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(note.title.isEmpty ? "Untitled Sermon" : note.title)
                        .font(.headline)
                    if !note.speaker.isEmpty {
                        Text(note.speaker)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MazashTheme.accent)
                    }
                }
                Spacer()
                Text(note.date.formatted(date: .abbreviated, time: .omitted))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if !note.body.isEmpty {
                Text(note.body)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }

            if !note.attachedVerses.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(note.attachedVerses, id: \.self) { ref in
                            Text(ref)
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(MazashTheme.accent.opacity(0.22), in: Capsule())
                                .foregroundStyle(MazashTheme.accent)
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MazashTheme.card, in: RoundedRectangle(cornerRadius: 16))
    }
}

struct SermonNoteEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var library = BibleLibrary.shared
    @Bindable var note: SermonNote

    @State private var newVerseRef = ""
    @State private var previewMatch: VerseMatch?

    private var shareSummary: String {
        var lines: [String] = []
        lines.append(note.title.isEmpty ? "Sermon Note" : note.title)
        if !note.speaker.isEmpty { lines.append("Speaker: \(note.speaker)") }
        lines.append(note.date.formatted(date: .long, time: .omitted))
        if !note.attachedVerses.isEmpty {
            lines.append("Scriptures: \(note.attachedVerses.joined(separator: ", "))")
        }
        if !note.body.isEmpty {
            lines.append("")
            lines.append(note.body)
        }
        return lines.joined(separator: "\n")
    }

    var body: some View {
        Form {
            Section("Sermon details") {
                TextField("Sermon title", text: $note.title)
                    .font(.title3.bold())
                TextField("Speaker / Preacher", text: $note.speaker)
                DatePicker("Date", selection: $note.date, displayedComponents: .date)
            }

            Section("Notes") {
                TextEditor(text: $note.body)
                    .frame(minHeight: 200)
            }

            Section("Linked Scriptures") {
                if !note.attachedVerses.isEmpty {
                    ForEach(note.attachedVerses, id: \.self) { ref in
                        Button {
                            if let m = library.matcher.match(ref, limit: 1, minConfidence: 0.7).first {
                                previewMatch = m
                            }
                        } label: {
                            HStack {
                                Label(ref, systemImage: "book.closed.fill")
                                    .foregroundStyle(MazashTheme.accent)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .onDelete { offsets in
                        note.attachedVerses.remove(atOffsets: offsets)
                        try? context.save()
                    }
                }

                HStack {
                    TextField("Add verse (e.g. John 3:16)", text: $newVerseRef)
                    Button("Add") {
                        let trimmed = newVerseRef.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        let resolvedRef = library.matcher.match(trimmed, limit: 1, minConfidence: 0.7).first?.verse.reference ?? trimmed
                        if !note.attachedVerses.contains(resolvedRef) {
                            note.attachedVerses.append(resolvedRef)
                            try? context.save()
                        }
                        newVerseRef = ""
                    }
                    .disabled(newVerseRef.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }

            Section {
                ShareLink(item: shareSummary) {
                    Label("Share sermon note", systemImage: "square.and.arrow.up")
                }
                Button("Delete note", role: .destructive) {
                    context.delete(note)
                    try? context.save()
                    dismiss()
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(note.title.isEmpty ? "Sermon Note" : note.title)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            try? context.save()
        }
        .sheet(item: $previewMatch) { match in
            VerseMatchSheet(match: match, alternates: [], onSelectAlternate: { _ in })
        }
    }
}
