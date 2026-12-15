import SwiftUI

struct TestCallResult: Identifiable {
    let id = UUID()
    let testCase: VerseCorpus.TestCallCase
    let match: VerseMatch?
    let latencyMs: Double

    var passed: Bool {
        match?.verse.reference.caseInsensitiveCompare(testCase.expectedReference) == .orderedSame
    }
}

/// Interactive "Test Calls" diagnostic & live audio test runner for Mazash.
struct TestCallsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var library = BibleLibrary.shared
    @ObservedObject var listener: SpeechListeningController
    let onPickMatch: (VerseMatch) -> Void

    @State private var results: [TestCallResult] = []
    @State private var apiStatus: String?
    @State private var testingAPI = false

    private var passedCount: Int { results.filter(\.passed).count }
    private var avgLatencyMs: Double {
        guard !results.isEmpty else { return 0 }
        return results.reduce(0) { $0 + $1.latencyMs } / Double(results.count)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Summary hero card
                    VStack(alignment: .leading, spacing: 10) {
                        Text("ENGINE DIAGNOSTICS")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                        Text(results.isEmpty ? "Run instant test calls." : "\(passedCount)/\(results.count) passed")
                            .font(.largeTitle.bold())
                        Text(
                            results.isEmpty
                            ? "Benchmarks \(library.verses.count.formatted()) offline verses across modern phrasing, typos, and references."
                            : String(format: "Avg latency %.1f ms across %@ verses.", avgLatencyMs, library.verses.count.formatted())
                        )
                        .font(.caption)

                        HStack(spacing: 10) {
                            Button {
                                runAllTestCalls()
                            } label: {
                                Label("Run 10 Test Calls", systemImage: "bolt.fill")
                                    .font(.subheadline.weight(.bold))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .background(MazashTheme.accent, in: RoundedRectangle(cornerRadius: 12))
                                    .foregroundStyle(.white)
                            }
                            .buttonStyle(.plain)

                            Button {
                                Task { await pingOpenSourceBibleAPI() }
                            } label: {
                                Label(testingAPI ? "Pinging…" : "Test Bible API", systemImage: "network")
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .background(Color.black.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                                    .foregroundStyle(.black)
                            }
                            .buttonStyle(.plain)
                            .disabled(testingAPI)
                        }
                        if let apiStatus {
                            Text(apiStatus)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundStyle(.black)
                    .background(MazashTheme.heroCard, in: RoundedRectangle(cornerRadius: 24))

                    // Live Audio Speak Test
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Spoken Audio Test")
                            .font(.title3.bold())
                        Text("Plays a spoken verse out loud so you can test live microphone listening.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button {
                            listener.speakTestVerse("For God so loved the world that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life.")
                        } label: {
                            Label("Speak John 3:16 Aloud", systemImage: "speaker.wave.2.fill")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(MazashTheme.accent.opacity(0.22), in: RoundedRectangle(cornerRadius: 14))
                                .foregroundStyle(MazashTheme.accent)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(16)
                    .background(MazashTheme.card, in: RoundedRectangle(cornerRadius: 16))

                    if !results.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Test Call Results")
                                .font(.title3.bold())
                            ForEach(results) { item in
                                Button {
                                    if let match = item.match {
                                        onPickMatch(match)
                                    }
                                } label: {
                                    HStack(alignment: .top, spacing: 12) {
                                        Image(systemName: item.passed ? "checkmark.circle.fill" : "xmark.circle.fill")
                                            .foregroundStyle(item.passed ? .green : .red)
                                            .font(.title3)

                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack {
                                                Text(item.testCase.title)
                                                    .font(.subheadline.bold())
                                                Spacer()
                                                Text(String(format: "%.1f ms", item.latencyMs))
                                                    .font(.caption2.monospacedDigit())
                                                    .foregroundStyle(.secondary)
                                            }
                                            Text("“\(item.testCase.spokenInput)”")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(2)
                                            if let match = item.match {
                                                Text("Matched: \(match.verse.reference) (\(match.confidencePercent)%)")
                                                    .font(.caption.weight(.semibold))
                                                    .foregroundStyle(MazashTheme.accent)
                                            } else {
                                                Text("No match")
                                                    .font(.caption)
                                                    .foregroundStyle(.red)
                                            }
                                        }
                                    }
                                    .padding(14)
                                    .frame(maxWidth: .infinity, alignment: .leading)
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
            .navigationTitle("Test Calls")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                if results.isEmpty {
                    runAllTestCalls()
                }
            }
        }
    }

    private func runAllTestCalls() {
        let matcher = library.matcher
        results = VerseCorpus.testCallSuite.map { tc in
            let start = CFAbsoluteTimeGetCurrent()
            let top = matcher.match(tc.spokenInput, limit: 1, minConfidence: 0.25).first
            let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
            return TestCallResult(testCase: tc, match: top, latencyMs: elapsedMs)
        }
    }

    private func pingOpenSourceBibleAPI() async {
        testingAPI = true
        defer { testingAPI = false }
        let start = CFAbsoluteTimeGetCurrent()
        do {
            let text = try await BibleAPIService.fetchVerse(reference: "John 3:16", translation: .web)
            let ms = Int((CFAbsoluteTimeGetCurrent() - start) * 1000.0)
            apiStatus = "bible-api.com (WEB) OK · \(ms)ms · “\(text.prefix(44))…”"
        } catch {
            apiStatus = "bible-api.com offline/unreachable (offline KJV still works)"
        }
    }
}
