import AppKit

@MainActor func checkInsertion() async {
    var activity = InputRevision()
    let atRelease = activity
    precondition(activity.mayDeliver(since:atRelease))
    activity.advance()
    precondition(!activity.mayDeliver(since:atRelease))
    activity.advance()
    precondition(!activity.mayDeliver(since:atRelease))
    precondition(activity.mayDeliver(since:activity))
    _ = NSApplication.shared
    let field = NSTextView(frame:NSRect(x:0,y:0,width:500,height:240))
    field.isRichText = false
    field.isAutomaticQuoteSubstitutionEnabled = false
    field.string = "Before 👋 after"
    let selection = (field.string as NSString).range(of:"👋")
    field.setSelectedRange(selection)
    func position() -> EditorPosition {
        EditorPosition(selection:field.accessibilitySelectedTextRange(),
                       count:field.accessibilityNumberOfCharacters())
    }
    func read(_ range:NSRange) -> String? {
        (field.string as NSString).substring(with:range)
    }
    func insert(_ text:String) async -> Delivery? {
        await Insertion.direct(text,before:position(),valid:{true},position:position,read:read) {
            field.setAccessibilitySelectedText(text)
            return .success
        }
    }
    let replace = await insert("🎤")
    precondition(replace == .verified && field.string == "Before 🎤 after")
    for i in 1...40 {
        let result = await insert(" \(i)")
        precondition(result == .verified)
    }
    precondition(field.string == "Before 🎤" + (1...40).map { " \($0)" }.joined() + " after")
    for (previous,next,expected) in [
        ("Hi there.","how are you?", " How are you?"),
        ("Use this","And keep going", " and keep going"),
        ("It works!","iOS too.", " iOS too."),
        ("Hello",", ",", "),("Title","• Item","\n• Item"),
        ("Ready ","now","now"),("Open (","draft","draft"),
        ("Hello 👋","Sam"," Sam"),("New\n","Next","Next")
    ] {
        field.string = previous
        field.setSelectedRange(NSRange(location:previous.utf16.count,length:0))
        let state = DictationJoin(text:previous,end:position(),time:1)
        precondition(state.joining(next,at:position(),now:4,read:read) == expected)
        precondition(state.joining(next,at:position(),now:100,read:read) == next)
        precondition(state.joining(next,at:position(),now:5,read:{ _ in "edited" }) == next)
        field.setSelectedRange(NSRange(location:0,length:0))
        precondition(state.joining(next,at:position(),now:5,read:read) == next)
    }
    let blocked = await Insertion.direct("unsafe",before:position(),valid:{false},position:position,read:read) {
        fatalError("Lost focus, must not write")
    }
    precondition(blocked == .blocked)
    let unsupported = await Insertion.direct("abc",before:position(),valid:{true},position:position,read:read) { .attributeUnsupported }
    precondition(unsupported == nil)
    let noop = await Insertion.direct("abc",before:position(),valid:{true},position:position,read:read) { .success }
    precondition(noop == nil)
    let timeout = await Insertion.direct("abc",before:position(),valid:{true},position:position,read:read) { .cannotComplete }
    precondition(timeout == .uncertain)
    let mismatch = await Insertion.direct("abc",before:position(),valid:{true},position:position,read:read) {
        field.setAccessibilitySelectedText("xyz")
        return .success
    }
    precondition(mismatch == .uncertain)
    precondition(Insertion.isPaste(title:"Paste",key:"V",modifiers:0,enabled:true))
    precondition(!Insertion.isPaste(title:"Paste and Match Style",key:"V",modifiers:3,enabled:true))
    precondition(!Insertion.isPaste(title:"Paste",key:"V",modifiers:0,enabled:false))
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    board.clearContents()
    board.setString("previous",forType:.string)
    let text = "• First\n• Second"
    field.string = "Prefix "
    field.setSelectedRange(NSRange(location:7,length:0))
    let initial = position()
    var presses = 0
    let menu = await Insertion.menu(text,board:board,valid:{true},press:{
        presses += 1
        precondition(field.readSelection(from:board))
        return .success
    },changed:{initial.verifies(text,after:position(),read:read)})
    precondition(presses == 1 && field.string == "Prefix " + text && menu == .verified)
    precondition(board.string(forType:.string) == "previous")
    // Simulate a web editor whose AX writes and menu action both claim
    // success without changing the document. Only the shortcut inserts.
    for (web,positionBefore) in [(true,Optional(initial)),(false,nil),
        (false,EditorPosition(selection:initial.selection,count:nil))] {
        field.string = "Prefix "
        field.setSelectedRange(initial.selection)
        var calls = [String]()
        let result = await Insertion.route(web:web,before:positionBefore,canPost:true,
            direct:{ calls.append("direct"); return .uncertain },
            shortcut:{
                calls.append("shortcut")
                board.clearContents()
                board.setString(text,forType:.string)
                precondition(field.readSelection(from:board))
                return initial.verifies(text,after:position(),read:read) ? .verified : .uncertain
            }, menu:{ calls.append("menu"); return .requested })
        precondition(calls == ["shortcut"] && result == .verified && field.string == "Prefix " + text)
    }
    let native = await Insertion.route(web:false,before:initial,canPost:true,
        direct:{ .verified },shortcut:{ fatalError("Duplicate shortcut") },menu:{ fatalError("Duplicate menu") })
    precondition(native == .verified)
    let noWrite = await Insertion.route(web:false,before:initial,canPost:true,
        direct:{ nil },shortcut:{ .verified },menu:{ fatalError("Menu swallowed paste") })
    precondition(noWrite == .verified)
    let restricted = await Insertion.route(web:true,before:initial,canPost:false,
        direct:{ fatalError("Unverified paste must not be repeated") },
        shortcut:{ fatalError("No permission to post keys") },menu:{ .requested })
    precondition(restricted == .requested)
    let ambiguous = await Insertion.route(web:false,before:initial,canPost:true,
        direct:{ .uncertain },shortcut:{ fatalError("Duplicate shortcut") },menu:{ fatalError("Duplicate menu") })
    precondition(ambiguous == .uncertain)
    print("Passed web, hidden caret, native, menu-only and duplicate paste routing tests.")
    let changed = await Insertion.menu(text,board:board,valid:{true},press:{
        board.clearContents()
        board.setString("newer",forType:.string)
        return .success
    },changed:{false})
    precondition(changed == .uncertain && board.string(forType:.string) == "newer")
    print("Passed native text view insertion, Unicode replacement, 40 consecutive writes, focus loss, timeout, no-op, menu and clipboard tests.")
}
