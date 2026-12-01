import AVFoundation
import Observation
import Speech

@MainActor
@Observable
final class JournalDictation {
    enum Phase {
        case idle, authorizing, recording, finishing

        var status: String? {
            switch self {
            case .idle: nil
            case .authorizing: "Zugriff wird geprüft …"
            case .recording: "Aufnahme läuft · max. 55 Sek."
            case .finishing: "Text wird fertiggestellt …"
            }
        }
    }

    private(set) var phase: Phase = .idle
    private(set) var transcript = ""
    private(set) var message: String?

    @ObservationIgnored private var recognizer: SFSpeechRecognizer?
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var recognitionTask: SFSpeechRecognitionTask?
    @ObservationIgnored private var engine: AVAudioEngine?
    @ObservationIgnored private var phaseTask: Task<Void, Never>?
    @ObservationIgnored private var sessionID: UUID?

    func start() {
        guard phase == .idle, transcript.isEmpty else { return }
        let id = UUID()
        sessionID = id
        message = nil
        phase = .authorizing

        phaseTask = Task { [weak self] in
            guard let self else { return }
            await self.authorizeAndRecord(id: id)
        }
    }

    func stop() {
        guard phase == .recording else { return }
        phase = .finishing
        stopMicrophone()
        request?.endAudio()
        recognitionTask?.finish()

        phaseTask?.cancel()
        phaseTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled, let self else { return }
            self.complete(message: self.transcript.isEmpty
                ? "Es wurde kein Text erkannt. Du kannst erneut diktieren."
                : "Du kannst den bisher erkannten Text übernehmen.")
        }
    }

    func reset() {
        complete()
        transcript = ""
    }

    private func authorizeAndRecord(id: UUID) async {
        guard await Self.speechPermission(), sessionID == id else {
            if sessionID == id {
                complete(message: "Erlaube Daymark die Spracherkennung in den Systemeinstellungen unter Datenschutz & Sicherheit.")
            }
            return
        }

        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "de-DE")),
              recognizer.supportsOnDeviceRecognition, recognizer.isAvailable else {
            complete(message: "Lokale Spracherkennung auf Deutsch ist auf diesem Mac gerade nicht verfügbar.")
            return
        }

        guard await AVCaptureDevice.requestAccess(for: .audio), sessionID == id else {
            if sessionID == id {
                complete(message: "Erlaube Daymark den Mikrofonzugriff in den Systemeinstellungen unter Datenschutz & Sicherheit.")
            }
            return
        }

        let engine = AVAudioEngine()
        let input = engine.inputNode
        let hardwareFormat = input.inputFormat(forBus: 0)
        let tapFormat = input.outputFormat(forBus: 0)
        guard hardwareFormat.sampleRate > 0, hardwareFormat.channelCount > 0,
              tapFormat.sampleRate > 0, tapFormat.channelCount > 0 else {
            complete(message: "Es ist kein Mikrofon verfügbar. Prüfe das Eingabegerät in den Systemeinstellungen.")
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.taskHint = .dictation

        self.recognizer = recognizer
        self.request = request
        self.engine = engine
        Self.installTap(on: input, format: tapFormat, request: request)

        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal == true
            let failed = error != nil

            DispatchQueue.main.async { [weak self] in
                self?.receive(text: text, isFinal: isFinal, failed: failed, id: id)
            }
        }

        do {
            engine.prepare()
            try engine.start()
        } catch {
            complete(message: "Das Mikrofon konnte nicht gestartet werden. Prüfe das Eingabegerät und versuche es erneut.")
            return
        }

        phase = .recording
        phaseTask = Task { [weak self] in
            // End cleanly before Speech reaches its documented one-minute limit.
            try? await Task.sleep(for: .seconds(55))
            guard !Task.isCancelled else { return }
            self?.stop()
        }
    }

    private func receive(text: String?, isFinal: Bool, failed: Bool, id: UUID) {
        guard sessionID == id else { return }
        if let text, !text.isEmpty { transcript = text }

        if isFinal {
            complete(message: transcript.isEmpty ? "Es wurde kein Text erkannt." : nil)
        } else if failed {
            complete(message: transcript.isEmpty
                ? "Die Spracherkennung wurde unterbrochen. Versuche es erneut."
                : "Die Spracherkennung wurde unterbrochen. Du kannst den bisher erkannten Text übernehmen.")
        }
    }

    private func stopMicrophone() {
        guard let engine else { return }
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        self.engine = nil
    }

    private func complete(message: String? = nil) {
        sessionID = nil
        phaseTask?.cancel()
        phaseTask = nil
        stopMicrophone()
        if phase == .recording { request?.endAudio() }
        recognitionTask?.cancel()
        recognitionTask = nil
        request = nil
        recognizer = nil
        phase = .idle
        self.message = message
    }

    nonisolated private static func installTap(
        on input: AVAudioInputNode,
        format: AVAudioFormat,
        request: SFSpeechAudioBufferRecognitionRequest
    ) {
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
    }

    private static func speechPermission() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }
}
