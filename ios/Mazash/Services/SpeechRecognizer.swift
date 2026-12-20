import Foundation
import AVFoundation
import Speech
import Combine

enum SpeechAccent: String, CaseIterable, Identifiable {
    case enGB = "en-GB"
    case enUS = "en-US"
    case enZA = "en-ZA"
    case enAU = "en-AU"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .enGB: return "English (UK / Africa)"
        case .enUS: return "English (US)"
        case .enZA: return "English (SA)"
        case .enAU: return "English (AU)"
        }
    }

    var shortLabel: String {
        switch self {
        case .enGB: return "UK/NG"
        case .enUS: return "US"
        case .enZA: return "ZA"
        case .enAU: return "AU"
        }
    }

    static var defaultAccent: SpeechAccent {
        let region = Locale.current.region?.identifier.uppercased() ?? ""
        switch region {
        case "US", "CA": return .enUS
        case "ZA": return .enZA
        case "AU", "NZ": return .enAU
        default: return .enGB
        }
    }
}

@MainActor
final class SpeechListeningController: ObservableObject {
    @Published var isListening = false
    @Published var isThinkingWithAI = false
    @Published var transcript = ""
    @Published var audioLevel: Float = 0.0
    @Published var liveMatches: [VerseMatch] = []
    @Published var lockedMatch: VerseMatch?
    @Published var requestedTranslation: BibleAPIService.Translation = .kjv
    @Published var openedChapter: ChapterDestination?
    @Published var openedPassage: PassageDestination?
    @Published var errorMessage: String?
    @Published var accent: SpeechAccent {
        didSet {
            UserDefaults.standard.set(accent.rawValue, forKey: "mazash_speech_accent")
        }
    }

    private let library: BibleLibrary
    private let audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var pauseTimerTask: Task<Void, Never>?

    /// Waits for 2.4s of silence after your last spoken word so you can speak comfortably without getting cut off.
    private let pauseDelayMilliseconds: UInt64 = 2_400

    init(library: BibleLibrary = .shared) {
        self.library = library
        if let saved = UserDefaults.standard.string(forKey: "mazash_speech_accent"),
           let parsed = SpeechAccent(rawValue: saved) {
            self.accent = parsed
        } else {
            self.accent = SpeechAccent.defaultAccent
        }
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
        openedPassage = nil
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

        let recognizer = SFSpeechRecognizer(locale: Locale(identifier: accent.rawValue))
            ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))

        guard let recognizer, recognizer.isAvailable else {
            errorMessage = "Speech recognizer is currently unavailable. You can type your verse or story below."
            return
        }

        do {
            // Use .record + .default (the exact Siri / iOS Dictation microphone path)
            // instead of .playAndRecord/.spokenAudio, which lowers mic sensitivity.
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .default, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            // Reset engine cleanly so sample rate / channel format never go stale across sessions
            audioEngine.stop()
            audioEngine.reset()

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.taskHint = .dictation
            // Use Apple's full Siri-grade cloud model when online (much stronger for global accents)
            request.requiresOnDeviceRecognition = false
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
        openedPassage = nil
        requestedTranslation = .kjv
        self.transcript = trimmed

        if let command = VoiceCommandParser.parse(trimmed, library: library) {
            return handleCommand(command, rawQuery: trimmed)
        }

        let matches = library.matcher.match(trimmed, limit: 5, minConfidence: 0.22)
        self.liveMatches = matches

        let isQuestionStyle = Self.looksLikeTopicQuestion(trimmed)

        if !isQuestionStyle, let top = matches.first, top.confidence >= 0.44 {
            self.lockedMatch = top
            return matches
        }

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

        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)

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

        if let command = VoiceCommandParser.parse(spoken, library: library) {
            _ = handleCommand(command, rawQuery: spoken)
            return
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

    private func handleCommand(_ command: VoiceCommandParser.Result, rawQuery: String) -> [VerseMatch] {
        switch command {
        case .openVerse(let verse, let translation):
            self.requestedTranslation = translation
            let match = VerseMatch(verse: verse, confidence: 1.0, matchedQuery: rawQuery)
            self.liveMatches = [match]
            self.lockedMatch = match
            return [match]
        case .openPassage(let book, let chapter, let startVerse, let endVerse, let translation):
            self.openedPassage = PassageDestination(
                book: book,
                chapter: chapter,
                startVerse: startVerse,
                endVerse: endVerse,
                translation: translation
            )
            return []
        case .openChapter(let book, let chapter):
            self.openedChapter = ChapterDestination(book: book, chapter: chapter)
            return []
        case .outOfRange(let message):
            self.errorMessage = message
            return []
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
