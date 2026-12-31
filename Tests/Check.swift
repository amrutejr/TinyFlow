import Foundation
import AppKit

@main struct Check {
    static func main() async throws {
        await checkInsertion()
        await checkLearning()
        checkIntelligence()
        let board = NSPasteboard.withUniqueName()
        let content = PasteContent("• First\n• Second")
        let item = NSPasteboardItem()
        precondition(item.setDataProvider(content,forTypes:[.string]))
        board.clearContents()
        precondition(board.writeObjects([item]))
        precondition(!content.read)
        precondition(board.string(forType:.string) == "• First\n• Second")
        precondition(content.read)
        board.releaseGlobally()
        precondition(Delivery.requested.label != "Inserted")
        precondition(Delivery.uncertain.label != "Inserted")
        print("Passed deferred clipboard transfer, line breaks and receipt checks.")
        let screen = CGRect(x:0,y:0,width:1440,height:900)
        let usable = CGRect(x:0,y:60,width:1440,height:810)
        let notch = NotchLayout(screen:screen,visible:usable,safeTop:32,cutoutWidth:184,bottom:false)
        precondition(notch.attached && notch.frame.maxY == 900 && notch.inset == 32)
        let flat = NotchLayout(screen:screen,visible:usable,safeTop:0,cutoutWidth:0,bottom:false)
        precondition(!flat.attached && usable.contains(flat.frame) && flat.frame.midX == screen.midX)
        let bottom = NotchLayout(screen:screen,visible:usable,safeTop:32,cutoutWidth:184,bottom:true)
        precondition(!bottom.attached && bottom.frame.minY == 80)
        for cue in Cue.allCases {
            let sound = NSSound(data:cue.audio)!
            precondition(sound.duration > 0.08 && sound.duration < 0.16)
        }
        precondition(Set(Cue.allCases.map { $0.audio }).count == 3)
        print("Passed notch positioning and sound decoding tests.")
        var fn = FnGesture()
        precondition(fn.press(at:0) == nil)
        precondition(fn.held() == .start(.hold))
        precondition(fn.release(at:1) == .finish)
        precondition(fn.release(at:1.1) == nil)
        precondition(fn.press(at:2) == nil)
        precondition(fn.release(at:2.1) == nil)
        precondition(fn.held() == nil)
        precondition(fn.press(at:2.24) == .start(.handsFree))
        precondition(fn.release(at:2.33) == nil)
        precondition(fn.active)
        precondition(fn.press(at:4) == nil)
        precondition(fn.release(at:4.1) == .finish)
        precondition(!fn.active)
        precondition(fn.press(at:5) == nil)
        precondition(fn.chord() == nil)
        precondition(fn.held() == nil)
        precondition(fn.release(at:5.2) == nil)
        precondition(fn.press(at:6) == nil)
        precondition(fn.held() == .start(.hold))
        precondition(fn.chord() == .discard)
        precondition(!fn.active)
        let rules = [Rule(phrase:"tiny flow",output:"TinyFlow",snippet:false),
                     Rule(phrase:"tiny",output:"TINY",snippet:false),
                     Rule(phrase:"my sign off",output:"Thanks!",snippet:true)]
        precondition(Rule.correct("Tiny flow, tiny and tinyman",rules:rules) == "TinyFlow, TINY and tinyman")
        precondition(Rule.expand("My sign off.",rules:rules) == "Thanks!")
        precondition(Rule.expand("Change my sign off.",rules:rules) == nil)
        print("Passed Fn hold, double-tap, stop, chord and text replacement tests.")
        precondition(Tone.automatic.resolved(for:"com.apple.mail") == .professional)
        precondition(Tone.automatic.resolved(for:"com.tinyspeck.slackmacgap") == .casual)
        precondition(Tone.automatic.resolved(for:"com.microsoft.VSCode") == .technical)
        precondition(Tone.automatic.resolved(for:nil) == .natural)
        precondition(Tone.concise.resolved(for:"com.apple.mail") == .concise)
        let request = try Groq.request("sample",key:"dummy",tone:Tone.automatic.resolved(for:"com.apple.dt.Xcode"))
        let body = String(decoding:request.httpBody!,as:UTF8.self)
        precondition(body.contains(Tone.technical.instruction) && !body.contains("com.apple.dt.Xcode"))
        precondition(request.value(forHTTPHeaderField:"Authorization") == "Bearer dummy")
        let json = try JSONSerialization.jsonObject(with:request.httpBody!) as! [String:Any]
        precondition((json["messages"] as? [[String:String]])?.last?["content"] == "sample")
        let messages = json["messages"] as! [[String:String]]
        precondition(messages.first?["role"] == "system" && messages.last?["role"] == "user")
        precondition(messages.count == 4 && body.contains("--dry-run"))
        for (input,tone,language,count) in [
            ("actually make it six",Tone.natural,"en",8),
            ("• Call Lee\n• Send it",.professional,"en",4),
            ("yeah please",.casual,"en",4),
            ("send it",.professional,"en",4),
            ("hola",.natural,"es",2),("ciao",.natural,"it",2),("bom dia",.natural,"pt",2)
        ] {
            let r = try Groq.request(input,key:"dummy",tone:tone,language:language)
            let payload = try JSONSerialization.jsonObject(with:r.httpBody!) as! [String:Any]
            let pairs = payload["messages"] as! [[String:String]]
            precondition(pairs.count == count && pairs.last?["content"] == input)
            for i in stride(from:1,to:pairs.count-1,by:2) {
                let spoken = pairs[i]["content"]!, edited = pairs[i+1]["content"]!
                precondition(Intelligence.accepted(edited,for:spoken,rules:[]) == edited,"Rejected prompt example: " + spoken)
            }
        }
        let valid = #"{"choices":[{"message":{"content":" Edited. "},"finish_reason":"stop"}]}"#
        precondition(Groq.parse(Data(valid.utf8)) == "Edited.")
        for invalid in ["{}",valid.replacingOccurrences(of:"stop",with:"length"),valid.replacingOccurrences(of:"Edited.",with:"")] {
            precondition(Groq.parse(Data(invalid.utf8)) == nil)
        }
        var words = DecodedSpeech()
        try words.append(Data(#"[{"text":"Hello"},{"text":",","join":true},{"text":"world"}]"#.utf8))
        try words.append(Data(#"[{"text":"!","join":true},{"text":"\n\n","join":true}]"#.utf8))
        try words.append(Data(#"[{"text":"Next","join":true},{"text":"paragraph."}]"#.utf8))
        precondition(words.text == "Hello, world!\n\nNext paragraph.")
        let engine = Engine()
        await engine.prepare()
        let ready = await engine.paragraphsEnabled
        precondition(ready)
        await engine.prepare(paragraphs:false)
        let literal = await engine.paragraphsEnabled
        precondition(!literal)
        await engine.prepare()
        precondition(Intelligence.vocabulary(rules,language:"en").contains("TinyFlow"))
        precondition(!Intelligence.vocabulary(rules,language:"en").contains("Thanks!"))
        precondition(Intelligence.vocabulary([],language:"es").isEmpty)
        let file = URL(fileURLWithPath:CommandLine.arguments[1])
        let result = try await engine.transcribe(file,language:"en",hints:"Sarah, TinyFlow",nearby:["Sarah"])
        print(result)
        precondition(result.lowercased().contains("meeting"))
        if CommandLine.arguments.count > 2 {
            let example = try await engine.transcribe(URL(fileURLWithPath:CommandLine.arguments[2]),language:"en",
                                                       hints:Intelligence.vocabulary([],language:"en"))
            let cleaned = Intelligence.local(example,language:"en")
            print("Speech correction sample →",cleaned)
            precondition(cleaned.contains("6") && !cleaned.lowercased().contains("actually"))
        }
        for language in ["es","it","pt"] {
            _ = try await engine.transcribe(file,language:language)
        }
        print("Passed Groq fixtures, English transcription and decoder initialization for es, it, pt.")
    }
}
