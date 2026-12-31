import AVFoundation

struct DecodedSpeech {
    private struct Word:Decodable {
        let text:String
        let join:Bool?
    }
    private(set) var text = ""
    mutating func append(_ data:Data) throws {
        for word in try JSONDecoder().decode([Word].self,from:data) where !word.text.isEmpty {
            if word.join != true && text.last?.isWhitespace == false && word.text.first?.isWhitespace == false {
                text.append(" ")
            }
            text += word.text
        }
    }
}

enum SpeechError: Error { case audio, engine }

// Keep all calls into the model serialized and off the UI thread.
actor Engine {
    private var model: OpaquePointer?
    private(set) var paragraphsEnabled = false
    deinit { tinyasr_free(model) }

    private func load() throws -> OpaquePointer {
        if let model { return model }
        guard let root = Bundle.main.resourceURL else { throw SpeechError.engine }
        var error = [CChar](repeating:0,count:512)
        guard let ptr = tinyasr_load_file(root.appendingPathComponent("speech.tzf").path,
                                          root.appendingPathComponent("vad.onnx").path,&error,512)
        else { throw SpeechError.engine }
        tinyasr_set_threads(ptr,4)
        model = ptr
        return ptr
    }

    // Change the optional formatter only between sessions on this actor.
    // If the resource is missing, the speech model still works on its own.
    private func configureParagraphs(_ enabled:Bool) throws {
        let model = try load()
        guard enabled != paragraphsEnabled else { return }
        var error = [CChar](repeating:0,count:512)
        if enabled, let root = Bundle.main.resourceURL {
            let path = root.appendingPathComponent("tinypar.tpar").path
            paragraphsEnabled = tinyasr_set_para_file(model,path,&error,512) == 1
        } else if tinyasr_set_para_file(model,nil,&error,512) == 1 {
            paragraphsEnabled = false
        }
    }

    // Load during recording so the first Fn release does not pay the model load cost.
    func prepare(paragraphs:Bool = true) { try? configureParagraphs(paragraphs) }

    func transcribe(_ url: URL, language: String, hints: String = "", nearby:[String] = [], paragraphs:Bool = true) throws -> String {
        try configureParagraphs(paragraphs)
        let first = try decode(url,language:language,hints:hints,nearby:nearby,padded:true)
        // TinyASR's voice detector can reject short utterances depending on
        // the frame alignment. Retry the original samples only if nothing survived.
        if !first.isEmpty { return first }
        return try decode(url,language:language,hints:hints,nearby:nearby,padded:false)
    }

    private func decode(_ url:URL,language:String,hints:String,nearby:[String],padded:Bool) throws -> String {
        let file = try AVAudioFile(forReading:url)
        let format = file.processingFormat
        guard format.sampleRate == 16000, format.channelCount == 1,
              file.length > 0, file.length <= 16000 * 310,
              let buffer = AVAudioPCMBuffer(pcmFormat:format,frameCapacity:16000)
        else { throw SpeechError.audio }
        var error = [CChar](repeating:0,count:512)
        guard let session = tinyasr_file_new(try load(),language,4,&error,512) else { throw SpeechError.engine }
        defer { tinyasr_file_free(session) }
        if !nearby.isEmpty {
            tinyasr_file_set_context(session,hints,nearby.joined(separator:", "),nil,1.2)
        } else if !hints.isEmpty {
            tinyasr_file_set_context(session,hints,nil,nil,1.2)
        }
        var speech = DecodedSpeech()
        func drain() throws {
            while let result = tinyasr_file_next(session) {
                let data = Data(bytes:result,count:strlen(result))
                try speech.append(data)
            }
        }
        // Give the voice detector context at a hard recording boundary. These
        // are silence samples, not extra microphone time before or after Fn.
        func silence(_ frames:Int) throws {
            [Float](repeating:0,count:frames).withUnsafeBufferPointer {
                tinyasr_file_push(session,$0.baseAddress,$0.count)
            }
            try drain()
        }
        if padded { try silence(1600) }
        while file.framePosition < file.length {
            try file.read(into:buffer,frameCount:buffer.frameCapacity)
            guard buffer.frameLength > 0, let samples = buffer.floatChannelData?[0] else { throw SpeechError.audio }
            tinyasr_file_push(session,samples,Int(buffer.frameLength))
            try drain()
        }
        if padded { try silence(5600) }
        tinyasr_file_finish(session)
        try drain()
        return speech.text.trimmingCharacters(in:.whitespacesAndNewlines)
    }
}
