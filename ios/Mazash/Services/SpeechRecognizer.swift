import Foundation
import AVFoundation
import Speech
import Combine

@MainActor
final class SpeechListeningController: ObservableObject {
    @Published var isListening = false
    @Published var isDemoMode = false
    @Published var isThinkingWithAI = false
    @Published var transcript = ""
    @Published var audioLevel: Float = 0.0
    @Published var liveMatches: [VerseMatch] = []
    @Published var lockedMatch: VerseMatch?
    @Published var errorMessage: String?

    private let library: BibleLibrary
    private let audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let speechRecognizer = SFSpeechRecognizer(locale: Locale.current) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var demoTask: Task<Void, Never>?
    private var pauseTimerTask: Task<Void, Never>?

    /// Waits for this duration of silence after your last spoken word before locking in,
    /// so Mazash never interrupts you mid-sentence.
    private let pauseDelayMilliseconds: UInt64 = 1_650

    private static let bibleContextualStrings: [String] = [
        "Genesis", "Exodus", "Leviticus", "Deuteronomy", "Joshua", "Psalms", "Psalm",
        "Proverbs", "Ecclesiastes", "Isaiah", "Jeremiah", "Ezekiel", "Daniel",
        "Matthew", "Luke", "John", "Romans", "Corinthians", "Galatians", "Ephesians",
        "Philippians", "Colossians", "Thessalonians", "Timothy", "Hebrews", "Revelation",
        "shepherd", "begotten", "whosoever", "everlasting", "righteousness", "strengtheneth",
        "strengthens", "tribulation", "salvation", "deliverance", "commandments", "hallelujah",
        "Christ", "Lord", "Messiah", "Jerusalem", "Galilee", "Pharisees", "apostle",
        "Goliath", "Jonah", "Lazarus", "Zacchaeus", "Samaritan", "Pentecost"
    ]

    init(library: BibleLibrary = .shared) {
        self.library = library
    }

    func toggleListening() {
        if isListening {
            finishAndResolve()
        } else {
            Task { await startLiveListening() }
        }
    }

    func startLiveListening() async {
        stopListening()
        errorMessage = nil
        lockedMatch = nil
        liveMatches = []
        transcript = ""
        isThinkingWithAI = false

        let speechStatus = await requestSpeechAuthorization()
        guard speechStatus == .authorized else {
            errorMessage = "Speech recognition permission is required. Enable it in Settings or try Demo listen."
            return
        }

        let micAllowed = await requestMicAuthorization()
        guard micAllowed else {
            errorMessage = "Microphone permission is required. Enable it in Settings or try Demo listen."
            return
        }

        guard let recognizer = speechRecognizer, recognizer.isAvailable else {
            errorMessage = "Speech recognizer is currently unavailable. Try Demo listen or Type phrase."
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .spokenAudio, options: [.duckOthers, .defaultToSpeaker, .allowBluetooth])
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.taskHint = .dictation
            request.contextualStrings = Self.bibleContextualStrings
            request.addsPunctuation = false
            self.recognitionRequest = request

            let inputNode = audioEngine.inputNode
            let recordingFormat = inputNode.outputFormat(forBus: 0)
            inputNode.removeTap(onBus: 0)
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
                request.append(buffer)
                let level = Self.computeNormalizedRMS(buffer: buffer)
                Task { @MainActor [weak self] in
                    self?.audioLevel = level
                }
            }

            audioEngine.prepare()
            try audioEngine.start()
            isListening = true
            isDemoMode = false

            recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if let result {
                        let spoken = result.bestTranscription.formattedString
                        self.handleIncomingTranscript(spoken, isFinal: result.isFinal)
                    }
                    if let error {
                        if self.isListening && self.lockedMatch == nil && !self.isThinkingWithAI {
                            if !self.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                self.finishAndResolve()
                            } else {
                                self.errorMessage = error.localizedDescription
                                self.stopListening()
                            }
                        }
                    }
                }
            }
        } catch {
            errorMessage = "Couldn't start audio capture: \(error.localizedDescription)"
            stopListening()
        }
    }

    func startDemoListen(sample: (label: String, spoken: String)? = nil) {
        stopListening()
        errorMessage = nil
        lockedMatch = nil
        liveMatches = []
        transcript = ""
        isThinkingWithAI = false
        isListening = true
        isDemoMode = true

        let chosen = sample ?? VerseCorpus.demoSamples.randomElement()!
        let words = chosen.spoken.split(separator: " ").map(String.init)

        demoTask = Task {
            var accumulated: [String] = []
            for word in words {
                if Task.isCancelled { break }
                accumulated.append(word)
                self.audioLevel = Float.random(in: 0.35...0.95)
                self.handleIncomingTranscript(accumulated.joined(separator: " "), isFinal: false)
                try? await Task.sleep(for: .milliseconds(220))
            }
            if !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(450))
                self.finishAndResolve()
            }
        }
    }

    func identifyManualText(_ query: String) async -> [VerseMatch] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        self.transcript = trimmed

        let matches = library.matcher.match(trimmed, limit: 5, minConfidence: 0.25)
        self.liveMatches = matches

        if let top = matches.first, top.confidence >= 0.58 {
            self.lockedMatch = top
            return matches
        }

        // If direct quote match wasn't strong, ask AI to reason about the story/event
        isThinkingWithAI = true
        let aiResult = await AIVerseReasoner.think(about: trimmed, library: library)
        isThinkingWithAI = false

        if let ai = aiResult {
            self.liveMatches = [ai.match] + matches.filter { $0.id != ai.match.id }
            self.lockedMatch = ai.match
            return self.liveMatches
        } else if let fallback = matches.first {
            self.lockedMatch = fallback
            return matches
        }
        return []
    }

    func stopListening() {
        demoTask?.cancel()
        demoTask = nil
        pauseTimerTask?.cancel()
        pauseTimerTask = nil

        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil

        isListening = false
        isDemoMode = false
        audioLevel = 0.0
    }

    private func handleIncomingTranscript(_ spoken: String, isFinal: Bool) {
        let trimmed = spoken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        transcript = trimmed
        liveMatches = library.matcher.match(trimmed, limit: 4, minConfidence: 0.22)

        // Never cut the user off mid-sentence: reset a 1.65s pause timer on every new word.
        pauseTimerTask?.cancel()
        if isFinal {
            finishAndResolve()
        } else {
            pauseTimerTask = Task {
                try? await Task.sleep(for: .milliseconds(pauseDelayMilliseconds))
                guard !Task.isCancelled, self.isListening else { return }
                self.finishAndResolve()
            }
        }
    }

    /// Called once the user pauses or taps to finish speaking.
    /// Uses direct verse match if confident; otherwise hands off to AI to think about the story/event.
    private func finishAndResolve() {
        let spoken = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        stopListening()
        guard !spoken.isEmpty else { return }

        if let best = liveMatches.first, best.confidence >= 0.62 {
            lockedMatch = best
            return
        }

        // Direct quote wasn't a strong hit -> think with AI (stories, events, paraphrased ideas)
        Task {
            self.isThinkingWithAI = true
            let aiResult = await AIVerseReasoner.think(about: spoken, library: self.library)
            self.isThinkingWithAI = false

            if let ai = aiResult {
                self.liveMatches = [ai.match] + self.liveMatches.filter { $0.id != ai.match.id }
                self.lockedMatch = ai.match
            } else if let fallback = self.liveMatches.first {
                self.lockedMatch = fallback
            } else {
                self.errorMessage = "Couldn't pinpoint that verse yet. Try saying a little more about the verse or story."
            }
        }
    }

    private func requestSpeechAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
    }

    private func requestMicAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    private static func computeNormalizedRMS(buffer: AVAudioPCMBuffer) -> Float {
        guard let channelData = buffer.floatChannelData?[0] else { return 0 }
        let frameLength = Int(buffer.frameLength)
        guard frameLength > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<frameLength {
            let sample = channelData[i]
            sum += sample * sample
        }
        let rms = sqrt(sum / Float(frameLength))
        return min(max(rms * 8.0, 0.05), 1.0)
    }
}
