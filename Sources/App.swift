import SwiftUI
import ApplicationServices

let mint = Color(red:0.47,green:0.94,blue:0.76)
let ink = Color(red:0.065,green:0.085,blue:0.10)

struct Wave: View {
    var power: Double
    var body: some View {
        HStack(spacing:3) {
            ForEach(0..<7,id:\.self) { i in
                Capsule().frame(width:3,height:4+[4,13,22,10,18,9,4][i]*power)
            }
        }.animation(.easeOut(duration:0.08),value:power)
    }
}

@MainActor final class Delegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    func applicationDidFinishLaunching(_ notification:Notification) {
        window = NSWindow(contentRect:NSRect(x:0,y:0,width:1010,height:690),styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.title = "TinyFlow"
        window.isReleasedWhenClosed = false
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.minSize = NSSize(width:840,height:600)
        window.appearance = NSAppearance(named:.aqua)
        window.contentView = NSHostingView(rootView:Home(state:.shared))
        window.center()
        window.isRestorable = false
        let state = Dictation.shared
        state.register()
        state.transcript = state.entries.first?.text ?? ""
        state.original = state.entries.first?.raw ?? ""
        let defaults = UserDefaults.standard
        let existing = defaults.bool(forKey:"welcomed") || defaults.object(forKey:"groq") != nil || defaults.object(forKey:"keepHistory") != nil
        defaults.set(true,forKey:"welcomed")
        if !existing { state.showWindow(settings:true) }
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool) -> Bool {
        Dictation.shared.showWindow()
        return false
    }
    func applicationWillTerminate(_ notification:Notification) { Dictation.shared.finish(cancel:true) }
}

@main struct TinyFlow: App {
    @NSApplicationDelegateAdaptor(Delegate.self) var delegate
    @ObservedObject var state = Dictation.shared
    var body: some Scene {
        MenuBarExtra {
            Text("Hold Fn or double-tap for hands-free")
            if state.shortcutAvailable { Text("Toggle dictation    ⌃ ⌥ Space") }
            Divider()
            if state.needsUnlock && state.cloud {
                Button("Unlock Groq…") { state.unlock() }
            }
            if !state.pasteAllowed {
                Button("Enable automatic typing…") { state.openAccess() }
            }
            if let item = state.lastLearned, state.rules.contains(item) {
                Button("Undo last dictionary correction") { state.undoLearned() }
            }
            Button("Personal dictionary…") {
                state.showWindow()
                state.page = .dictionary
            }
            Button("Open TinyFlow") { state.showWindow() }
            Button(state.recording ? "Stop dictation" : "Start dictation") { state.toggle(global:true) }.disabled(state.busy)
            if state.recording { Button("Discard recording") { state.finish(cancel:true) } }
            Button("Copy latest transcript") { state.copyText() }.disabled(state.transcript.isEmpty)
            Divider()
            Button("Settings…") { state.showWindow(settings:true) }.keyboardShortcut(",")
            Button("Preview notch and sounds") { state.notch.demo() }.disabled(state.busy || state.recording)
            Divider()
            Button("Quit TinyFlow") { NSApp.terminate(nil) }.keyboardShortcut("q")
        } label: {
            Image(systemName:state.recording ? "record.circle.fill" : state.pasteAllowed ? "waveform" : "waveform.badge.exclamationmark")
                .accessibilityLabel(state.pasteAllowed ? "TinyFlow" : "TinyFlow, automatic typing disabled")
        }
    }
}
