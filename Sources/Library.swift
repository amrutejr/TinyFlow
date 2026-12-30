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
        let out = NSMutableString(string:text)
        for match in regex.matches(in:text,range:NSRange(text.startIndex...,in:text)).reversed() {
            let key = out.substring(with:match.range)
            if let rule = words.first(where:{ $0.phrase.caseInsensitiveCompare(key) == .orderedSame }) {
                out.replaceCharacters(in:match.range,with:rule.output)
            }
        }
        return out as String
    }
}

enum Tone: String, CaseIterable {
    case natural = "Natural", casual = "Casual", professional = "Professional", concise = "Concise"
    var instruction: String {
        switch self {
        case .natural: return "Preserve the speaker’s voice and phrasing."
        case .casual: return "Use a warm conversational tone and contractions."
        case .professional: return "Use polished, professional wording and complete sentences."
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
