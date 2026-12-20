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
    @Published var requestedTranslation: BibleAPIService.Translation = .kjv
    @Published var openedChapter: (book: BibleBook, chapter: Int)?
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
        openedChapter = nil
        requestedTranslation = .kjv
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
        openedChapter = nil
        requestedTranslation = .kjv
        self.transcript = trimmed

        // 1. Check for direct voice/text navigation command ("open John 3.16", "open Psalm 23", "John 3:16 WEB")
        if let command = VoiceCommandParser.parse(trimmed, library: library) {
            switch command {
            case .openVerse(let verse, let translation):
                self.requestedTranslation = translation
                let match = VerseMatch(verse: verse, confidence: 1.0, matchedQuery: trimmed)
                self.liveMatches = [match]
                self.lockedMatch = match
                return [match]
            case .openChapter(let book, let chapter):
                self.openedChapter = (book, chapter)
                return []
            case .outOfRange(let message):
                self.errorMessage = message
                return []
            }
        }

        let matches = library.matcher.match(trimmed, limit: 5, minConfidence: 0.22)
        self.liveMatches = matches

        // If the query looks like a meta-question ("Bible verse that talks about..."),
        // route directly to AI semantic reasoning so words like "talk" don't falsely match "talketh".
        let isQuestionStyle = Self.looksLikeTopicQuestion(trimmed)

        if !isQuestionStyle, let top = matches.first, top.confidence >= 0.44 {
            self.lockedMatch = top
            return matches
        }

        // Think with on-device Apple NaturalLanguage AI about the topic, story, or event
        isThinkingWithAI = true
        let aiResult = await AIVerseReasoner.think(about: trimmed, library: library)
        isThinkingWithAI = false

        if let ai = aiResult {
            self.liveMatches = [ai.match] + ai.alternates
            self.lockedMatch = ai.match
            return self.liveMatches
        } else if !isQuestionStyle, let fallback = matches.first, fallback.confidence >= 0.35 {
            self.lockedMatch = fallback
            return matches
        } else {
            self.errorMessage = "Couldn't find a close verse for “\(trimmed)”. Try describing it a bit differently or quoting a few words."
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

        // 1. Check for direct voice command ("open John 3.16", "go to Psalm 23", "open John 22.22")
        if let command = VoiceCommandParser.parse(spoken, library: library) {
            switch command {
            case .openVerse(let verse, let translation):
                self.requestedTranslation = translation
                let match = VerseMatch(verse: verse, confidence: 1.0, matchedQuery: spoken)
                self.liveMatches = [match]
                self.lockedMatch = match
                return
            case .openChapter(let book, let chapter):
                self.openedChapter = (book, chapter)
                return
            case .outOfRange(let message):
                self.errorMessage = message
                return
            }
        }

        let isQuestionStyle = Self.looksLikeTopicQuestion(spoken)

        if !isQuestionStyle, let best = liveMatches.first, best.confidence >= 0.44 {
            lockedMatch = best
            return
        }

        Task {
            self.isThinkingWithAI = true
            let aiResult = await AIVerseReasoner.think(about: spoken, library: self.library)
            self.isThinkingWithAI = false

            if let ai = aiResult {
                self.liveMatches = [ai.match] + ai.alternates
                self.lockedMatch = ai.match
            } else if !isQuestionStyle, let fallback = self.liveMatches.first, fallback.confidence >= 0.35 {
                self.lockedMatch = fallback
            } else {
                self.errorMessage = "Couldn't pinpoint that verse yet. Try editing the text below or saying a bit more."
            }
        }
    }

    private static func looksLikeTopicQuestion(_ text: String) -> Bool {
        let lower = text.lowercased()
        let triggers = ["bible verse", "verse that", "verse about", "scripture about", "scripture that", "story where", "story about", "talks about", "talk about", "that talk", "what verse", "which verse"]
        return triggers.contains { lower.contains($0) }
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
