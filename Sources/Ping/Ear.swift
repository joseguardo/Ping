import AVFoundation
import Speech

/// Idioma del dictado. En automático se transcribe en los dos y se queda el que mejor encaja.
enum Tongue: String, CaseIterable { case auto, es, en
    var locale: Locale { Locale(identifier: self == .es ? "es-ES" : "en-US") }
    var other: Tongue { self == .es ? .en : .es }
}
enum EarError: Error { case bare, asked, microphone, speech, silent, missing(Tongue), failed }

/// Quien escucha. Las pruebas ponen uno que no usa el micrófono.
@MainActor protocol Listener: AnyObject {
    /// `first` es el idioma con el que se enseña el texto mientras se habla. Con `both` se compara con el otro al parar.
    func start(_ first: Tongue, both: Bool, hints: [String], heard: @escaping @MainActor (String) -> Void, failed: @escaping @MainActor (EarError) -> Void)
    func stop(_ done: @escaping @MainActor (String, Tongue) -> Void)
    func cancel()
}

/// Una transcripción en un idioma, siempre dentro del Mac.
@MainActor final class Take {
    let lang: Tongue, born = Date()
    private let request = SFSpeechAudioBufferRecognitionRequest(), recognizer: SFSpeechRecognizer
    private var task: SFSpeechRecognitionTask?, parts: [String] = [], now = "", sure: [Float] = []
    private(set) var over = false
    private var changed: (@MainActor () -> Void)?, ended: (@MainActor () -> Void)?
    var text: String { (parts + [now]).filter { !$0.isEmpty }.joined(separator: " ") }
    /// De 0 a 1. En el idioma equivocado sale muy baja.
    var confidence: Float { sure.isEmpty ? 0 : sure.reduce(0, +) / Float(sure.count) }

    static func ready(_ l: Tongue) -> Bool { SFSpeechRecognizer(locale: l.locale)?.supportsOnDeviceRecognition == true }
    init?(_ l: Tongue, hints: [String], after: Take? = nil, changed: @escaping @MainActor () -> Void) {
        guard let r = SFSpeechRecognizer(locale: l.locale), r.supportsOnDeviceRecognition else { return nil }
        lang = l; recognizer = r; self.changed = changed
        if let after { parts = [after.text].filter { !$0.isEmpty }; sure = after.sure }
        request.requiresOnDeviceRecognition = true; request.shouldReportPartialResults = true; request.addsPunctuation = true
        request.contextualStrings = hints
        task = r.recognitionTask(with: request) { @Sendable [weak self] res, err in
            let t = res?.bestTranscription.formattedString, c = res?.bestTranscription.segments.map(\.confidence) ?? []
            let closed = res?.isFinal == true || res?.speechRecognitionMetadata != nil, last = res?.isFinal == true || err != nil
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.got(t, c, closed, last) } }
        }
    }
    /// Tras una pausa el texto vuelve a empezar: cada tramo cerrado se guarda aparte.
    private func got(_ t: String?, _ c: [Float], _ closed: Bool, _ last: Bool) {
        guard !over else { return }
        if let t {
            if !closed { now = t } else {
                if !t.isEmpty, !(now.isEmpty && parts.last == t) { parts.append(t); sure += c }
                now = ""
            }
        }
        if last { over = true }
        changed?()
        if last { ended?(); ended = nil }
    }
    func feed(_ b: AVAudioPCMBuffer) { request.append(b) }
    var inlet: SFSpeechAudioBufferRecognitionRequest { request }
    /// Cierra el audio y espera el resultado; si no llega a tiempo vale lo que haya.
    func end(within s: Double, _ done: @escaping @MainActor () -> Void) {
        if over { return done() }
        ended = done; request.endAudio()
        DispatchQueue.main.asyncAfter(deadline: .now() + s) { [weak self] in
            guard let self, !over else { return }
            over = true; task?.cancel(); ended?(); ended = nil
        }
    }
    func drop() { over = true; changed = nil; ended = nil; task?.cancel() }
}

/// Lo que comparten el hilo del audio y el principal: a quién va cada trozo y, en automático, la copia en memoria.
final class Tape: @unchecked Sendable {
    private let lock = NSLock()
    private var to: SFSpeechAudioBufferRecognitionRequest?, kept: [AVAudioPCMBuffer] = [], keep: Bool
    static let format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true)!
    init(keep: Bool) { self.keep = keep }
    func send(to r: SFSpeechAudioBufferRecognitionRequest?) { lock.lock(); to = r; lock.unlock() }
    func add(_ b: AVAudioPCMBuffer) { lock.lock(); to?.append(b); if keep { kept.append(b) }; lock.unlock() }
    var all: [AVAudioPCMBuffer] { lock.lock(); defer { lock.unlock() }; return kept }
    var seconds: Double { all.reduce(0) { $0 + Double($1.frameLength) } / Self.format.sampleRate }
}

@MainActor final class Ear: Listener {
    private var engine: AVAudioEngine?, take: Take?, second: Take?, tape = Tape(keep: false)
    private var both = false, hints: [String] = [], watch: Any?, turn = 0
    private var heard: (@MainActor (String) -> Void)?, failed: (@MainActor (EarError) -> Void)?
    /// Por encima de esto el idioma es el bueno y no hace falta probar el otro.
    static let sure: Float = 0.85

