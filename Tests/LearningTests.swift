import AppKit

@MainActor func checkLearning() async {
    let original = "Please message Jonathon today."
    let changed = "Please message Jonathan today."
    let update = LearningSample(text:changed,caret:23)
    let rule = Learning.rule(original,update)!
    precondition(rule.phrase == "Jonathon" && rule.output == "Jonathan")
    precondition(Rule.correct(original,rules:[rule]) == changed)
    precondition(!Learning.canSave(rule,rules:[rule]))
    precondition(!Learning.canSave(rule,rules:[Rule(phrase:"Jonathan",output:"Jonathon",snippet:false)]))
    precondition(Learning.rule("Try Moon App now.",LearningSample(text:"Try MoonApp now.",caret:11))?.output == "MoonApp")
    precondition(Learning.rule("Try gitHub now.",LearningSample(text:"Try GitHub now.",caret:8))?.output == "GitHub")
    for (before,after) in [
        ("Call tomorrow","Call today"),("Please send","Please delete"),("I can","I cannot"),
        ("Here it is","Here it is more"),("Order 18","Order 20"),("We need help","We need"),
        ("Email sam@example.org","Email sam@example.com"),("I read books","I read book"),
        ("This is good","This is bad"),("Try moon","Try m00n"),("Write foo","Write foo!")]
    {
        precondition(Learning.rule(before,LearningSample(text:after,caret:after.utf16.count)) == nil)
    }
    let region = CorrectionWindow(start:7,count:33,length:20)
    precondition(region.range(count:30,selection:NSRange(location:14,length:0)) == NSRange(location:7,length:17))
    precondition(region.range(count:33,selection:NSRange(location:2,length:0)) == nil)
    precondition(region.range(count:33,selection:NSRange(location:29,length:0)) == nil)
    precondition(region.range(count:0,selection:NSRange(location:0,length:0)) == nil)
    let field = NSTextView(frame:NSRect(x:0,y:0,width:600,height:90))
    field.string = original
    var saved = [Rule]()
    let watch = LearningSession()
    watch.start(original:original,sample:{
        LearningSample(text:field.string,caret:field.selectedRange().location)
    },save:{ saved.append($0) })
    field.setSelectedRange((original as NSString).range(of:"Jonathon"))
    field.setAccessibilitySelectedText("Jonathan")
    try? await Task.sleep(for:.milliseconds(2050))
    watch.stop()
    precondition(saved.count == 1 && saved.first?.output == "Jonathan")
    print("Passed live native correction learning, edit boundaries, duplicate and sensitive input filters.")
}
