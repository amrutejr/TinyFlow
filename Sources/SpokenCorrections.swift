import Foundation

/// Resolve explicit repairs before fact checking, even when the recognizer
/// splits "no, actually" into another sentence. Never match across list items.
enum SpokenCorrections {
    private static let units = ["zero","one","two","three","four","five","six","seven","eight","nine","ten","eleven","twelve"]
    private static let number = #"(?:\d{1,6}(?::[0-5]\d|\.\d+)?|zero|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|(?:twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety)(?:[ -](?:one|two|three|four|five|six|seven|eight|nine))?)"#
    private static let day = #"(?:Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday|tomorrow|today)"#
    private static let color = #"(?:red|green|blue|black|white|orange|purple|yellow|grey|gray|pink)"#
    private static let gap = #"(?:[ \t]*[,.!…—–-]+[ \t]*|[ \t]+)"#
    private static let cue = #"(?:(?:no(?![ \t]+one\b)|wait|sorry|actually|rather|I mean|no weight|scratch that|make (?:that|it)|change (?:it|that) to)\b"# + gap + #"){1,5}"#
    private static let meridian = #"(?:[ \t]*[ap]\.?m\b)?"#
    private static let item = #"(?:boxes|tickets?|people|seats?|copies|minutes?|hours?|days?|weeks?|months?|years?|dollars?|euros?|pages?|items?|guests?|files?|rooms?|tables?|projects?|users?|orders?|units?|percent)"#
    private static let prefix = #"(?<![\w:/@.-])"#
    private static let end = #"(?![\w:/@-]|\.\d)"#
    private static let pairs:[NSRegularExpression] = {
        let patterns = [
            #"(?<meeting>\bmeet(?:ing)?\s+)(?:it|at)\s+(?:for|flow|fore|floor)"# + gap + cue + #"(?:at )?(?<new>"# + number + meridian + ")",
            prefix + "(?<old>" + number + ")(?<ampm>" + meridian + ")(?<noun> " + item + ")?" + gap + cue + "(?:at )?(?<new>" + number + meridian + ")(?<repeat> " + item + ")?",
            prefix + day + gap + cue + "(?:on )?(?<new>" + day + ")",
            prefix + color + gap + cue + "(?<new>" + color + ")"
        ]
        return patterns.map { try! NSRegularExpression(pattern:$0 + end,options:.caseInsensitive) }
    }()

    // The two clauses must share the same tail. A new topic after "actually"
    // is not a correction. Restrict the edit to a single sentence or list item.
    private static let repeatedTail = try! NSRegularExpression(
        pattern:prefix + number + #"((?: +[\p{L}'’\-]+){1,6})"# + gap +
            #"(?:no[,. ]+)?(?:actually[,. ]+)?make (?:it|that)[, ]+("# + number + #")\1\b"#,
        options:.caseInsensitive)

    static func resolve(_ input:String) -> String {
        var text = repeatedTail.stringByReplacingMatches(in:input,range:NSRange(input.startIndex...,in:input),withTemplate:"$2$1")
        for _ in 0..<8 {
            let last = text
            for (index,regex) in pairs.enumerated() {
                let source = text as NSString
                let edits = NSMutableString(string:text)
                for match in regex.matches(in:text,range:NSRange(location:0,length:source.length)).reversed() {
                    func value(_ name:String) -> String {
                        let r = match.range(withName:name)
                        return r.location == NSNotFound ? "" : source.substring(with:r)
                    }
                    var result = value("new")
                    let before = source.substring(to:match.range.location)
                    if index == 0 || index == 1 {
                        let time = index == 0 || before.lowercased().hasSuffix("at ") || !value("ampm").isEmpty
                        if time, let hour = units.firstIndex(of:result.lowercased()) { result = String(hour) }
                        if index == 0 { result = value("meeting") + "at " + result }
                        if index == 1 {
                            let tail = value("repeat").isEmpty ? value("noun") : value("repeat")
                            if result.range(of:#"[ap]\.?m$"#,options:[.regularExpression,.caseInsensitive]) == nil {
                                result += value("ampm")
                            }
                            result += tail
                        }
                    } else if index == 2 && !["today","tomorrow"].contains(result.lowercased()) {
                        result = result.capitalized
                    } else if !before.isEmpty { result = result.lowercased() }
                    edits.replaceCharacters(in:match.range,with:result)
                }
                text = edits as String
            }
            if text == last { break }
        }
        return discardSentence(text)
    }

    // Only erase a sentence inside the current recording. Require replacement
    // speech and explicit boundaries so "don't scratch that" remains literal.
    private static func discardSentence(_ input:String) -> String {
        guard input.localizedCaseInsensitiveContains("scratch that") else { return input }
        let marker = try! NSRegularExpression(pattern:#"[.!?,…—]+[ \t]+(?:no,? )?scratch that[.!?,…—]+[ \t]+(?=[\p{L}]+[ \t]+[\p{L}])"#,options:.caseInsensitive)
        let boundary = try! NSRegularExpression(pattern:#"(?:[.!?]+[ \t]+|\n+)"#)
        var text = input
        for _ in 0..<8 {
            guard let cut = marker.firstMatch(in:text,range:NSRange(text.startIndex...,in:text)) else { break }
            let before = NSRange(location:0,length:cut.range.location)
            let start = boundary.matches(in:text,range:before).last.map { NSMaxRange($0.range) } ?? 0
            let old = (text as NSString).substring(with:NSRange(location:start,length:before.length-start))
            if old.range(of:#"\b(?:bullet|new (?:line|paragraph)|next item|https?)\b"#,options:[.caseInsensitive,.regularExpression]) != nil { break }
            let prefix = (text as NSString).substring(to:start)
            var next = (text as NSString).substring(from:NSMaxRange(cut.range))
            if let first = next.first, first.isLowercase, next.dropFirst().first?.isUppercase != true {
                next = first.uppercased() + next.dropFirst()
            }
            text = prefix + next
        }
        return text
    }
}
