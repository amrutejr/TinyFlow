import Foundation

struct Entry: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var text: String
    var raw: String
    var duration: Double
    var app: String
    var words: Int { text.split(whereSeparator: { $0.isWhitespace }).count }
}

struct Rule: Codable, Identifiable, Equatable {
    var id = UUID()
    var phrase: String
    var output: String
    var snippet: Bool

    var hintOnly:Bool { !snippet && phrase.isEmpty }

    func duplicates(_ other:Rule) -> Bool {
        guard id != other.id, snippet == other.snippet else { return false }
        if hintOnly || other.hintOnly {
            return hintOnly && other.hintOnly && output.caseInsensitiveCompare(other.output) == .orderedSame
        }
        return phrase.caseInsensitiveCompare(other.phrase) == .orderedSame
    }

    static func expand(_ text: String, rules: [Rule]) -> String? {
        let trim = CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters)
        return rules.first { $0.snippet && $0.phrase.trimmingCharacters(in:trim)
            .caseInsensitiveCompare(text.trimmingCharacters(in:trim)) == .orderedSame }?.output
    }

    static func correct(_ text: String, rules: [Rule]) -> String {
        let words = rules.filter { !$0.snippet && !$0.phrase.isEmpty }.sorted { $0.phrase.count > $1.phrase.count }
        guard !words.isEmpty else { return text }
        let pattern = words.map { NSRegularExpression.escapedPattern(for:$0.phrase) }.joined(separator:"|")
        guard let regex = try? NSRegularExpression(pattern:#"(?<![\p{L}\p{N}_])(?:"# + pattern + #")(?![\p{L}\p{N}_])"#,options:.caseInsensitive) else { return text }
        // Dictionary corrections should not rewrite addresses, paths or code.
        let protected = try! NSRegularExpression(pattern:#"(?i)https?://\S+|[\w.+-]+@[\w.-]+\.\w+|(?:[\w.-]+/)+[\w.-]+|[\w-]+(?:\.[\w-]+)+|\x60[^\x60]*\x60"#)
        let ranges = protected.matches(in:text,range:NSRange(text.startIndex...,in:text)).map(\.range)
        let out = NSMutableString(string:text)
        for match in regex.matches(in:text,range:NSRange(text.startIndex...,in:text)).reversed() {
            guard !ranges.contains(where:{ NSIntersectionRange($0,match.range).length > 0 }) else { continue }
            let key = out.substring(with:match.range)
            if let rule = words.first(where:{ $0.phrase.caseInsensitiveCompare(key) == .orderedSame }) {
                out.replaceCharacters(in:match.range,with:rule.output)
            }
        }
        return out as String
    }
}

enum Tone: String, CaseIterable {
    case automatic = "Automatic", natural = "Natural", casual = "Casual", professional = "Professional", concise = "Concise", technical = "Technical"

    // Only a style instruction goes to the remote editor. No application
    // identifier, page title, document contents or clipboard data is sent.
    func resolved(for bundle:String?) -> Tone {
        guard self == .automatic else { return self }
        switch bundle?.lowercased() {
        case "com.apple.mail", "com.microsoft.outlook", "com.readdle.smartemail-macos",
             "com.superhuman.electron", "org.mozilla.thunderbird": return .professional
        case "com.apple.ichat", "com.tinyspeck.slackmacgap", "com.hnc.discord",
             "net.whatsapp.whatsapp", "ru.keepcoder.telegram", "org.whispersystems.signal-desktop": return .casual
        case "com.apple.dt.xcode", "com.microsoft.vscode", "com.todesktop.230313mzl4w4u92",
             "com.apple.terminal", "com.googlecode.iterm2", "dev.zed.zed", "com.openai.codex",
             "com.mitchellh.ghostty", "com.sublimetext.4": return .technical
        default: return .natural
        }
    }

    var instruction: String {
        switch self {
        case .automatic: return "Use a casual tone in chat, professional wording in mail and technical wording in code editors. Use Natural elsewhere."
        case .technical: return "Keep code, prompts, commands, flags and case-sensitive terms exact. Avoid adding punctuation to a command."
        case .natural: return "Preserve the speaker’s voice and phrasing."
        case .casual: return "Keep chat messages conversational. Preserve short replies and use contractions naturally."
        case .professional: return "Use clear, professional sentences. Keep dictated greetings and sign-offs without inventing any."
        case .concise: return "Make the wording brief while retaining all meaningful details."
        }
    }
}

enum LocalStore {
    static func read<T:Decodable>(_ name:String, fallback:T) -> T {
        guard let data = UserDefaults.standard.data(forKey:name),
              let result = try? JSONDecoder().decode(T.self,from:data) else { return fallback }
        return result
    }
    static func save<T:Encodable>(_ item:T, as name:String) {
        if let data = try? JSONEncoder().encode(item) { UserDefaults.standard.set(data,forKey:name) }
    }
}
