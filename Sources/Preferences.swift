import SwiftUI
import ServiceManagement

struct CopyButton: View {
    let state: Dictation
    let text: String
    @State private var copied = false
    var body: some View {
        Button {
            state.copyText(text)
            copied = true
            DispatchQueue.main.asyncAfter(deadline:.now()+1.3) { copied = false }
        } label: {
            Image(systemName:copied ? "checkmark" : "doc.on.doc").foregroundStyle(pine)
        }.buttonStyle(.plain).help(copied ? "Copied" : "Copy text")
    }
}

struct EntryDetail: View {
    @ObservedObject var state: Dictation
    let entry: Entry
    @Environment(\.dismiss) var dismiss
    @State private var raw = false
    @State private var draft = ""
    @State private var learn = false
    var body: some View {
        let value = draft.trimmingCharacters(in:.whitespacesAndNewlines)
        let suggestion = Intelligence.suggestion(from:entry.text,to:value)
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Text(entry.app).font(.title2.bold())
                Spacer()
                CopyButton(state:state,text:raw ? entry.raw : value)
            }
            Text("Edit the text here. Change one name or phrase at a time to teach TinyFlow a correction.").foregroundStyle(muted)
            if raw {
                ScrollView {
                    Text(entry.raw).font(.system(size:16)).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)
                }.frame(maxHeight:.infinity)
            } else {
                TextEditor(text:$draft).font(.system(size:16)).padding(10).background(.white,in:RoundedRectangle(cornerRadius:10))
                    .onChange(of:draft) { _,_ in learn = false }
            }
            if let suggestion, !raw {
                Toggle("Remember “" + suggestion.phrase + "” → “" + suggestion.output + "”",isOn:$learn)
                    .help("Updates your local dictionary and biases future recognition.")
            }
            HStack {
                Toggle("Show original",isOn:$raw)
                if !raw && state.smart {
                    Button("Clean again") { draft = Rule.correct(Intelligence.local(entry.raw,language:state.language),rules:state.rules) }
                        .help("Apply local cleanup and current dictionary to the original")
                }
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    state.revise(entry,to:value,learn:learn ? suggestion : nil)
                    dismiss()
                }.disabled(raw || value.isEmpty || value == entry.text)
            }
        }.padding(24).frame(width:565,height:415).background(paper)
         .onAppear { draft = entry.text }
    }
}

struct RuleEditor: View {
    @ObservedObject var state: Dictation
    @State var rule: Rule
    @Environment(\.dismiss) var dismiss
    var body: some View {
        let phrase = rule.phrase.trimmingCharacters(in:.whitespacesAndNewlines)
        let output = rule.output.trimmingCharacters(in:.whitespacesAndNewlines)
        let draft = Rule(id:rule.id,phrase:phrase,output:output,snippet:rule.snippet)
        let duplicate = state.rules.contains(where:draft.duplicates)
        let invalid = draft.hintOnly
            ? output.count > 48 || output.rangeOfCharacter(from:.letters) == nil
            : phrase.rangeOfCharacter(from:.alphanumerics) == nil
        VStack(alignment:.leading,spacing:14) {
            Text(rule.snippet ? "Voice snippet" : "Dictionary entry").font(.title2.bold())
            if rule.snippet {
                Text("Spoken shortcut")
                TextField("My sign off",text:$rule.phrase).textFieldStyle(.roundedBorder)
                Text("Insert this text")
                TextEditor(text:$rule.output).font(.body).frame(height:105).border(line)
            } else {
                Text("Preferred spelling")
                TextField("TinyFlow",text:$rule.output).textFieldStyle(.roundedBorder)
                Text("Replace this phrase (optional)")
                TextField("tiny flow",text:$rule.phrase).textFieldStyle(.roundedBorder)
                Text(draft.hintOnly ? "Leave the phrase blank to guide recognition without forcing a replacement. Use up to 48 characters." : "TinyFlow will replace this phrase wherever it appears as whole words.")
                    .foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
            }
            if duplicate { Text("This entry already exists.").foregroundStyle(.red) }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    if let index = state.rules.firstIndex(where:{ $0.id == rule.id }) { state.rules[index] = draft }
                    else { state.rules.append(draft) }
                    dismiss()
                }.keyboardShortcut(.defaultAction).disabled(duplicate || output.isEmpty || invalid)
            }
        }.padding(26).frame(width:430).background(paper)
    }
}

