import SwiftUI
import AVFoundation
import Carbon

@MainActor
final class Dictation: NSObject, ObservableObject {
    static let shared = Dictation()
    private let learning = LearningSession()
    @Published var lastLearned: Rule?
    @Published var autoLearn = UserDefaults.standard.object(forKey:"learnEdits") as? Bool ?? true {
        didSet {
            if !autoLearn { learning.stop() }
            UserDefaults.standard.set(autoLearn,forKey:"learnEdits")
        }
    }

    func undoLearned() {
        learning.stop()
        guard let item = lastLearned else { return }
        rules.removeAll { $0 == item }
        lastLearned = nil
    }

    private func observeEdits(_ inserted:String, _ sample:@escaping ()->LearningSample?) {
        guard autoLearn else { return }
        learning.start(original:inserted,sample:sample) { [weak self] item in
            guard let self, self.autoLearn, Learning.canSave(item,rules:self.rules) else { return }
            self.rules.append(item)
            self.lastLearned = item
            self.notch.learned()
        }
    }

    @Published var recording = false
    @Published var busy = false
    @Published var status = "Ready to dictate"
    @Published var transcript = ""
    @Published var original = ""
    @Published var seconds = 0
    @Published var shortcutAvailable = true
    @Published var level: Double = 0
    @Published var needsUnlock = false
    @Published var cloud = UserDefaults.standard.bool(forKey:"groq") {
        didSet { UserDefaults.standard.set(cloud,forKey:"groq") }
    }
    @Published var nearbyHints = UserDefaults.standard.bool(forKey:"nearbyHints") {
        didSet { UserDefaults.standard.set(nearbyHints,forKey:"nearbyHints") }
    }
    @Published var smart = UserDefaults.standard.object(forKey:"smart") as? Bool ?? true {
        didSet { UserDefaults.standard.set(smart,forKey:"smart") }
    }
    @Published var copyFallback = UserDefaults.standard.object(forKey:"copyFallback") as? Bool ?? true {
        didSet { UserDefaults.standard.set(copyFallback,forKey:"copyFallback") }
    }
    @Published var language = UserDefaults.standard.string(forKey:"language") ?? "en" {
        didSet { UserDefaults.standard.set(language,forKey:"language") }
    }
    @Published var rules: [Rule] = LocalStore.read("rules",fallback:[]) {
        didSet { LocalStore.save(rules,as:"rules") }
    }
    @Published var tone = Tone(rawValue:UserDefaults.standard.string(forKey:"tone") ?? "") ?? .automatic {
        didSet { UserDefaults.standard.set(tone.rawValue,forKey:"tone") }
    }
    @Published var saveHistory = UserDefaults.standard.bool(forKey:"keepHistory") {
        didSet {
            UserDefaults.standard.set(saveHistory,forKey:"keepHistory")
            if saveHistory { LocalStore.save(entries,as:"entries") }
            else { UserDefaults.standard.removeObject(forKey:"entries") }
        }
    }
    @Published var entries: [Entry] = UserDefaults.standard.bool(forKey:"keepHistory") ? LocalStore.read("entries",fallback:[]) : [] {
        didSet { if saveHistory { LocalStore.save(entries,as:"entries") } }
    }
    @Published var micAllowed = AVCaptureDevice.authorizationStatus(for:.audio) == .authorized
    private var insertRequested = false
    private var destination = "TinyFlow"
    func refreshMic() { micAllowed = AVCaptureDevice.authorizationStatus(for:.audio) == .authorized }
    func allowMic() {
        if AVCaptureDevice.authorizationStatus(for:.audio) == .notDetermined {
            Task { _ = await AVCaptureDevice.requestAccess(for:.audio); refreshMic() }
        } else {
            NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
        }
    }
    func remove(_ id: UUID?) {
        if let id { entries.removeAll { $0.id == id } } else { entries.removeAll() }
        original = entries.first?.raw ?? ""
        transcript = entries.first?.text ?? ""
        status = "Ready to dictate"
    }
    let fn = FnMonitor()
    @Published var pasteAllowed = AXIsProcessTrusted()
    @Published var fnDown = false
    private var pending: UUID?
    private var hotKey: EventHotKeyRef?
    private let engine = Engine()
    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    let notch = Notch()

