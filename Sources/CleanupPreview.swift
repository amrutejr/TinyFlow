import SwiftUI

/// An offline playground. The draft never enters History or a network request.
struct CleanupPreview: View {
    @ObservedObject var state:Dictation
    private enum Example:String,CaseIterable {
        case time = "Change a time", restart = "Scratch that", list = "Make a list"
        var spoken:String {
            switch self {
            case .time: return "Let’s meet at four. No, actually, make it six."
            case .restart: return "The draft is ready. Send it now. Scratch that. Save it for Friday."
            case .list: return "Bullet point review the draft, next bullet check the links, next bullet send it."
            }
        }
    }
    @State private var draft = Example.time.spoken
    var body: some View {
        let input = String(draft.prefix(800))
        let result = Rule.correct(Intelligence.local(input,language:"en"),rules:state.rules)
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Label("Try English smart cleanup",systemImage:"waveform").font(.headline)
                Spacer()
                Menu("Examples") {
                    ForEach(Example.allCases,id:\.self) { example in
                        Button(example.rawValue) { draft = example.spoken }
                    }
                }.fixedSize()
            }
            TextField("Type what you would say",text:$draft,axis:.vertical)
                .textFieldStyle(.roundedBorder).lineLimit(1...4)
                .onChange(of:draft) { _,value in if value.count > 800 { draft = String(value.prefix(800)) } }
            HStack {
                Text(result.isEmpty ? "Your cleaned text appears here." : result)
                    .font(.system(size:17,design:.rounded)).textSelection(.enabled)
                    .fixedSize(horizontal:false,vertical:true).frame(maxWidth:.infinity,alignment:.leading)
                if !result.isEmpty { CopyButton(state:state,text:result) }
            }.padding(14).background(sea,in:RoundedRectangle(cornerRadius:12))
            Text("Local preview with your dictionary. This example stays out of History and Groq.")
                .font(.callout).foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
        }.sheetCard()
    }
}
