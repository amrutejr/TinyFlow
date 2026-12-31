import Foundation

/// Stateless editing, independent of the microphone, network and clipboard.
/// Keep the original recording's transcript in Entry.raw for undo and review.
enum Intelligence {
    // Offer a few distinctive nearby words, never a document or sentence.
    // Discard links, file paths, IDs and likely secrets rather than splitting them.
    static func nearbyTerms(_ context:String) -> [String] {
        var seen = Set<String>()
        var result = [String]()
        let blocked = Set("the and then this that these those can could would should hey hello please thanks today yesterday tomorrow see you for our his her with from but also when what where why how let now not new your".split(separator:" ").map(String.init))
        let pieces = context.split(whereSeparator:\.isWhitespace)
        for piece in pieces.reversed() {
            let word = String(piece).trimmingCharacters(in:CharacterSet(charactersIn:"!?.,:;“”\"()[]"))
            let lower = word.lowercased()
            if ["password","passcode","token","secret","authorization","credential","key","bearer"].contains(lower) { return [] }
            guard result.count < 12, (3...24).contains(word.count),
                  word.allSatisfy({ $0.isLetter }),word.contains(where:\.isUppercase),
                  !blocked.contains(lower),seen.insert(lower).inserted else { continue }
            result.append(word)
        }
        return result
    }

    static func hints(_ rules:[Rule], nearby:[String] = []) -> String {
        var seen = Set<String>()
        let words = Set(nearby.map { $0.lowercased() })
        let ordered = rules.reversed().compactMap { item -> String? in
            guard !item.snippet, item.output.count <= 48,
                item.output.rangeOfCharacter(from:.letters) != nil,
                seen.insert(item.output.lowercased()).inserted else { return nil }
            return item.output
        }
        guard !words.isEmpty else { return ordered.prefix(48).joined(separator:", ") }
        var preferred = [String]()
        var rest = [String]()
        for word in ordered {
            if word.lowercased().split(separator:" ").contains(where:{ words.contains(String($0)) }) {
                preferred.append(word)
            } else { rest.append(word) }
        }
        return (preferred + rest).prefix(48).joined(separator:", ")
    }

    static func vocabulary(_ rules:[Rule], language:String, nearby:[String] = []) -> String {
        let personal = hints(rules,nearby:nearby)
        guard language == "en" else { return personal }
        return [personal,"TinyFlow, Wispr Flow, TinyASR, Groq, GitHub, ChatGPT"].filter { !$0.isEmpty }.joined(separator:", ")
    }

