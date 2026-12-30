import Foundation

/// English dictation commands. Quoted text is excluded by the caller.
enum SpokenFormat {
    static func render(_ input:String) -> String {
        var text = input
        func replace(_ pattern:String,_ output:String) {
            text = text.replacingOccurrences(of:pattern,with:output,options:[.regularExpression,.caseInsensitive])
        }
        // High confidence fixes only. Avoid changing addresses or camel case.
        let common = ["wierd":"weird","wiered":"weird","typosss":"typos","teh":"the",
                      "recieve":"receive","seperate":"separate","definately":"definitely",
                      "formating":"formatting","adress":"address","occured":"occurred",
                      "alot":"a lot","untill":"until","tomorow":"tomorrow","becuase":"because"]
        replace(#"\s+open parenthesis[, ]+"#," (")
        replace(#"\s+close parenthesis\b"#,")")
        replace(#"\s+comma[,]?\s+"#,", ")
        replace(#"\s+semicolon[,;]?\s+"#,"; ")
        replace(#"\s+colon[,:]?\s+"#,": ")
        replace(#"\bquestion mark(?=[.!,?]?\s*$)"#,"?")
        replace(#"\bexclamation (?:point|mark)(?=[.!,?]?\s*$)"#,"!")
        replace(#"\s+([?!])[.!,?]*$"#,"$1")
        if let spelling = try? NSRegularExpression(pattern:#"(?<![\w@/.-])(?:[a-z]+|[A-Z][a-z]+)(?![\w@/-]|\.\w)"#) {
            let copy = NSMutableString(string:text)
            for match in spelling.matches(in:text,range:NSRange(text.startIndex...,in:text)).reversed() {
                let word = copy.substring(with:match.range)
                if let fix = common[word.lowercased()] {
                    copy.replaceCharacters(in:match.range,with:word.first!.isUppercase ? fix.prefix(1).uppercased() + fix.dropFirst() : fix)
                }
            }
            text = copy as String
        }
        if let standalone = ["new line":"\n","new paragraph":"\n\n","comma":", ","full stop":". ","question mark":"? ","exclamation mark":"! "][input.lowercased().trimmingCharacters(in:.punctuationCharacters)] { return standalone }
        let commands = #"\b(?:start (?:a )?(?:numbered|bullet(?:ed)?) list|new bullet(?: point)?|next bullet(?: point)?|bullet[ -]point|sub[ -]?bullet(?: point)?|next (?:number|item|point)|end (?:the )?list|new paragraph|next paragraph|new line|line break|next line|number (?:one|two|three|four|five|six|seven|eight|nine|ten|\d{1,2}))\b"#
        guard let regex = try? NSRegularExpression(pattern:commands,options:.caseInsensitive) else { return text }
        let matches = regex.matches(in:text,range:NSRange(text.startIndex...,in:text))
        guard !matches.isEmpty else { return text }
        var cursor = text.startIndex
        var result = ""
        var nextNumber = 0
        var inList = false
        var pending = ""
        let spoken = ["one","two","three","four","five","six","seven","eight","nine","ten"]
        func append(_ phrase:String) {
            let delimiters = CharacterSet(charactersIn:" \t\r\n,;:–—")
            var chunk = phrase.trimmingCharacters(in:.whitespacesAndNewlines)
            if !pending.isEmpty {
                chunk = chunk.trimmingCharacters(in:delimiters)
                while let first = chunk.first, ".!?".contains(first) { chunk.removeFirst(); chunk = chunk.trimmingCharacters(in:.whitespaces) }
            }
            guard !chunk.isEmpty else { return }
            if !pending.isEmpty, let first = chunk.first, first.isLowercase, chunk.dropFirst().first?.isUppercase != true {
                chunk = first.uppercased() + chunk.dropFirst()
            }
            result += pending + chunk
            pending = ""
        }
        for match in matches {
            guard let r = Range(match.range,in:text) else { continue }
            let cmd = text[r].lowercased()
            let lead = String(text[cursor..<r.lowerBound])
            let prefix = lead.trimmingCharacters(in:.whitespaces).lowercased()
            let boundary = prefix.isEmpty || ".,!?:;—".contains(prefix.last!)
            let literal = ["a","the","this","each","that","my","your","first","last","about","say","word","phrase","use","another","literal","our","every","one","is","explain","discuss","what"].contains(String(prefix.split(separator:" ").last ?? ""))
            if literal && !boundary && !(inList && cmd.contains("bullet")) { continue }
            let numbered = cmd.hasPrefix("number ")
            if numbered && !inList && !boundary { continue }
            if numbered && !inList && matches.count == 1 && !text[r.upperBound...].hasPrefix(",") { continue }
            if (cmd.hasPrefix("end ") || cmd == "next item" || cmd == "next point" || cmd == "next number") && !inList { continue }
            if cmd == "line break" && !boundary { continue }
            append(lead)
            while result.last == "," || result.last == ";" || (inList && result.last == ":") { result.removeLast() }
            let newline = result.isEmpty ? "" : "\n"
            if cmd.contains("paragraph") || cmd.hasPrefix("end ") {
                pending = result.isEmpty ? "" : "\n\n"
                inList = false
                nextNumber = 0
            } else if cmd.hasSuffix("line") || cmd == "line break" {
                pending = newline
            } else if numbered || cmd.contains("numbered") || (nextNumber > 0 && cmd.hasPrefix("next ") && !cmd.contains("bullet")) {
                if numbered {
                    let value = String(cmd.dropFirst(7))
                    nextNumber = Int(value) ?? ((spoken.firstIndex(of:value) ?? 0)+1)
                } else if cmd.hasPrefix("start") { nextNumber = 1 }
                pending = newline + String(nextNumber) + ". "
                nextNumber += 1
                inList = true
            } else {
                pending = newline + (cmd.hasPrefix("sub") ? "  • " : "• ")
                nextNumber = 0
                inList = true
            }
            cursor = r.upperBound
        }
        if cursor == text.startIndex { return text }
        append(String(text[cursor...]))
        if pending.hasSuffix("• ") || pending.hasSuffix(". ") { result += pending }
        if result.isEmpty && !pending.isEmpty { return pending }
        return result.isEmpty ? text : result
    }
    static func structure(_ text:String) -> [String] {
        text.components(separatedBy:"\n").map { line in
            if line.isEmpty { return "blank" }
            if let range = line.range(of:#"^\s*(?:•|\d+\.)\s+"#,options:.regularExpression) { return String(line[range]) }
            return "text"
        }
    }
}
