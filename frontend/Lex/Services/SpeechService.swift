import AVFoundation

enum SpeechService {
    @MainActor
    static func speak(_ text: String) {
        Speaker.shared.speak(text)
    }

    @MainActor
    static func stop() {
        Speaker.shared.stop()
    }
}

@MainActor
private final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = Speaker()

    private let synthesizer = AVSpeechSynthesizer()
    private var pending: String?

    private override init() {
        super.init()
        synthesizer.delegate = self
    }

    func speak(_ text: String) {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        activateSession()

        if synthesizer.isSpeaking {
            pending = cleaned
            synthesizer.stopSpeaking(at: .word)
            return
        }

        start(cleaned)
    }

    func stop() {
        pending = nil
        guard synthesizer.isSpeaking else { return }
        synthesizer.stopSpeaking(at: .word)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        startPending()
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        startPending()
    }

    private func startPending() {
        guard let pending else { return }
        self.pending = nil
        start(pending)
    }

    private func start(_ text: String) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = preferredVoice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.88
        utterance.pitchMultiplier = 1
        utterance.preUtteranceDelay = 0.08
        synthesizer.speak(utterance)
    }

    private var preferredVoice: AVSpeechSynthesisVoice? {
        AVSpeechSynthesisVoice(language: "en-US")
            ?? AVSpeechSynthesisVoice.speechVoices().first { $0.language.hasPrefix("en") }
    }

    private func activateSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try session.setActive(true)
        } catch {
            // Simulator often has no audio unit server. Speaking can still work.
        }
    }
}
