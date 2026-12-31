import SwiftUI

let paper = Color(red:0.989,green:0.987,blue:0.974)
let muted = Color(red:0.36,green:0.39,blue:0.38)
let pine = Color(red:0.04,green:0.32,blue:0.25)
let sea = Color(red:0.84,green:0.95,blue:0.89)
let line = Color.black.opacity(0.09)

enum Page: String, CaseIterable {
    case home = "Home", history = "History", dictionary = "Dictionary", snippets = "Snippets", style = "Writing style", settings = "Settings"
    var symbol: String {
        switch self {
        case .home: return "house"
        case .history: return "clock.arrow.circlepath"
        case .dictionary: return "book.closed"
        case .snippets: return "text.quote"
        case .style: return "wand.and.stars"
        case .settings: return "gearshape"
        }
    }
}

struct Pill: ButtonStyle {
    var dark = false
    func makeBody(configuration:Configuration) -> some View {
        configuration.label.font(.system(size:13,weight:.medium)).padding(.horizontal,15).frame(height:34)
            .foregroundStyle(dark ? .white : ink)
            .background(dark ? ink : .white,in:Capsule())
            .overlay(Capsule().stroke(line)).opacity(configuration.isPressed ? 0.65 : 1)
    }
}

extension View {
    func sheetCard(_ padding: CGFloat = 18) -> some View {
        self.padding(padding).frame(maxWidth:.infinity,alignment:.leading)
            .background(.white,in:RoundedRectangle(cornerRadius:16))
            .overlay(RoundedRectangle(cornerRadius:16).stroke(line))
    }
}

struct Ripples: View {
    var level: Double
    var body: some View {
        Canvas { ctx,size in
            let w = size.width, h = size.height
            for i in 0..<36 {
                let t = CGFloat(i)/35
                var path = Path()
                path.move(to:CGPoint(x:-10,y:h*(1.05+t*0.35)))
                path.addCurve(to:CGPoint(x:w*1.1,y:h*(0.24+t*0.84)),
                    control1:CGPoint(x:w*0.58,y:h*(1.2-1.55*t-level*0.3)),
                    control2:CGPoint(x:w*0.54,y:h*(-0.67+2.08*t+level*0.2)))
                ctx.stroke(path,with:.color(pine.opacity(0.22+0.41*t)),lineWidth:1.1)
            }
        }.allowsHitTesting(false)
    }
}

