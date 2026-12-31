import Cocoa
import Carbon

// Modifier state can be available even when the session event tap is not.
// Merge both sources before feeding the gesture state machine.
@MainActor final class FnMonitor {
    private(set) var inputRevision = InputRevision()
    private var local: Any?
    private var global: Any?
    private var poller: Timer?
    private var gesture = FnGesture()
    private var down = false
    private var downAt: TimeInterval = 0
    private var sawPhysical = false
    private var lastSignal: TimeInterval = 0
    private var lastPermissionCheck: TimeInterval = -10
    private var suspended = false
    private var ignoreUntilUp = false
    private let modifiers: CGEventFlags = [.maskCommand,.maskControl,.maskShift,.maskAlternate]

    func register() {
        local = NSEvent.addLocalMonitorForEvents(matching:[.flagsChanged,.keyDown,.leftMouseDown,.rightMouseDown,.otherMouseDown]) { event in
            MainActor.assumeIsolated { Dictation.shared.fn.event(event) }
            return event
        }
        let timer = Timer(timeInterval:0.025,repeats:true) { _ in
            MainActor.assumeIsolated { Dictation.shared.fn.poll() }
        }
        timer.tolerance = 0.005
        poller = timer
        RunLoop.main.add(timer,forMode:.common)
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self,selector:#selector(resetJoin),name:NSWorkspace.didActivateApplicationNotification,object:nil)
        for name in [NSWorkspace.willSleepNotification,NSWorkspace.sessionDidResignActiveNotification] {
            center.addObserver(self,selector:#selector(suspend),name:name,object:nil)
        }
        for name in [NSWorkspace.didWakeNotification,NSWorkspace.sessionDidBecomeActiveNotification] {
            center.addObserver(self,selector:#selector(resume),name:name,object:nil)
        }
        poll()
    }

    @objc private func resetJoin() {
        inputRevision.advance()
        TextTarget.clearJoin()
    }
    @objc private func suspend() {
        resetJoin()
        suspended = true
        if gesture.active { Dictation.shared.finish(cancel:true) }
        reset()
    }
    @objc private func resume() {
        suspended = false
        lastPermissionCheck = -10
        ignoreUntilUp = true
    }

    private func refresh() {
        let allowed = AXIsProcessTrusted()
        let state = Dictation.shared
        if state.pasteAllowed != allowed { state.pasteAllowed = allowed }
        if !allowed, let global {
            NSEvent.removeMonitor(global)
            self.global = nil
        }
        if allowed && global == nil {
            global = NSEvent.addGlobalMonitorForEvents(matching:[.flagsChanged,.keyDown,.leftMouseDown,.rightMouseDown,.otherMouseDown]) { event in
                MainActor.assumeIsolated { Dictation.shared.fn.event(event) }
            }
        }
    }

    private func event(_ event:NSEvent) {
        guard !suspended else { return }
        if event.type != .flagsChanged {
            resetJoin()
            guard event.type == .keyDown else { return }
            if gesture.active || gesture.pendingTap { apply(gesture.chord()) }
            return
        }
        guard event.keyCode == kVK_Function else {
            if !event.modifierFlags.intersection([.command,.control,.option,.shift]).isEmpty { apply(gesture.chord()) }
            return
        }
        let pressed = event.modifierFlags.contains(.function)
        if pressed && !event.modifierFlags.intersection([.command,.control,.option,.shift]).isEmpty {
            ignoreUntilUp = true
            return
        }
        edge(pressed,at:ProcessInfo.processInfo.systemUptime)
    }

    private func poll() {
        guard !suspended else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if now - lastPermissionCheck > 2 {
            lastPermissionCheck = now
            refresh()
        }
        let hid = CGEventSource.flagsState(.hidSystemState)
        let session = CGEventSource.flagsState(.combinedSessionState)
        let pressed = hid.contains(.maskSecondaryFn) || session.contains(.maskSecondaryFn)
            || NSEvent.modifierFlags.contains(.function)
            || CGEventSource.keyState(.hidSystemState,key:CGKeyCode(kVK_Function))
        if !pressed { ignoreUntilUp = false }
        if pressed && !hid.intersection(modifiers).isEmpty {
            if down { apply(gesture.chord()) }
            ignoreUntilUp = true
        }
        if pressed && !ignoreUntilUp {
            edge(true,at:now)
            sawPhysical = true
            lastSignal = now
        } else if down && ((sawPhysical && now-lastSignal >= 0.035) || now-downAt > 300) {
            edge(false,at:now)
        }
        if down && gesture.waiting && now-downAt >= FnGesture.holdDelay {
            apply(gesture.held())
        }
    }

    private func edge(_ value:Bool,at now:TimeInterval) {
        guard down != value, !(value && ignoreUntilUp) else { return }
        down = value
        sawPhysical = false
        let state = Dictation.shared
        state.fnDown = value
        if !gesture.active && (state.recording || state.busy) { gesture = FnGesture(); return }
        if value {
            downAt = now
            apply(gesture.press(at:now))
        } else {
            apply(gesture.release(at:now))
        }
    }

    func reset() {
        gesture = FnGesture()
        if down { ignoreUntilUp = true }
        down = false
        Dictation.shared.fnDown = false
    }

    private func apply(_ action: FnGesture.Action?) {
        switch action {
        case .start(let mode): Dictation.shared.toggle(global:true,mode:mode)
        case .finish: Dictation.shared.finish()
        case .discard: Dictation.shared.finish(cancel:true)
        case nil: break
        }
    }
}