    static func local(_ raw:String, language:String) -> String {
        let input = raw.trimmingCharacters(in:.whitespacesAndNewlines)
        guard language == "en", !input.isEmpty else { return input }
        // Avoid interpreting quoted text, code or a literal discussion of commands.
        if input.contains(where:{ "`“”\"".contains($0) }) { return input }
        // TinyASR occasionally emits two sentences as one token. Restrict
        // repairs to a plain word and a capitalized, common sentence starter.
        var text = input.replacingOccurrences(
            of:#"(?<![\w@./-])([a-z]{3,})([.!?])(?=(?:The|This|That|They|We|It|You|She|He|I|My|Our|Then|Now|Please|Could|Can|What|When|How|Let|But|And|Finally)\s+\p{L})"#,
            with:"$1$2 ",options:.regularExpression)
        func replace(_ pattern:String,_ replacement:String) {
            text = text.replacingOccurrences(of:pattern,with:replacement,options:[.regularExpression,.caseInsensitive])
        }

        // A restart must be a standalone spoken command followed by a new thought.
        let restart = #"(?:^|[.!?…—]\s+|,\s+)(?:oops,?\s+|sorry,?\s+)?(?:let me (?:start over|start again)|start over|start from (?:the beginning|scratch|again)|start again|restart dictation|started from again)[.,!…—]+\s+(?=\p{L})"#
        if let expression = try? NSRegularExpression(pattern:restart,options:.caseInsensitive),
           let match = expression.matches(in:text,range:NSRange(text.startIndex...,in:text)).last,
           let range = Range(match.range,in:text) {
            let suffix = String(text[range.upperBound...])
            if suffix.split(whereSeparator: { $0.isWhitespace }).count >= 2 {
                text = suffix
                replace(#"^so,?\s+(?=hi\b|hello\b|hey\b)"#,"")
            }
        }
        replace(#"^(?:u+h+|u+m+|erm+)[,.…]?\s+"#,"")
        replace(#"\s+(?:u+h+|u+m+|erm+),?\s+"#," ")
        replace(#"\b(I|we|you|he|she|they|the|a|an|my|our|to|and|is|it)(?:,?\s+\1)+\b"#,"$1")
        replace(#"\b(?:two[- ]do|to do|two do)(?=\s+(?:app|list|application|manager|tool)\b)"#,"to-do")
        replace(#"\b(?:tiny flow|tinyflow)\b"#,"TinyFlow")
        replace(#"(?<![\w.@/])(?:wispr|whisper|risper)[ -]?flow(?![\w@/]|\.\w)"#,"Wispr Flow")
        replace(#"(?<![\w.@/])tiny[ -]?a\s*s\s*r(?![\w@/]|\.\w)"#,"TinyASR")
        replace(#"\b(?:groq|grog|grock)(?= (?:api|key|model|cloud|cleanup)\b)"#,"Groq")
        replace(#"\b(TinyASR and )grog\b"#,"$1Groq")
        replace(#"\b(can you|could you|I want to|I was|we need to|let['’]s|I think|we should|I would like to)(?:[, ]+\1)+\b"#,"$1")
        replace(#"\b(?:next|new) bullet(?=book\b|call\b|send\b|check\b|buy\b|add\b|review\b|write\b)"#,"next bullet ")
        replace(#"\bbulletpoint\b"#,"bullet point")
        text = SpokenCorrections.resolve(text)
        text = text.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !text.isEmpty else { return input }
        if text != input, let first = text.first, first.isLowercase,
           text.dropFirst().first?.isUppercase != true {
            text = first.uppercased() + text.dropFirst()
        }
        return SpokenFormat.render(text)
    }

    // Reject empty, truncated, over-expanded and fact-changing cloud edits.
    static func accepted(_ candidate:String?, for local:String, rules:[Rule]) -> String? {
        guard let candidate else { return nil }
        let text = candidate.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= max(48,local.count * 2),
              text.count >= local.count / 3, !text.contains("<think>") else { return nil }
        func tokens(_ input:String, _ pattern:String) -> [String] {
            guard let re = try? NSRegularExpression(pattern:pattern,options:.caseInsensitive) else { return [] }
            return re.matches(in:input,range:NSRange(input.startIndex...,in:input)).compactMap {
                Range($0.range,in:input).map { String(input[$0]) }
            }
        }
        let protected = #"https?://[^\s]+|[\w.+-]+@[\w.-]+\.\w+|`[^`]+`|\d+(?:[.,:/-]\d+)*"#
        if local.contains("\n") || local.hasPrefix("• ") || local.hasPrefix("1. ") {
            guard SpokenFormat.structure(local) == SpokenFormat.structure(text) else { return nil }
        }
        if local.hasSuffix("\n") || local.hasSuffix("• ") { return nil }
        let facts = #"(?<=\d)[ \t]*[ap]\.?m\b|\b[ap]\.m\b|\b(?:Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday|today|tonight|tomorrow|yesterday|zero|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|thousand|million|billion)\b|[$€£¥%]"#
        let technical = #"(?<!\w)(?:--[\w-]+|[\w]+_[\w]+|(?:[\w.-]+/)+[\w.-]+)\b"#
        func factTokens(_ phrase:String) -> [String] {
            tokens(phrase,facts).map { $0.lowercased().replacingOccurrences(of:".",with:"").trimmingCharacters(in:.whitespaces) }
        }
        // Reject a number, negation or weekday moved to the wrong list item,
        // even if its position in the whole transcript's list of facts is unchanged.
        let negation = #"\b(?:no|not|never|without|cannot)\b|n['’]t\b"#
        let originalLines = local.components(separatedBy:"\n")
        let editedLines = text.components(separatedBy:"\n")
        guard originalLines.count == editedLines.count else { return nil }
        for (line,result) in zip(originalLines,editedLines) {
            guard factTokens(line) == factTokens(result),
                  tokens(line,protected) == tokens(result,protected),
                  tokens(line,technical) == tokens(result,technical) else { return nil }
            if originalLines.count > 1 && tokens(line,negation).count != tokens(result,negation).count { return nil }
        }
        // Only discount "no" when the stated replacement survives in the output.
        let cue = #"\bno[,.!\s]+(?:actually[,.!\s]+(?:make (?:that|it)[,.!\s]+)?|make (?:that|it)[,.!\s]+|I meant?[,.!\s]+)([\p{L}]+)"#
        var expected = tokens(local,negation).count
        if let regex = try? NSRegularExpression(pattern:cue,options:.caseInsensitive) {
            let kept = Set(tokens(text,#"\b\p{L}+\b"#).map { $0.lowercased() })
            for match in regex.matches(in:local,range:NSRange(local.startIndex...,in:local)) {
                let word = (local as NSString).substring(with:match.range(at:1)).lowercased()
                if kept.contains(word) && word.count >= 3 && !["the","not","never","you","can","that","this"].contains(word) {
                    expected -= 1
                }
            }
        }
        let negatives = tokens(text,negation).count
        guard negatives == expected || negatives == tokens(local,negation).count else { return nil }
        if local.hasSuffix("?") && !text.hasSuffix("?") { return nil }
        let words = #"\b[\p{L}\d]+\b"#
        let source = Set(tokens(local,words).map { $0.lowercased() })
        let output = Set(tokens(text,words).map { $0.lowercased() })
        if source.count >= 4 && source.intersection(output).count * 3 < source.count { return nil }
        if source.count >= 2 && source.isDisjoint(with:output) { return nil }
        let lower = text.lowercased()
        for prefix in ["here is the", "here’s the", "i can’t", "as an ai", "sure, here", "certainly!", "corrected text:", "transcript:", "edited text:"] {
            if lower.hasPrefix(prefix) && !local.lowercased().hasPrefix(prefix) { return nil }
        }
        // Preserve local aliases when the editor changes their spelling.
        let before = Rule.correct(local,rules:rules)
        let after = Rule.correct(text,rules:rules)
        for rule in rules where !rule.snippet && before.contains(rule.output) && !after.contains(rule.output) {
            return nil
        }
        return text
    }

    /// Suggest a small, reviewable correction. Never learn an entire message.
    static func suggestion(from before:String,to after:String) -> Rule? {
        func pieces(_ s:String) -> [String] {
            s.split(whereSeparator: { $0.isWhitespace }).map { String($0).trimmingCharacters(in:CharacterSet(charactersIn:".,!?:;")) }
        }
        var old = pieces(before)[...], new = pieces(after)[...]
        while let first = old.first, first == new.first { old = old.dropFirst(); new = new.dropFirst() }
        while let last = old.last, last == new.last { old = old.dropLast(); new = new.dropLast() }
        let phrase = old.joined(separator:" "), output = new.joined(separator:" ")
        guard (1...4).contains(old.count), (1...4).contains(new.count),
              (2...48).contains(phrase.count), (2...48).contains(output.count),
              phrase != output, !phrase.contains("@"), !output.contains("@"),
              phrase.rangeOfCharacter(from:.letters) != nil else { return nil }
        return Rule(phrase:phrase,output:output,snippet:false)
    }
}
