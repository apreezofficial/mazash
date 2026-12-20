import SwiftUI
import SwiftData

struct ListenView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \IdentifiedVerse.identifiedAt, order: .reverse) private var history: [IdentifiedVerse]
    @StateObject private var listener = SpeechListeningController()

    @State private var textQuery = ""
    @State private var activeMatch: VerseMatch?
    @State private var voiceChapterTarget: ChapterDestination?
    @State private var voicePassageTarget: PassageDestination?
    @State private var idlePulse = false
    @FocusState private var textFieldFocused: Bool

    private var streak: Int {
        MazashStats.currentStreak(history.map(\.identifiedAt))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Accomplivo-inspired light hero card
                    VStack(alignment: .leading, spacing: 10) {
                        Text(Date.now.formatted(.dateTime.weekday(.wide).month().day()))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(
                            listener.isThinkingWithAI
                            ? "Thinking with AI..."
                            : (listener.isListening ? "Listening for Scripture..." : "Hear a verse, find it fast.")
                        )
                        .font(.largeTitle.bold())
                        HStack(spacing: 12) {
                            Label("\(history.count) found", systemImage: "sparkles")
                                .font(.caption.weight(.semibold))
                            if streak > 0 {
                                Label("\(streak)d streak", systemImage: "flame.fill")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.orange)
                            }
                            Spacer()
                            Text("KJV · WEB · BBE · ASV")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.black.opacity(0.08), in: Capsule())
                        }
                    }
                    .padding(22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundStyle(.black)
                    .background(MazashTheme.heroCard, in: RoundedRectangle(cornerRadius: 24))

                    // Shazam-style Mazash Orb + Inline Text Input card
                    VStack(spacing: 20) {
                        MazashListeningOrb(
                            isListening: listener.isListening,
                            audioLevel: listener.audioLevel,
                            idlePulse: idlePulse
                        ) {
                            textFieldFocused = false
                            let generator = UIImpactFeedbackGenerator(style: .medium)
                            generator.impactOccurred()
                            listener.toggleListening()
                        }
                        .padding(.top, 8)

                        VStack(spacing: 6) {
                            Text(
                                listener.isThinkingWithAI
                                ? "Thinking with AI..."
                                : (listener.isListening ? "Pause when done, or tap" : "Tap to Mazash")
                            )
                            .font(.title3.bold())
                            Text(
                                listener.isThinkingWithAI
                                ? "Finding the Scripture story or verse you described."
                                : (listener.isListening
                                   ? "Keep speaking — Mazash waits for you to pause."
                                   : "Speak a verse, or type a phrase or Bible story below.")
                            )
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        }

                        // Inline text input bar so you can type or tweak a verse anytime
                        HStack(spacing: 10) {
                            TextField("Type “John 2:1-22”, a phrase, or a story…", text: $textQuery)
                                .textInputAutocapitalization(.sentences)
                                .submitLabel(.search)
                                .focused($textFieldFocused)
                                .onSubmit { submitTextQuery() }

                            Button {
                                submitTextQuery()
                            } label: {
                                Image(systemName: "arrow.up.circle.fill")
                                    .font(.title2)
                                    .foregroundStyle(
                                        textQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                        ? Color.secondary
                                        : MazashTheme.accent
                                    )
                            }
                            .buttonStyle(.plain)
                            .disabled(textQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || listener.isThinkingWithAI)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(MazashTheme.cardElevated, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity)
                    .background(MazashTheme.card, in: RoundedRectangle(cornerRadius: 24))

                    // Live transcript & candidate card
                    if listener.isThinkingWithAI || !listener.transcript.isEmpty || listener.errorMessage != nil {
                        VStack(alignment: .leading, spacing: 10) {
                            if listener.isThinkingWithAI {
                                HStack(spacing: 10) {
                                    ProgressView()
                                        .tint(MazashTheme.accent)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Thinking with AI…")
                                            .font(.subheadline.bold())
                                        Text("“\(listener.transcript)”")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                    }
                                }
                            } else if let error = listener.errorMessage {
                                Label(error, systemImage: "exclamationmark.triangle.fill")
                                    .font(.subheadline)
                                    .foregroundStyle(.orange)
                            } else {
                                HStack {
                                    Text("HEARD")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    if !listener.isListening {
                                        Button("Edit text") {
                                            textQuery = listener.transcript
                                            textFieldFocused = true
                                        }
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(MazashTheme.accent)
                                    } else if let top = listener.liveMatches.first {
                                        Text("\(top.verse.reference) · \(top.confidencePercent)%")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(MazashTheme.accent)
                                    }
                                }
                                Text("“\(listener.transcript)”")
                                    .font(.body)
                                    .foregroundStyle(.primary)

                                if let top = listener.liveMatches.first {
                                    Button {
                                        listener.stopListening()
                                        presentMatch(top)
                                    } label: {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(top.verse.reference)
                                                    .font(.subheadline.bold())
                                                Text(top.verse.text)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(2)
                                            }
                                            Spacer()
                                            Image(systemName: "chevron.right")
                                                .font(.caption.bold())
                                                .foregroundStyle(.secondary)
                                        }
                                        .padding(12)
                                        .background(MazashTheme.cardElevated, in: RoundedRectangle(cornerRadius: 12))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(MazashTheme.card, in: RoundedRectangle(cornerRadius: 16))
                    }

                    // Recent finds preview
                    if !history.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Recent finds")
                                .font(.title3.bold())
                            ForEach(history.prefix(3)) { item in
                                NavigationLink {
                                    VerseDetailView(item: item)
                                } label: {
                                    IdentifiedVerseRow(item: item)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(20)
            }
            .background(MazashTheme.canvas)
            .navigationTitle("Mazash")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        ForEach(SpeechAccent.allCases) { option in
                            Button {
                                listener.accent = option
                            } label: {
                                if listener.accent == option {
                                    Label(option.label, systemImage: "checkmark")
                                } else {
                                    Text(option.label)
                                }
                            }
                        }
                    } label: {
                        Label(listener.accent.shortLabel, systemImage: "globe")
                            .font(.caption.weight(.semibold))
                    }
                }
            }
            .onAppear {
                withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                    idlePulse = true
                }
            }
            .onChange(of: listener.lockedMatch) { _, match in
                if let match {
                    presentMatch(match)
                }
            }
            .onChange(of: listener.openedChapter) { _, target in
                if let target {
                    voiceChapterTarget = target
                }
            }
            .onChange(of: listener.openedPassage) { _, target in
                if let target {
                    voicePassageTarget = target
                }
            }
            .sheet(item: $activeMatch) { match in
                VerseMatchSheet(
                    match: match,
                    alternates: listener.liveMatches.filter { $0.id != match.id },
                    onSelectAlternate: { alt in
                        recordAndSelect(alt)
                    },
                    initialTranslation: listener.requestedTranslation
                )
            }
            .sheet(item: $voicePassageTarget) { passage in
                BiblePassageSheet(passage: passage)
            }
            .sheet(item: $voiceChapterTarget) { dest in
                NavigationStack {
                    BibleChapterReaderView(book: dest.book, chapter: dest.chapter)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { voiceChapterTarget = nil }
                            }
                        }
                }
            }
        }
    }

    private func submitTextQuery() {
        let trimmed = textQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        textFieldFocused = false
        Task {
            let results = await listener.identifyManualText(trimmed)
            if let first = results.first {
                textQuery = ""
                presentMatch(first)
            }
        }
    }

    private func presentMatch(_ match: VerseMatch) {
        let feedback = UINotificationFeedbackGenerator()
        feedback.notificationOccurred(.success)
        recordMatch(match)
        activeMatch = match
    }

    private func recordAndSelect(_ match: VerseMatch) {
        recordMatch(match)
        activeMatch = match
    }

    private func recordMatch(_ match: VerseMatch) {
        let entry = IdentifiedVerse(
            verse: match.verse,
            heardSnippet: match.matchedQuery,
            confidence: match.confidence,
            identifiedAt: .now,
            isSaved: false
        )
        context.insert(entry)
        try? context.save()
    }
}

