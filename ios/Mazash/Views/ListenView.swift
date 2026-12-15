import SwiftUI
import SwiftData

struct ListenView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \IdentifiedVerse.identifiedAt, order: .reverse) private var history: [IdentifiedVerse]
    @ObservedObject private var library = BibleLibrary.shared
    @StateObject private var listener = SpeechListeningController()

    @State private var showTypeSheet = false
    @State private var showTestCalls = false
    @State private var manualQuery = ""
    @State private var activeMatch: VerseMatch?
    @State private var idlePulse = false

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
                        Text(listener.isListening ? "Listening for Scripture..." : "Hear a verse, find it fast.")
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
                            Text(library.isFullBibleReady ? "\(library.verses.count.formatted()) KJV" : "Loading Bible…")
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

                    // Shazam-style Mazash Orb card
                    VStack(spacing: 22) {
                        MazashListeningOrb(
                            isListening: listener.isListening,
                            audioLevel: listener.audioLevel,
                            idlePulse: idlePulse
                        ) {
                            let generator = UIImpactFeedbackGenerator(style: .medium)
                            generator.impactOccurred()
                            listener.toggleListening()
                        }
                        .padding(.top, 10)

                        VStack(spacing: 6) {
                            Text(listener.isListening ? (listener.isDemoMode ? "Demo listening..." : "Tap to stop") : "Tap to Mazash")
                                .font(.title3.bold())
                            Text(listener.isListening
                                 ? "Speak or hold your phone near a sermon, reading, or worship song."
                                 : "Searches all 31,102 Bible verses offline in milliseconds.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }

                        // Quick actions
                        HStack(spacing: 10) {
                            Button {
                                manualQuery = ""
                                showTypeSheet = true
                            } label: {
                                Label("Type", systemImage: "text.magnifyingglass")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(MazashTheme.cardElevated, in: RoundedRectangle(cornerRadius: 14))
                            }
                            .buttonStyle(.plain)

                            Menu {
                                ForEach(VerseCorpus.demoSamples, id: \.label) { sample in
                                    Button(sample.label) {
                                        listener.startDemoListen(sample: sample)
                                    }
                                }
                            } label: {
                                Label("Demo", systemImage: "waveform.badge.mic")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(MazashTheme.accent.opacity(0.22), in: RoundedRectangle(cornerRadius: 14))
                                    .foregroundStyle(MazashTheme.accent)
                            }

                            Button {
                                showTestCalls = true
                            } label: {
                                Label("Test Calls", systemImage: "bolt.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(Color.orange.opacity(0.2), in: RoundedRectangle(cornerRadius: 14))
                                    .foregroundStyle(.orange)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity)
                    .background(MazashTheme.card, in: RoundedRectangle(cornerRadius: 24))

                    // Live transcript & candidate card
                    if !listener.transcript.isEmpty || listener.errorMessage != nil {
                        VStack(alignment: .leading, spacing: 10) {
                            if let error = listener.errorMessage {
                                Label(error, systemImage: "exclamationmark.triangle.fill")
                                    .font(.subheadline)
                                    .foregroundStyle(.orange)
                            } else {
                                HStack {
                                    Text("HEARD")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    if let top = listener.liveMatches.first {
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
                    Button {
                        showTestCalls = true
                    } label: {
                        Image(systemName: "bolt.circle")
                    }
                    .accessibilityLabel("Run test calls")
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
            .sheet(item: $activeMatch) { match in
                VerseMatchSheet(
                    match: match,
                    alternates: listener.liveMatches.filter { $0.id != match.id },
                    onSelectAlternate: { alt in
                        recordAndSelect(alt)
                    }
                )
            }
            .sheet(isPresented: $showTypeSheet) {
                TypeToIdentifySheet(query: $manualQuery) { query in
                    let results = listener.identifyManualText(query)
                    if let first = results.first {
                        presentMatch(first)
                    }
                }
            }
            .sheet(isPresented: $showTestCalls) {
                TestCallsSheet(
                    listener: listener,
                    onPickMatch: { match in
                        showTestCalls = false
                        presentMatch(match)
                    }
                )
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

struct TypeToIdentifySheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var library = BibleLibrary.shared
    @Binding var query: String
    let onIdentify: (String) -> Void
    @State private var noMatchFound = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                Text("Type a phrase or reference")
                    .font(.title2.bold())
                Text("Enter a few words you heard — even approximate modern wording or a reference like “John 3:16”.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                TextField("e.g. The Lord is my shepherd...", text: $query, axis: .vertical)
                    .lineLimit(3...6)
                    .padding(14)
                    .background(MazashTheme.card, in: RoundedRectangle(cornerRadius: 14))

                if noMatchFound {
                    Text("No close verse matched yet. Try adding a couple more words from the verse.")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }

                Button {
                    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    if library.matcher.match(trimmed, limit: 1, minConfidence: 0.25).isEmpty {
                        noMatchFound = true
                    } else {
                        dismiss()
                        onIdentify(trimmed)
                    }
                } label: {
                    Text("Identify Verse")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(MazashTheme.accent, in: RoundedRectangle(cornerRadius: 16))
                        .foregroundStyle(.white)
                }
                .disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Spacer()
            }
            .padding(20)
            .background(MazashTheme.canvas)
            .navigationTitle("Type to Mazash")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}