    func register() {
        fn.register()
        if cloud { needsUnlock = Vault.read() == nil }
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _,_,_ in
            Task { @MainActor in Dictation.shared.toggle(global:true) }
            return noErr
        },1,&type,nil,nil)
        let id = EventHotKeyID(signature:0x54464C57,id:1)
        shortcutAvailable = installed == noErr && RegisterEventHotKey(UInt32(kVK_Space),UInt32(controlKey | optionKey),id,GetApplicationEventTarget(),0,&hotKey) == noErr
    }

    func toggle(global: Bool = false, mode: FnGesture.Mode? = nil) {
        if recording { finish(); return }
        guard !busy else { return }
        learning.stop()
        if mode == nil { fn.reset() }
        let request = UUID()
        pending = request
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        insertRequested = global
        destination = global && front != getpid() ? "Dictation" : "TinyFlow"
        busy = true
        Task {
            let allowed = await AVCaptureDevice.requestAccess(for:.audio)
            micAllowed = allowed
            guard pending == request else { return }
            pending = nil
            guard allowed else {
                fn.reset()
                busy = false
                status = "Allow Microphone access in System Settings"
                notch.alert(status)
                return
            }
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
            do {
                let mic = try AVAudioRecorder(url:file, settings:[
                    AVFormatIDKey:kAudioFormatLinearPCM, AVSampleRateKey:16000.0,
                    AVNumberOfChannelsKey:1, AVLinearPCMBitDepthKey:16,
                    AVLinearPCMIsFloatKey:false, AVLinearPCMIsBigEndianKey:false])
                mic.isMeteringEnabled = true
                guard mic.record() else { throw SpeechError.audio }
                recorder = mic
                Task(priority:.userInitiated) { await engine.prepare(paragraphs:smart) }
                seconds = 0
                busy = false
                recording = true
                switch mode {
                case .handsFree: status = "Tap Fn to stop"
                case .hold: status = "Release Fn"
                case nil: status = "Listening"
                }
                notch.present(status)
                timer = Timer.scheduledTimer(withTimeInterval:0.08,repeats:true) { _ in
                    Task { @MainActor in Dictation.shared.tick() }
                }
            } catch {
                try? FileManager.default.removeItem(at:file)
                busy = false
                fn.reset()
                status = "Couldn’t record. Check your input device."
                notch.alert(status)
            }
        }
    }
    private func tick() {
        guard let recorder, recording else { return }
        seconds = Int(recorder.currentTime)
        recorder.updateMeters()
        level = max(0,min(1,(Double(recorder.averagePower(forChannel:0))+54)/48))
        notch.meter(level,seconds:seconds)
        if seconds >= 300 || !recorder.isRecording { finish() }
    }
    func finish(cancel: Bool = false) {
        fn.reset()
        if pending != nil {
            pending = nil
            busy = false
            status = "Ready to dictate"
        }
        guard let mic = recorder else { return }
        timer?.invalidate()
        let duration = mic.currentTime
        mic.stop()
        recorder = nil
        recording = false
        level = 0
        let file = mic.url
        if cancel {
            try? FileManager.default.removeItem(at:file)
            status = "Discarded"
            notch.end(status,discard:true)
            return
        }
        busy = true
        status = "Transcribing"
        notch.processing("Transcribing…")
        let clipboardRevision = NSPasteboard.general.changeCount
        let shouldInsert = insertRequested
        let releaseRevision = fn.inputRevision
        // Bind to the box under the pointer at release, before any network delay.
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? getpid()
        let point = CGEvent(source:nil)?.location
        let receiver = shouldInsert ? TextTarget.capture(front:front,point:point) : nil
        if let receiver {
            destination = NSRunningApplication(processIdentifier:receiver.pid)?.localizedName ?? "Dictation"
        }
        let useSmart = smart
        let lang = language
        let polish = cloud && !needsUnlock
        let targetID = receiver.flatMap { NSRunningApplication(processIdentifier:$0.pid)?.bundleIdentifier }
        let style = tone.resolved(for:targetID)
        let savedRules = rules
        let nearby = nearbyHints ? (receiver?.spellingHints() ?? []) : []
        Task {
            var failed = true
            defer {
                busy = false
                notch.end(status,failed:failed)
            }
            do {
                let raw = try await engine.transcribe(file,language:lang,hints:Intelligence.vocabulary(savedRules,language:lang,nearby:nearby),nearby:nearby,paragraphs:useSmart && style != .technical)
                try? FileManager.default.removeItem(at:file)
                guard !raw.isEmpty else { status = "No speech detected"; return }
                var edited: String?
                let local = useSmart ? Intelligence.local(raw,language:lang) : raw
                let snippet = Rule.expand(raw,rules:savedRules) ?? Rule.expand(local,rules:savedRules)
                if polish && snippet == nil && local.contains(where:{ $0.isLetter }) {
                    status = "Cleaning up with Groq"
                    notch.processing("Cleaning up with Groq…")
                    let candidate = await Groq.clean(local,tone:style,language:lang)
                    edited = Intelligence.accepted(candidate,for:local,rules:savedRules)
                    needsUnlock = Vault.locked
                }
                failed = false
                original = raw
                transcript = snippet ?? Rule.correct(edited ?? local,rules:savedRules)
                entries = Array(([Entry(text:transcript,raw:raw,duration:duration,app:destination)] + entries).prefix(100))
                let fallback = polish && snippet == nil && edited == nil
                status = fallback ? "Used local text" : "Transcript ready"
                if shouldInsert {
                    guard fn.inputRevision.mayDeliver(since:releaseRevision) else {
                        status = "Input changed · Saved in History"
                        failed = true
                        return
                    }
                    let join = useSmart && lang == "en" && style != .technical && snippet == nil
                    let outcome: Delivery
                    if let receiver, autoLearn, snippet == nil {
                        outcome = await receiver.insert(transcript,join:join) { inserted,sample in self.observeEdits(inserted,sample) }
                    } else {
                        outcome = await receiver?.insert(transcript,join:join) ?? .blocked
                    }
                    if outcome != .blocked {
                        failed = !outcome.sent
                        status = outcome.label
                    } else {
                        failed = true
                        let clipboard = NSPasteboard.general
                        pasteAllowed = AXIsProcessTrusted()
                        var copied = false
                        if copyFallback && !IsSecureEventInputEnabled() && clipboard.changeCount == clipboardRevision {
                            clipboard.clearContents()
                            copied = clipboard.setString(transcript,forType:.string)
                        }
                        if !pasteAllowed {
                            status = copied ? "Copied · Enable Accessibility" : "Saved · Enable Accessibility"
                        } else {
                            status = copied ? "Copied · Press ⌘V to paste" : "Text saved in History"
                        }
                    }
                }

            } catch {
                try? FileManager.default.removeItem(at:file)
                status = "Couldn’t transcribe this recording"
            }
        }
    }

    @Published var testResult = ""
    func testInsertion() {
        guard !busy, !recording, AXIsProcessTrusted() else { return }
        learning.stop()
        busy = true
        Task {
            defer { busy = false }
            for second in (1...5).reversed() {
                status = "Click a blank text box · " + String(second)
                testResult = status
                if second == 5 { notch.present(status,warning:true) }
                notch.processing(status)
                try? await Task.sleep(for:.seconds(1))
            }
            let front = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? getpid()
            let field = TextTarget.capture(front:front,point:CGEvent(source:nil)?.location)
            let outcome: Delivery
            if let field, front != getpid(), field.pid == front {
                outcome = await field.insert("TinyFlow is ready.")
            } else { outcome = .blocked }
            let success = outcome.sent
            status = outcome.label
            testResult = status
            notch.end(status,failed:!success)
        }
    }

    func revise(_ entry:Entry,to value:String,learn:Rule?) {
        guard let i = entries.firstIndex(where:{$0.id == entry.id}) else { return }
        entries[i].text = value
        if i == 0 { transcript = value }
        guard let learn else { return }
        if let index = rules.firstIndex(where:{!$0.snippet && $0.phrase.caseInsensitiveCompare(learn.phrase) == .orderedSame}) {
            rules[index].output = learn.output
        } else { rules.append(learn) }
    }

    func copyText(_ value: String? = nil) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value ?? transcript,forType:.string)
        status = "Copied"
    }

    @Published var page = Page.home
    func unlock() {
        needsUnlock = Vault.read(retry:true) == nil
    }
    var typingPermission: String {
        if #available(macOS 27.3, *) { return "Accessibility" }
        if #available(macOS 27, *) { return "Device Control and Data Access" }
        return "Accessibility"
    }

    func openAccess() {
        if !AXIsProcessTrusted() {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
        }
        NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility")!)
    }
    func showWindow(settings: Bool = false) {
        page = settings ? .settings : .home
        NSApp.activate(ignoringOtherApps:true)
        NSApp.windows.first(where: { $0.title == "TinyFlow" })?.makeKeyAndOrderFront(nil)
    }
}
