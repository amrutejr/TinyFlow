import Foundation

func checkIntelligence() {
    let cases = [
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
    let terms = [Rule(phrase:"moon app",output:"MoonApp",snippet:false),Rule(phrase:"sign off",output:"Secret words",snippet:true)]
    precondition(Intelligence.hints(terms) == "MoonApp")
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
