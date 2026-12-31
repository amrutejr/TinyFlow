import Foundation

/// Boundary rules for two consecutive insertions at a verified caret.
/// Decide on spacing locally, after cloud editing, without rewriting the first take.
struct DictationJoin {
    let end:EditorPosition
    let suffix:String
    let time:TimeInterval

    init(text:String,end:EditorPosition,time:TimeInterval) {
        self.end = end
        self.suffix = String(text.suffix(12))
        self.time = time
    }

    func joining(_ next:String,at current:EditorPosition,now:TimeInterval,read:(NSRange)->String?) -> String {
        let length = suffix.utf16.count
        guard (0...45).contains(now-time), end == current, end.selection.length == 0,
              end.selection.location >= length, let last = suffix.last, let first = next.first,
              !first.isWhitespace, !last.isNewline,
              read(NSRange(location:end.selection.location-length,length:length)) == suffix else { return next }
        if next.hasPrefix("• ") || next.range(of:#"^\d+\. "#,options:.regularExpression) != nil {
            return "\n" + next
        }
        if ",;:.!?%)]}’”".contains(first) || "([{“‘/@#".contains(last) { return next }
        let separator = last.isWhitespace ? "" : " "
        let terminal = suffix.last { !$0.isWhitespace && !"”’\"')]}".contains($0) }
        let word = String(next.prefix { $0.isLetter || $0 == "’" || $0 == "'" })
        // Preserve mixed case names, acronyms, paths, and the pronoun I.
        var result = next
        if let terminal, ".!?".contains(terminal), first.isLowercase,
           word.count > 1, word == word.lowercased(), !next.hasPrefix("https://"),
           !next.hasPrefix("http://"), !next.hasPrefix(word + "@") {
            result = first.uppercased() + next.dropFirst()
        } else if let terminal, !".!?".contains(terminal),
                  ["And","But","Or","Because","Which","That","With","So","Then","While"].contains(word) {
            result = first.lowercased() + next.dropFirst()
        }
        return separator + result
    }
}
