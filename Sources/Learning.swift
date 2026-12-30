import Foundation

/// A short-lived view of a single verified insertion. A change in the rest of
/// the document must not be mistaken for a correction to the dictated words.
struct LearningSample {
    let text:String
    let caret:Int
}

struct CorrectionWindow {
    let start:Int
    let count:Int
    let length:Int

    func range(count now:Int, selection:NSRange) -> NSRange? {
        guard now >= 0, count >= 0, start >= 0, length > 0, length <= 2048,
              start <= count - length, abs(now-count) <= 32 else { return nil }
        let size = length + (now-count)
        guard size > 0, selection.location >= start, selection.location <= start + size,
              selection.length <= start + size - selection.location else { return nil }
        return NSRange(location:start,length:size)
    }
}

enum Learning {
    private static let excluded = Set("""
    a an the and but or for from at to by on off as it my our you your he she her him us me we they that this
    is are am was were do can did will would could should have has had in out up down not no never yes true false
    today tomorrow yesterday monday tuesday wednesday thursday friday saturday sunday one two three four five six
    seven eight nine ten first last more less left right send delete keep remove
    """.split(whereSeparator:\.isWhitespace).map(String.init))

    private static func distance(_ a:String,_ b:String) -> Int {
        var row = Array(0...b.count)
        for x in a {
            var next = [row[0]+1]
            for (j,y) in b.enumerated() {
                next.append(min(row[j+1]+1,next[j]+1,row[j]+(x == y ? 0 : 1)))
            }
            row = next
        }
        return row.last!
    }

    static func rule(_ original:String, _ sample:LearningSample) -> Rule? {
        guard original != sample.text, original.utf16.count <= 2048,
              let rule = Intelligence.suggestion(from:original,to:sample.text) else { return nil }
        func allowed(_ word:String) -> Bool {
            let parts = word.split(separator:" ")
            return (1...2).contains(parts.count) && (3...32).contains(word.count) &&
                parts.allSatisfy { !excluded.contains($0.lowercased()) && $0.first?.isLetter == true &&
                    $0.last?.isLetter == true && $0.allSatisfy { $0.isLetter || "-'’".contains($0) } }
        }
        guard allowed(rule.phrase), allowed(rule.output) else { return nil }
        // Require one literal replacement, stable surrounding text and the
        // insertion point inside the edited word. Exclude addresses and code.
        let regex = try? NSRegularExpression(pattern:#"(?<![\p{L}\p{N}_@./$-])"# +
            NSRegularExpression.escapedPattern(for:rule.phrase) + #"(?![\p{L}\p{N}_@/-]|\.\w)"#)
        guard let matches = regex?.matches(in:original,range:NSRange(original.startIndex...,in:original)),
              matches.contains(where:{ match in
                  let end = match.range.location + rule.output.utf16.count
                  return sample.caret > match.range.location && sample.caret <= end &&
                      (original as NSString).replacingCharacters(in:match.range,with:rule.output) == sample.text
              }) else { return nil }
        let old = rule.phrase.lowercased().filter(\.isLetter)
        let new = rule.output.lowercased().filter(\.isLetter)
        let size = max(old.count,new.count)
        guard old.count >= 3, new.count >= 3 else { return nil }
        if old == new {
            // A simple sentence-capitalization change is not a global rule.
            if rule.phrase.dropFirst() == rule.output.dropFirst() && original.hasPrefix(rule.phrase) { return nil }
            return rule
        }
        guard ![old+"s",old+"ed",old+"ing"].contains(new),
              ![new+"s",new+"ed",new+"ing"].contains(old),
              !old.hasPrefix(new), !new.hasPrefix(old) else { return nil }
        let name = rule.output.first?.isUppercase == true && size >= 5
        let limit = name ? (size*3)/5 : max(1,size/3)
        return distance(old,new) <= limit ? rule : nil
    }

    static func canSave(_ item:Rule, rules:[Rule]) -> Bool {
        !rules.contains { r in
            r.phrase.caseInsensitiveCompare(item.phrase) == .orderedSame ||
            (!r.snippet && (r.output.caseInsensitiveCompare(item.phrase) == .orderedSame ||
                           r.phrase.caseInsensitiveCompare(item.output) == .orderedSame))
        }
    }
}

@MainActor final class LearningSession {
    private var task:Task<Void,Never>?
    func stop() { task?.cancel(); task = nil }

    func start(original:String, sample:@escaping ()->LearningSample?, save:@escaping (Rule)->Void) {
        stop()
        guard sample()?.text == original else { return }
        task = Task { @MainActor in
            var baseline = original
            var previous:String?
            var stable = 0
            for _ in 0..<75 {
                do { try await Task.sleep(for:.milliseconds(400)) } catch { return }
                guard !Task.isCancelled, let current = sample() else { return }
                if current.text != previous { previous = current.text; stable = 0; continue }
                stable += 1
                guard stable == 3, let rule = Learning.rule(baseline,current) else { continue }
                save(rule)
                baseline = current.text
            }
        }
    }
}