    /// Nil: hay permiso. Si aún no se ha preguntado, lo pide.
    private func permission(_ asked: @escaping @MainActor (EarError) -> Void) -> EarError? {
        // Sin estos textos, macOS cierra la app al pedir el permiso: pasa al ejecutar el binario suelto.
        for k in ["NSMicrophoneUsageDescription", "NSSpeechRecognitionUsageDescription"] where Bundle.main.object(forInfoDictionaryKey: k) == nil { return .bare }
        let m = AVCaptureDevice.authorizationStatus(for: .audio), v = SFSpeechRecognizer.authorizationStatus()
        if m == .denied || m == .restricted { return .microphone }
        if v == .denied || v == .restricted { return .speech }
        if m == .authorized, v == .authorized { return nil }
        AVCaptureDevice.requestAccess(for: .audio) { @Sendable ok in
            guard ok else { DispatchQueue.main.async { MainActor.assumeIsolated { asked(.microphone) } }; return }
            SFSpeechRecognizer.requestAuthorization { @Sendable s in DispatchQueue.main.async { MainActor.assumeIsolated { asked(s == .authorized ? .asked : .speech) } } }
        }
        return .silent
    }
    func start(_ first: Tongue, both: Bool, hints: [String], heard: @escaping @MainActor (String) -> Void, failed: @escaping @MainActor (EarError) -> Void) {
        cancel()
        if let e = permission(failed) { return failed(e) }
        open(first, both: both, hints: hints, heard: heard, failed: failed)
        guard take != nil else { return }
        let e = AVAudioEngine(); engine = e
        guard plug(e) else { cancel(); return failed(.failed) }
        // Al conectar o quitar unos auriculares cambia el micrófono: se sigue con el nuevo.
        watch = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: e, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let e = self.engine, !e.isRunning else { return }
                e.inputNode.removeTap(onBus: 0)
                if !self.plug(e) { let f = self.failed; self.cancel(); f?(.failed) }
            }
        }
    }
    /// Prepara la transcripción sin abrir el micrófono.
    func open(_ first: Tongue, both: Bool, hints: [String], heard: @escaping @MainActor (String) -> Void, failed: @escaping @MainActor (EarError) -> Void) {
        let l = both && !Take.ready(first) ? first.other : first
        self.both = both && Take.ready(l.other); self.hints = hints; self.heard = heard; self.failed = failed
        tape = Tape(keep: self.both)
        if !listen(l, after: nil) { failed(.missing(first)) }
    }
    func feed(_ b: AVAudioPCMBuffer) { tape.add(b) }
    private func listen(_ l: Tongue, after: Take?) -> Bool {
        take = Take(l, hints: hints, after: after) { [weak self] in
            guard let self, let t = take else { return }
            heard?(t.text)
            // Un silencio largo puede cerrar la transcripción sin haber parado: se abre otra que continúa.
            guard t.over, engine != nil else { return }
            if t.born.timeIntervalSinceNow > -1 || !listen(t.lang, after: t) { let f = failed; cancel(); f?(.failed) }
        }
        tape.send(to: take?.inlet); return take != nil
    }
    private func plug(_ e: AVAudioEngine) -> Bool {
        let f = e.inputNode.outputFormat(forBus: 0), tape = tape
        guard f.sampleRate > 0, f.channelCount > 0, let c = AVAudioConverter(from: f, to: Tape.format) else { return false }
        e.inputNode.installTap(onBus: 0, bufferSize: 2048, format: f) { @Sendable b, _ in
            guard let o = AVAudioPCMBuffer(pcmFormat: Tape.format, frameCapacity: AVAudioFrameCount(Double(b.frameLength) * 16000 / b.format.sampleRate) + 64) else { return }
            nonisolated(unsafe) var given = false   // solo se usa dentro de esta llamada
            c.convert(to: o, error: nil) { _, s in
                if given { s.pointee = .noDataNow; return nil }
                given = true; s.pointee = .haveData; return b
            }
            if o.frameLength > 0 { tape.add(o) }
        }
        e.prepare()
        do { try e.start(); return true } catch { e.inputNode.removeTap(onBus: 0); return false }
    }
    private func unplug() {
        if let watch { NotificationCenter.default.removeObserver(watch) }; watch = nil
        if let engine { engine.inputNode.removeTap(onBus: 0); engine.stop() }; engine = nil
    }
    func stop(_ done: @escaping @MainActor (String, Tongue) -> Void) {
        unplug(); tape.send(to: nil)
        guard let a = take else { return done("", .es) }
        let id = turn
        a.end(within: 3) { [weak self] in
            guard let self, id == turn else { return }
            let audio = tape.all
            guard both, a.confidence < Self.sure, !audio.isEmpty, let b = Take(a.lang.other, hints: hints, changed: {}) else { cancel(); return done(a.text, a.lang) }
            second = b; audio.forEach(b.feed)
            b.end(within: 4 + tape.seconds / 4) { [weak self] in
                guard let self, id == turn else { return }
                let w = b.confidence > a.confidence && !b.text.isEmpty ? b : a
                cancel(); done(w.text, w.lang)
            }
        }
    }
    func cancel() {
        turn += 1; unplug(); tape.send(to: nil); tape = Tape(keep: false)
        take?.drop(); second?.drop(); take = nil; second = nil; heard = nil; failed = nil
    }
}