struct Preferences: View {
    @ObservedObject var state: Dictation
    @AppStorage("cueEnabled") private var sounds = true
    @AppStorage("cueVolume") private var volume = 0.40
    @AppStorage("bottomPill") private var bottom = false
    @State private var login = SMAppService.mainApp.status
    @State private var loginError = false
    @State private var hasKey = false
    @State private var editingKey = false
    @State private var key = ""
    @State private var notice = ""
    func setting(_ title:String, detail:String, button:String, action:@escaping () -> Void) -> some View {
        HStack(spacing:16) {
            VStack(alignment:.leading,spacing:5) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
            }
            Spacer()
            Button(button,action:action).buttonStyle(Pill())
        }
    }
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            Toggle("Start at login",isOn:Binding(get:{login == .enabled || login == .requiresApproval},set:{ on in
                do {
                    if on { try SMAppService.mainApp.register() }
                    else { try SMAppService.mainApp.unregister() }
                    loginError = false
                } catch { loginError = true }
                login = SMAppService.mainApp.status
            })).toggleStyle(.switch)
            if login == .requiresApproval || loginError {
                Button("Review Login Items in System Settings") { SMAppService.openSystemSettingsLoginItems() }
            }
            Divider()
            setting("Microphone",detail:"Record during dictation.",button:state.micAllowed ? "Allowed ✓" : "Allow") { state.allowMic() }
            Divider()
            setting("Automatic typing",detail:state.pasteAllowed ? "Point at a text box when you release Fn, or leave the pointer off text boxes to use the active cursor." : "Enable TinyFlow in Privacy & Security → \(state.typingPermission). If the switch is already on, remove the old entry and add this copy.",button:state.pasteAllowed ? "Enabled ✓" : "Enable…") {
                state.openAccess()
            }
            if !state.pasteAllowed {
                Button("Show this copy in Finder") { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }
            } else {
                setting("Test typing",detail:state.testResult.isEmpty ? "Click a blank text box within 5 seconds. TinyFlow will type “TinyFlow is ready.”" : state.testResult,button:"Test typing") {
                    state.testInsertion()
                }.disabled(state.busy || state.recording)
            }
            Toggle("Copy text if insertion fails",isOn:$state.copyFallback).toggleStyle(.switch)
            Divider()
            setting(state.fnDown ? "Fn detected ✓" : "Fn / Globe key",detail:"Choose “Do Nothing” for the Globe key.",button:"Keyboard settings") {
                NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!)
            }
        }.sheetCard()
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Label("Recording indicator",systemImage:"waveform").font(.headline)
                Spacer()
                Picker("Position",selection:$bottom) {
                    Text("Notch").tag(false)
                    Text("Bottom").tag(true)
                }.labelsHidden().pickerStyle(.segmented).frame(width:165)
            }
            Divider()
            HStack {
                Toggle("Sound effects",isOn:$sounds).toggleStyle(.switch)
                Spacer()
                if sounds {
                    Image(systemName:"speaker.wave.2").foregroundStyle(muted)
                    Slider(value:$volume,in:0...1,step:0.05).frame(width:116).accessibilityLabel("Sound volume")
                    Text(volume.formatted(.percent.precision(.fractionLength(0)))).monospacedDigit().frame(width:38)
                }
            }
            HStack {
                Text("Preview without using the microphone.").foregroundStyle(muted)
                Spacer()
                Button { state.notch.demo() } label: { Label("Preview",systemImage:"play.fill") }.buttonStyle(Pill(dark:true))
            }
        }.sheetCard().disabled(state.busy || state.recording)
        VStack(alignment:.leading,spacing:13) {
            Toggle("Smart cleanup",isOn:$state.smart).toggleStyle(.switch).font(.headline)
            Text("Say “meet at four, no actually, make it six” or “bullet point” and “next bullet”. Try more offline examples in Writing style.").foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
            Divider()
            Text("Shortcuts").font(.headline)
            shortcut("Dictate and paste on release","Hold fn")
            shortcut("Hands-free dictation","fn  fn")
            shortcut("Finish hands-free dictation","Tap fn")
            if state.shortcutAvailable { shortcut("Start or stop dictation","⌃ ⌥ Space") }
        }.sheetCard()
        VStack(alignment:.leading,spacing:13) {
            Toggle("Clean up with Groq",isOn:Binding(get:{state.cloud},set:{ enabled in
                if enabled && !hasKey { notice = hasKey ? "Keychain access unavailable." : "Save your API key first."; return }
                state.cloud = enabled
                notice = ""
            })).toggleStyle(.switch).font(.headline).disabled(state.busy || state.recording)
            Text("Groq receives the transcript for editing. Audio stays on this Mac. Your API key is saved in Keychain.").foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
            if hasKey && state.needsUnlock && !editingKey {
                HStack {
                    Text("Using local text until you unlock Groq.").foregroundStyle(muted)
                    Spacer()
                    Button("Unlock Groq") {
                        state.unlock()
                        notice = state.needsUnlock ? "Keychain access unavailable." : "Groq unlocked."
                    }.buttonStyle(Pill(dark:true))
                }
            }
            if hasKey && !editingKey {
                HStack {
                    Label("API key saved in Keychain",systemImage:"checkmark.circle.fill").foregroundStyle(pine)
                    Spacer()
                    Button("Replace") { editingKey = true; notice = "" }
                    Button("Remove") {
                        if Vault.save("") {
                            state.cloud = false
                            key = ""
                            hasKey = false
                            notice = "Key removed."
                        } else { notice = "Couldn’t remove the key." }
                    }
                }
            } else {
                HStack {
                    SecureField(hasKey ? "Replacement API key" : "Groq API key",text:$key).textFieldStyle(.roundedBorder)
                    Button("Save") {
                        if Vault.save(key.trimmingCharacters(in:.whitespacesAndNewlines)) {
                            key = ""
                            state.needsUnlock = false
                            hasKey = true
                            editingKey = false
                            notice = ""
                        } else { notice = "Couldn’t save the key." }
                    }.disabled(key.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    if hasKey { Button("Cancel") { key = ""; editingKey = false } }
                }
            }
            HStack {
                Link("Get a Groq API key",destination:URL(string:"https://console.groq.com/keys")!)
                Spacer()
                Text(notice).foregroundStyle(muted)
            }
        }.sheetCard().onAppear {
            hasKey = Vault.configured
            if hasKey && state.cloud { state.needsUnlock = Vault.read() == nil }
        }
        Toggle("Save history on this Mac after quitting",isOn:$state.saveHistory).toggleStyle(.switch).sheetCard()
    }

    func shortcut(_ name:String,_ keys:String) -> some View {
        HStack {
            Text(name).foregroundStyle(muted)
            Spacer()
            Text(keys).font(.system(size:12,weight:.medium,design:.rounded)).padding(.horizontal,10).padding(.vertical,4)
                .background(paper,in:RoundedRectangle(cornerRadius:6)).overlay(RoundedRectangle(cornerRadius:6).stroke(line))
        }
    }
}
