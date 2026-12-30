import Foundation

// Opt-in speech checks. macOS voice versions can vary, so test the important
// words and edits, without requiring byte-for-byte punctuation.
@main struct SpeechExamples {
    static func main() async throws {
        let engine = Engine()
        let checks = [
            ["meet at 6"], ["Thursday", "5 p.m"], ["15 boxes"],
            ["Wispr Flow", "TinyFlow", "TinyASR", "Groq"],
            ["• Call Sam\n• Book tickets\n• Send the report"],
            ["five tickets to Sam"], ["meet at 7"], ["Zoe","can you please share"]
        ]
        var failed = 0
        for (i,words) in checks.enumerated() {
            let url = URL(fileURLWithPath:".build/example\(i+1).wav")
            let raw = try await engine.transcribe(url,language:"en",hints:Intelligence.vocabulary([],language:"en"))
            let clean = Intelligence.local(raw,language:"en")
            let pass = words.allSatisfy { clean.contains($0) } && !clean.localizedCaseInsensitiveContains("actually")
            if !pass { failed += 1 }
            print(pass ? "✓" : "Review", i+1, clean)
        }
        print("\(checks.count - failed) of \(checks.count) speech checks passed.")
        if failed > 0 { exit(1) }
    }
}
