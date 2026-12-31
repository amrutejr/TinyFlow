import Foundation

func checkIntelligence() {
    let hint = Rule(phrase:"",output:"QuartzKit",snippet:false)
    precondition(hint.hintOnly && Intelligence.hints([hint]) == "QuartzKit")
    precondition(Rule.correct("quartzkit",rules:[hint]) == "quartzkit")
    precondition(hint.duplicates(Rule(phrase:"",output:"quartzkit",snippet:false)))
    precondition(!hint.duplicates(Rule(phrase:"",output:"Quartz",snippet:false)))
    precondition(!hint.duplicates(Rule(phrase:"quartz kit",output:"QuartzKit",snippet:false)))
    let nearby = Intelligence.nearbyTerms("Please ask Zoë about SwiftUI and Zoë. Skip42 https://Private.test Jane@example.org")
    precondition(nearby == ["Zoë","SwiftUI"])
    precondition(Intelligence.nearbyTerms("Secret: PrivateValue").isEmpty)
    precondition(Intelligence.nearbyTerms("lowercase only").isEmpty)
    let ranked = [Rule(phrase:"zoe",output:"Zoë",snippet:false),Rule(phrase:"max",output:"Max",snippet:false)]
    precondition(Intelligence.hints(ranked,nearby:nearby) == "Zoë, Max")
    precondition(Intelligence.hints(ranked) == "Max, Zoë")
    let cases = [
        ("I visited the garden.The first trees are ready.", "I visited the garden. The first trees are ready."),
        ("One more thing.Can we talk?", "One more thing. Can we talk?"),
        ("See https://demo.The next link.", "See https://demo.The next link."),
        ("Open src/index.The next file.", "Open src/index.The next file."),
        ("Use Engine.swift and GitHub.com.", "Use Engine.swift and GitHub.com."),
        ("Keep this. Send it now. Scratch that. Save it for later.", "Keep this. Save it for later."),
        ("I am free, scratch that, I will call you.", "I will call you."),
        ("Don't scratch that, it belongs to me.", "Don't scratch that, it belongs to me."),
        ("Send the draft. Scratch that.", "Send the draft. Scratch that."),
        ("Meet at four, scratch that, seven.", "Meet at 7."),
        ("Let's build a Risper flow competitor.", "Let's build a Wispr Flow competitor."),
        ("I'm using Whisper Flow and tinyflow, with tiny ASR and Grog.", "I'm using Wispr Flow and TinyFlow, with TinyASR and Groq."),
        ("Please send three tickets to Sam. Actually, make that five tickets to Sam.", "Please send five tickets to Sam."),
        ("Can you, can you please send it?", "Can you please send it?"),
        ("We like grog.", "We like grog."),
        ("Bullet Point call Sam, next bulletbook tickets, next bullet send the report.", "• Call Sam\n• Book tickets\n• Send the report."),
        ("Bulletpoint call Sam, next bullet write a note.", "• Call Sam\n• Write a note."),
        ("Number one priority is sleep.", "Number one priority is sleep."),
        ("Do not change https://whisperflow.test.", "Do not change https://whisperflow.test."),
        ("Meet at four. No, actually, make it six.", "Meet at 6."),
        ("Let's meet it for. No, actually, make it six.", "Let's meet at 6."),
        ("Meet at flow. No, actually, make it six.", "Meet at 6."),
        ("Meet at 4, no wait 5, no actually 6 after work.", "Meet at 6 after work."),
        ("Meet at 4 pm, make that 6.", "Meet at 6 pm."),
        ("Order 12 boxes. No, wait, make that 15.", "Order 15 boxes."),
        ("Order three tickets, sorry five tickets.", "Order five tickets."),
        ("Send the invoice on Tuesday, sorry, I mean Thursday, at 5 p.m.", "Send the invoice on Thursday, at 5 p.m."),
        ("Set it to red. No, make it Blue.", "Set it to blue."),
        ("We have two. No one else came.", "We have two. No one else came."),
        ("I have no sixes.", "I have no sixes."),
        ("No, actually, make it six.", "No, actually, make it six."),
        ("We meet at Flow.", "We meet at Flow."),
        ("Do not meet at 6.", "Do not meet at 6."),
        ("Version 1.2.3, make it 4.", "Version 1.2.3, make it 4."),
        ("Tomorrow at four or six?", "Tomorrow at four or six?"),
        ("Old idea. Started from again. So, hi, we built a two-do app.", "Hi, we built a to-do app."),
        ("First take. Start over. Final take.", "Final take."),
        ("First take. Start over. Second try. Let me start again. Third try.", "Third try."),
        ("We need to start over tomorrow.", "We need to start over tomorrow."),
        ("Say “start over” to reset.", "Say “start over” to reset."),
        ("Plan A. Start over.", "Plan A. Start over."),
        ("Um, I I actually meant Tuesday, no, Friday.", "I actually meant Friday."),
        ("I need 15, make that 25 tickets.", "I need 25 tickets."),
        ("I don't think so.", "I don't think so."),
        ("This is very very important.", "This is very very important."),
        ("This is what to do today.", "This is what to do today."),
        ("Do you want a to do list?", "Do you want a to-do list?"),
        ("First sentence. New paragraph. Another sentence.", "First sentence.\n\nAnother sentence."),
        ("I use `tiny flow` for a literal.", "I use `tiny flow` for a literal."),
        ("Bullet point milk bullet point eggs next bullet bread", "• Milk\n• Eggs\n• Bread"),
        ("Tasks. Bullet point, review work. Sub bullet check tests. End list. Thanks.", "Tasks.\n• Review work.\n  • Check tests.\n\nThanks."),
        ("Start numbered list, send agenda, next item book room, end list, see you.", "1. Send agenda\n2. Book room\n\nSee you."),
        ("Bullet point.", "• "),
        ("Use a bullet point for this.", "Use a bullet point for this."),
        ("Hi new line how are you question mark", "Hi\nHow are you?"),
        ("That wierd formating has typosss.", "That weird formatting has typos."),
        ("New paragraph.", "\n\n"),
        ("Hello comma how are you question mark?", "Hello, how are you?"),
        ("Start bullet list. Buy one, next bullet buy two.", "• Buy one\n• Buy two."),
        ("", "")
    ]
    for (input,expected) in cases {
        let answer = Intelligence.local(input,language:"en")
        precondition(answer == expected, "Unexpected cleanup: " + answer)
    }
    precondition(Intelligence.local("Start over. No, gracias.",language:"es") == "Start over. No, gracias.")
    precondition(Intelligence.accepted("Milk and eggs",for:"• Milk\n• Eggs",rules:[]) == nil)
    for (input,output) in [
        ("• Pay $20\n• Call Sam", "• Pay\n• Call Sam $20"),
        ("• Do not ship\n• Call Lee", "• Ship\n• Do not call Lee"),
        ("Send fourteen boxes.", "Send forty boxes."),
        ("Meet at 5 pm.", "Meet at 5 am."),
        ("Ship it on Monday.", "Ship it on Tuesday."),
        ("I need six tickets.", "I need seven tickets."),
        ("Pay $15 today.", "Pay €15 today."),
        ("Run git push --dry-run", "Run git push"),
        ("Fix src/config.swift", "Fix src/main.swift"),
        ("Can you help?", "Of course I can."),
        ("Do not send to Lee. No, actually, send to Kim.", "Send to Kim."),
        ("Open the document.", "Corrected text: Open the document.")
    ] { precondition(Intelligence.accepted(output,for:input,rules:[]) == nil) }
    precondition(Intelligence.accepted("I'm ready.",for:"I am ready.",rules:[]) == "I'm ready.")
    precondition(Intelligence.accepted("Meet at 5 p.m.",for:"Meet at 5pm",rules:[]) != nil)
    let repair = "Please send it to Lisbon."
    precondition(Intelligence.accepted(repair,for:"Please send it to Berlin. No, actually, make that Lisbon.",rules:[]) == repair)
    let terms = [Rule(phrase:"moon app",output:"MoonApp",snippet:false),Rule(phrase:"sign off",output:"Secret words",snippet:true)]
    precondition(Intelligence.hints(terms) == "MoonApp")
    let spelling = [Rule(phrase:"jonn",output:"John",snippet:false)]
    let protected = "jonn@example.org https://site.test/jonn src/jonn.swift jonn.com"
    precondition(Rule.correct("Ask jonn at " + protected,rules:spelling) == "Ask John at " + protected)
    let suggestion = Intelligence.suggestion(from:"My name is Anya.",to:"My name is Anja.")
    precondition(suggestion?.phrase == "Anya" && suggestion?.output == "Anja")
    precondition(Intelligence.suggestion(from:"Keep this.",to:"Keep this.") == nil)
    precondition(Intelligence.suggestion(from:"Keep this.",to:"Keep this. New sentence.") == nil)
    for (local,unsafe) in [("Do not call.", "Do call."),("I need 20.", "I need 10."),("Use a@b.com.", "Use b@b.com."),("Run `a`.", "Run `b`."),("Try moon app.", "Try Monday."),("Hello", "Here is the transcript. Hello")] {
        precondition(Intelligence.accepted(unsafe,for:local,rules:terms) == nil)
    }
    precondition(Intelligence.accepted("Use MoonApp.",for:"Use moon app.",rules:terms) == "Use MoonApp.")
    print("Passed smart cleanup, correction learning, protected facts and language checks.")
}
