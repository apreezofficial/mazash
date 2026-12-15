import Foundation
import AVFoundation
import Speech
import Combine

@MainActor
final class SpeechListeningController: ObservableObject {
    @Published var isListening = false
    @Published var isDemoMode = false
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

    var autoStopOnMatch = true

    private static let bibleContextualStrings: [String] = [
        "Genesis", "Exodus", "Leviticus", "Deuteronomy", "Joshua", "Psalms", "Psalm",
        "Proverbs", "Ecclesiastes", "Isaiah", "Jeremiah", "Ezekiel", "Daniel",
        "Matthew", "Luke", "John", "Romans", "Corinthians", "Galatians", "Ephesians",
        "Philippians", "Colossians", "Thessalonians", "Timothy", "Hebrews", "Revelation",
        "shepherd", "begotten", "whosoever", "everlasting", "righteousness", "strengtheneth",
        "strengthens", "tribulation", "salvation", "deliverance", "commandments", "hallelujah",
        "Christ", "Lord", "Messiah", "Jerusalem", "Galilee", "Pharisees", "apostle"
    ]

    init(library: BibleLibrary = .shared) {
        self.library = library
    }

    func toggleListening() {
        if isListening {
            stopListening()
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

        let speechStatus = await requestSpeechAuthorization()
        guard speechStatus == .authorized else {
            errorMessage = "Speech recognition permission is required. Enable it in Settings or try Demo Listen."
            return
        }

        let micAllowed = await requestMicAuthorization()
        guard micAllowed else {
            errorMessage = "Microphone permission is required. Enable it in Settings or try Demo Listen."
            return
        }

        guard let recognizer = speechRecognizer, recognizer.isAvailable else {
            errorMessage = "Speech recognizer is currently unavailable. Try Demo Listen or Type a Phrase."
            return
        }

        do {
            // Use .spokenAudio (not .measurement) so iOS applies automatic gain control
            // and voice noise suppression for natural accents, casual tone, and room audio.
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
                        self.handleIncomingTranscript(spoken)
                    }
                    if let error {
                        if self.isListening && self.lockedMatch == nil {
                            if let fallback = self.liveMatches.first {
                                self.lockedMatch = fallback
                            } else {
                                self.errorMessage = error.localizedDescription
                            }
                            self.stopListening()
                        }
                    }
                }
            }
        } catch {
            errorMessage = "Couldn't start audio capture: \(error.localizedDescription)"
            stopListening()
        }
    }

    /// Simulates a live spoken verse stream — ideal for quick testing anywhere.
    func startDemoListen(sample: (label: String, spoken: String)? = nil) {
        stopListening()
        errorMessage = nil
        lockedMatch = nil
        liveMatches = []
        transcript = ""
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
                self.handleIncomingTranscript(accumulated.joined(separator: " "))
                if self.lockedMatch != nil { break }
                try? await Task.sleep(for: .milliseconds(240))
            }
            if !Task.isCancelled && self.lockedMatch == nil, let top = self.liveMatches.first {
                self.lockedMatch = top
                self.stopListening()
            }
        }
    }

    func identifyManualText(_ query: String) -> [VerseMatch] {
        let matches = library.matcher.match(query, limit: 5, minConfidence: 0.22)
        self.transcript = query
        self.liveMatches = matches
        if let top = matches.first {
            self.lockedMatch = top
        }
        return matches
    }

    func stopListening() {
        demoTask?.cancel()
        demoTask = nil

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

    private func handleIncomingTranscript(_ spoken: String) {
        transcript = spoken
        let matches = library.matcher.match(spoken, limit: 4, minConfidence: 0.22)
        liveMatches = matches

        if autoStopOnMatch, let best = matches.first, library.matcher.shouldAutoLock(best, spokenText: spoken) {
            lockedMatch = best
            stopListening()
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
