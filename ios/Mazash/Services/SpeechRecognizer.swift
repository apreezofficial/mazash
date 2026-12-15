import Foundation
import AVFoundation
import Speech
import Combine

@MainActor
final class SpeechListeningController: ObservableObject {
    @Published var isListening = false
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
    private var pauseTimerTask: Task<Void, Never>?

    /// Waits for 1.65s of silence after your last spoken word before locking in.
    private let pauseDelayMilliseconds: UInt64 = 1_650

    private static let bibleContextualStrings: [String] = [
        "Genesis", "Exodus", "Leviticus", "Deuteronomy", "Joshua", "Psalms", "Psalm",
        "Proverbs", "Ecclesiastes", "Isaiah", "Jeremiah", "Ezekiel", "Daniel",
        "Matthew", "Luke", "John", "Romans", "Corinthians", "Galatians", "Ephesians",
        "Philippians", "Colossians", "Thessalonians", "Timothy", "Hebrews", "Revelation",
        "path", "paths", "lamp", "feet", "shepherd", "begotten", "whosoever",
        "everlasting", "righteousness", "strengtheneth", "strengthens", "tribulation",
        "salvation", "deliverance", "commandments", "hallelujah", "Christ", "Lord",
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
            errorMessage = "Speech recognition permission is required. Enable it in Settings or type below."
            return
        }

        let micAllowed = await requestMicAuthorization()
        guard micAllowed else {
            errorMessage = "Microphone permission is required. Enable it in Settings or type below."
            return
        }

        guard let recognizer = speechRecognizer, recognizer.isAvailable else {
            errorMessage = "Speech recognizer is currently unavailable. You can type your verse or story below."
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

    func identifyManualText(_ query: String) async -> [VerseMatch] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        stopListening()
        errorMessage = nil
        self.transcript = trimmed

        let matches = library.matcher.match(trimmed, limit: 5, minConfidence: 0.22)
        self.liveMatches = matches

        // Trust direct verse matching first so typos/voice slips don't trigger unrelated AI guesses
        if let top = matches.first, top.confidence >= 0.44 {
            self.lockedMatch = top
            return matches
        }

        // No direct quote match -> think with AI about the story or event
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
        } else {
            self.errorMessage = "No close verse found for “\(trimmed)”. Try adding a few more words."
            return []
        }
    }

    func stopListening() {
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
        audioLevel = 0.0
    }

    private func handleIncomingTranscript(_ spoken: String, isFinal: Bool) {
        let trimmed = spoken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        transcript = trimmed
        liveMatches = library.matcher.match(trimmed, limit: 4, minConfidence: 0.22)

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

    private func finishAndResolve() {
        let spoken = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        stopListening()
        guard !spoken.isEmpty else { return }

        // Trust direct verse match whenever confidence >= 0.44 (prevents AI from overriding
        // a valid verse just because of a minor speech-to-text slip like "part" vs "path").
        if let best = liveMatches.first, best.confidence >= 0.44 {
            lockedMatch = best
            return
        }

        // Only use AI reasoning when the user described an event/story rather than quoting a verse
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
                self.errorMessage = "Couldn't pinpoint that verse yet. Try editing the text below or saying a bit more."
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