struct MazashListeningOrb: View {
    let isListening: Bool
    let audioLevel: Float
    let idlePulse: Bool
    let action: () -> Void

    private var dynamicScale: CGFloat {
        isListening ? 1.0 + CGFloat(audioLevel) * 0.28 : (idlePulse ? 1.05 : 0.97)
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(MazashTheme.accent.opacity(isListening ? 0.14 : 0.08))
                    .frame(width: 210, height: 210)
                    .scaleEffect(isListening ? dynamicScale * 1.12 : (idlePulse ? 1.08 : 0.96))

                Circle()
                    .fill(MazashTheme.accent.opacity(isListening ? 0.26 : 0.16))
                    .frame(width: 164, height: 164)
                    .scaleEffect(dynamicScale)

                Circle()
                    .fill(
                        LinearGradient(
                            colors: [MazashTheme.accent, Color(red: 0.34, green: 0.18, blue: 0.85)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 126, height: 126)
                    .shadow(color: MazashTheme.accent.opacity(0.45), radius: isListening ? 24 : 12, y: 6)

                Image(systemName: isListening ? "waveform" : "book.pages.fill")
                    .font(.system(size: 42, weight: .semibold))
                    .foregroundStyle(.white)
                    .symbolEffect(.variableColor.iterative, isActive: isListening)
            }
            .animation(.spring(response: 0.28, dampingFraction: 0.7), value: audioLevel)
            .animation(.easeInOut(duration: 0.3), value: isListening)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isListening ? "Stop listening" : "Tap to identify Bible verse")
    }
}