struct Home: View {
    @ObservedObject var state: Dictation
    private var page: Page {
        get { state.page }
        nonmutating set { state.page = newValue }
    }
    @State private var search = ""
    @State private var confirm = false
    @State private var editor: Rule?
    @State private var detail: Entry?
    @Environment(\.scenePhase) var phase
    var body: some View {
        HStack(spacing:0) {
            VStack(alignment:.leading,spacing:5) {
                HStack(spacing:10) {
                    Wave(power:0.9).foregroundStyle(pine)
                    Text("TinyFlow").font(.system(size:22,weight:.semibold,design:.rounded)).tracking(-0.8)
                }.padding(.leading,10).padding(.bottom,30)
                ForEach(Page.allCases,id:\.self) { item in
                    if item == .settings { Spacer() }
                    Button {
                        page = item
                        search = ""
                    } label: {
                        HStack(spacing:12) {
                            Image(systemName:item.symbol).frame(width:19)
                            Text(item.rawValue)
                            Spacer()
                        }.font(.system(size:14,weight:page == item ? .semibold : .regular))
                            .foregroundStyle(page == item ? pine : ink.opacity(0.8))
                            .padding(.horizontal,13).frame(height:39)
                            .background(page == item ? Color(red:0.86,green:0.91,blue:0.86) : .clear,in:RoundedRectangle(cornerRadius:10)).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                Divider().padding(.vertical,12)
                HStack(spacing:9) {
                    Circle().fill(state.recording ? .orange : pine).frame(width:8,height:8)
                    Text(state.recording || state.busy ? state.status : state.cloud ? (state.needsUnlock ? "Groq locked" : "Groq cleanup") : "On device")
                        .font(.system(size:13,weight:.medium))
                }.padding(.leading,12)
                Text("TinyASR   /   v0.8").font(.caption).foregroundStyle(muted).padding(.leading,29)
            }.padding(.horizontal,14).padding(.top,52).padding(.bottom,24)
                .frame(width:205).background(Color(red:0.952,green:0.951,blue:0.927))
            Divider()
            VStack(alignment:.leading,spacing:20) {
                HStack {
                    Text(page.rawValue).font(.system(size:34,weight:.medium,design:.serif)).tracking(-1)
                    Spacer()
                    if page == .dictionary || page == .snippets {
                        Button { editor = Rule(phrase:"",output:"",snippet:page == .snippets) } label: {
                            Label(page == .snippets ? "New snippet" : "Add word",systemImage:"plus")
                        }.buttonStyle(Pill(dark:true))
                    } else {
                        HStack(spacing:6) {
                            Image(systemName:"globe")
                            Picker("Language",selection:$state.language) {
                                Text("English").tag("en")
                                Text("Español").tag("es")
                                Text("Italiano").tag("it")
                                Text("Português").tag("pt")
                            }.labelsHidden().fixedSize().pickerStyle(.menu).disabled(state.recording || state.busy)
                        }.foregroundStyle(muted)
                    }
                }
                ScrollView {
                    VStack(alignment:.leading,spacing:20) {
                        switch page {
                        case .home: dashboard
                        case .history: history
                        case .dictionary,.snippets: rules
                        case .settings: Preferences(state:state)
                        case .style: styles
                        }
                    }.padding(2).padding(.bottom,28)
                }.scrollIndicators(.never).id(page)
            }.padding(.horizontal,36).padding(.top,43).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
        }.background(paper).foregroundStyle(ink).tint(pine).ignoresSafeArea().preferredColorScheme(.light)
            .sheet(item:$editor) { rule in RuleEditor(state:state,rule:rule) }
            .sheet(item:$detail) { entry in EntryDetail(state:state,entry:entry) }
            .onChange(of:phase) { _,_ in state.refreshMic() }
            .onChange(of:state.recording) { _,value in if value && NSApp.isActive { page = .home } }
            .alert("Clear all dictations?",isPresented:$confirm) {
                Button("Cancel",role:.cancel) {}
                Button("Clear history",role:.destructive) { state.remove(nil) }
            }
    }

    @ViewBuilder var dashboard: some View {
        if state.needsUnlock && state.cloud {
            HStack {
                Text("Dictation is running on this Mac.").foregroundStyle(muted)
                Spacer()
                Button("Unlock Groq") { state.unlock() }.buttonStyle(Pill())
            }.sheetCard(12)
        }
        VStack(alignment:.leading,spacing:11) {
            Text(state.recording ? "Listening…" : state.busy ? "One moment…" : "Speak your mind.")
                .font(.system(size:30,weight:.medium,design:.serif)).tracking(-0.9)
            Text(state.recording ? state.status + "   " + String(format:"%d:%02d",state.seconds/60,state.seconds%60) : "Point at a text box. Hold fn to speak and release to insert.")
                .font(.system(size:14)).foregroundStyle(pine)
            HStack(spacing:12) {
                Button { state.toggle() } label: {
                    Label(state.recording ? "Finish" : state.busy ? "Working…" : "Start dictation",systemImage:state.recording ? "stop.fill" : "mic.fill")
                }.buttonStyle(Pill(dark:true)).disabled(state.busy)
                if state.recording { Button("Discard") { state.finish(cancel:true) }.buttonStyle(Pill()) }
                else if !state.busy { Text("Double-tap fn for hands-free").font(.caption).foregroundStyle(pine) }
            }.padding(.top,12)
        }.padding(26).frame(maxWidth:.infinity,alignment:.leading)
            .background { GeometryReader { g in
                Ripples(level:state.level).frame(width:g.size.width*0.53).offset(x:g.size.width*0.50)
            }.background(LinearGradient(colors:[sea,Color(red:0.73,green:0.89,blue:0.81)],startPoint:.leading,endPoint:.bottomTrailing)) }
            .clipShape(RoundedRectangle(cornerRadius:20))
        if !state.pasteAllowed || !state.micAllowed {
            Button { if state.pasteAllowed { state.allowMic() } else { state.openAccess() } } label: {
                HStack(spacing:14) {
                    Image(systemName:"keyboard").font(.title2).foregroundStyle(pine)
                    VStack(alignment:.leading,spacing:4) {
                        Text(state.pasteAllowed ? "Enable microphone" : "Enable automatic typing").font(.headline)
                        Text(state.pasteAllowed ? "Allow microphone access to record your voice." : (state.copyFallback ? "Until enabled, press ⌘V after dictating." : "Allow TinyFlow to insert your words at the cursor.")).foregroundStyle(muted)
                    }
                    Spacer()
                    Image(systemName:"chevron.right").foregroundStyle(muted)
                }.sheetCard(16).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
        let words = state.entries.reduce(0) { $0 + $1.words }
        let duration = state.entries.reduce(0.0) { $0 + $1.duration }
        HStack(spacing:18) {
            metric("Words",words.formatted(),"text.alignleft")
            Divider()
            metric("Dictations",state.entries.count.formatted(),"waveform")
            Divider()
            metric("Words / min",duration > 0 ? String(Int((Double(words)*60/duration).rounded())) : "—","speedometer")
        }.padding(.vertical,5).help("Based on the dictations in your history")
        HStack {
            Text("Recent dictations").font(.system(size:19,weight:.semibold))
            Spacer()
            Button("View all  →") { page = .history; search = "" }.buttonStyle(.plain).foregroundStyle(pine)
        }
        if state.status != "Ready to dictate" && !state.recording { Text(state.status).foregroundStyle(muted) }
        if state.entries.isEmpty { empty }
        else { ForEach(state.entries.prefix(4)) { row($0) } }
    }

    func metric(_ title:String,_ value:String,_ icon:String) -> some View {
        VStack(alignment:.leading,spacing:6) {
            Label(title,systemImage:icon).foregroundStyle(muted)
            Text(value).font(.system(size:25,weight:.medium,design:.rounded))
        }.frame(maxWidth:.infinity,alignment:.leading)
    }

    var empty: some View {
        HStack(spacing:16) {
            Image(systemName:"waveform").font(.title2).foregroundStyle(pine).frame(width:44,height:44).background(sea,in:Circle())
            VStack(alignment:.leading,spacing:4) {
                Text("Your first dictation will appear here.").font(.headline)
                Text(state.saveHistory ? "History is saved on this Mac." : "History clears when you quit TinyFlow.").foregroundStyle(muted)
            }
        }.sheetCard()
    }

    func row(_ entry:Entry) -> some View {
        HStack(spacing:16) {
            Button { detail = entry } label:{
                VStack(alignment:.leading,spacing:8) {
                    Text(entry.app + "   ·   " + entry.date.formatted(date:.abbreviated,time:.shortened)).font(.caption).foregroundStyle(muted)
                    Text(entry.text).font(.system(size:15)).lineLimit(3).multilineTextAlignment(.leading)
                }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
            }.buttonStyle(.plain)
            CopyButton(state:state,text:entry.text)
            Menu {
                Button("Edit & teach TinyFlow…") { detail = entry }
                Button("Copy original") { state.copyText(entry.raw) }
                Button("Delete",role:.destructive) { state.remove(entry.id) }
            } label: { Image(systemName:"ellipsis") }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        }.sheetCard()
    }

    @ViewBuilder var history: some View {
        HStack {
            TextField("Search dictations",text:$search).textFieldStyle(.roundedBorder)
            Button("Clear all") { confirm = true }.disabled(state.entries.isEmpty)
        }
        Toggle("Keep up to 100 dictations on this Mac after quitting",isOn:$state.saveHistory).toggleStyle(.switch)
        let items = state.entries.filter { search.isEmpty || $0.text.localizedCaseInsensitiveContains(search) || $0.app.localizedCaseInsensitiveContains(search) }
        if state.entries.isEmpty { empty }
        else if items.isEmpty { Text("No matching dictations.").foregroundStyle(muted) }
        ForEach(items) { row($0) }
    }

    @ViewBuilder var rules: some View {
        let snippet = page == .snippets
        Text(snippet ? "Say a shortcut on its own to insert a saved message. Snippets expand locally." : "Teach TinyFlow how to spell names and terms. Corrections apply to whole words and phrases.").font(.system(size:15)).foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
        if !snippet {
            VStack(alignment:.leading,spacing:10) {
                Toggle("Learn spelling from my edits",isOn:$state.autoLearn).toggleStyle(.switch).font(.headline)
                Text("For 30 seconds after a verified insertion, TinyFlow checks the dictated passage in the same field for spelling changes. Corrections stay on this Mac. Turn this off to add words manually.").foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
                Divider()
                Toggle("Use nearby names for recognition",isOn:$state.nearbyHints).toggleStyle(.switch).font(.headline)
                Text("When enabled, TinyASR uses capitalized words from up to 256 characters before the cursor. These hints stay on this Mac. Groq receives only the resulting dictation when enabled.").foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
                if let item = state.lastLearned, state.rules.contains(item) {
                    Divider()
                    HStack {
                        Text("Learned “" + item.phrase + "” → “" + item.output + "”").foregroundStyle(pine)
                        Spacer()
                        Button("Undo") { state.undoLearned() }.buttonStyle(Pill())
                    }
                }
            }.sheetCard()
        }
        let items = state.rules.filter { $0.snippet == snippet }
        if items.isEmpty {
            VStack(alignment:.leading,spacing:16) {
                Text("EXAMPLE").font(.caption.bold()).tracking(1).foregroundStyle(pine)
                Text(snippet ? "“My sign off”" : "“tiny flow”").font(.system(size:24,design:.serif))
                Image(systemName:"arrow.down")
                Text(snippet ? "Thanks,\nTalk soon!" : "TinyFlow").font(.system(size:18,weight:.medium))
            }.padding(26).frame(maxWidth:.infinity,alignment:.leading).background(sea,in:RoundedRectangle(cornerRadius:18))
        }
        ForEach(items) { item in
            HStack {
                VStack(alignment:.leading,spacing:7) {
                    Text(item.hintOnly ? item.output : item.phrase).font(.headline)
                    Text(item.hintOnly ? "Recognition hint" : item.output).foregroundStyle(muted).lineLimit(4)
                }
                Spacer()
                Button("Edit") { editor = item }
                Button { state.rules.removeAll { $0.id == item.id } } label:{ Image(systemName:"trash") }.help("Delete")
            }.sheetCard()
        }
    }

    @ViewBuilder var styles: some View {
        CleanupPreview(state:state)
        Text("Choose how Groq edits your dictation. Automatic uses the destination app to pick a style locally. Your screen and window titles stay private.").foregroundStyle(muted)
        ForEach(Tone.allCases,id:\.self) { tone in
            Button { state.tone = tone } label:{
                HStack(spacing:14) {
                    Image(systemName:state.tone == tone ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(pine)
                    VStack(alignment:.leading,spacing:6) {
                        Text(tone.rawValue).font(.headline)
                        Text(tone.instruction).foregroundStyle(muted)
                    }
                }.sheetCard().contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
        if !state.cloud { Button("Set up Groq cleanup") { page = .settings }.buttonStyle(Pill(dark:true)) }
    }
}
