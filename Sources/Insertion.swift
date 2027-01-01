import Cocoa

/// A revision records only that an interaction occurred. No key or pointer
/// data is retained. An app switch and return also invalidate a pending paste.
struct InputRevision: Equatable {
    private var revision: UInt64 = 0
    mutating func advance() { revision &+= 1 }
    func mayDeliver(since release:Self) -> Bool { self == release }
}

/// Read only the caret, length and newly inserted range. Never replace the document.
struct EditorPosition: Equatable {
    let selection: NSRange
    let count: Int?

    func verifies(_ text:String, after:EditorPosition?, read:(NSRange)->String?) -> Bool {
        let length = text.utf16.count
        guard let after, after.selection.length == 0, selection.location >= 0,
              selection.location <= Int.max - length,
              after.selection.location == selection.location + length else { return false }
        if let actual = read(NSRange(location:selection.location,length:length)) {
            return actual == text
        }
        guard let count, let end = after.count, end != count else { return false }
        return end - count == length - selection.length
    }
}

@MainActor enum Insertion {
    // Web and virtualized controls can acknowledge AX writes and menu actions
    // without delivering an input event to the editor. Use its normal paste
    // shortcut first there. Never send a second paste after a possible write.
    static func route(web:Bool, before:EditorPosition?, canPost:Bool,
                      direct:() async -> Delivery?, shortcut:() async -> Delivery,
                      menu:() async -> Delivery?) async -> Delivery {
        let native = !web && before?.count != nil
        if native, let result = await direct() { return result }
        if canPost { return await shortcut() }
        if let result = await menu() { return result }
        if !native, let result = await direct() { return result }
        return .blocked
    }

    // A nil result is the only signal that it is safe to try Paste.
    static func direct(_ text:String, before:EditorPosition, valid:()->Bool,
                       position:()->EditorPosition?, read:(NSRange)->String?,
                       write:()->AXError) async -> Delivery? {
        guard valid(), position() == before else { return .blocked }
        let result = write()
        switch result {
        case .attributeUnsupported, .notImplemented, .illegalArgument, .actionUnsupported:
            return nil
        case .success, .cannotComplete, .failure: break
        default: return .blocked
        }
        // Some controls acknowledge AXSelectedText without implementing it.
        // Retry only a confirmed no-op. Timeouts and changed selections are ambiguous.
        for delay in [0,40,100,180] {
            if delay > 0 { try? await Task.sleep(for:.milliseconds(delay)) }
            guard valid() else { return .uncertain }
            let now = position()
            if before.verifies(text,after:now,read:read) { return .verified }
            if now != before { return .uncertain }
        }
        guard result == .success, before.count != nil, before.selection.length == 0 else {
            return .uncertain
        }
        return nil
    }

    static func isPaste(title:String, key:String?, modifiers:Int?, enabled:Bool) -> Bool {
        guard enabled, modifiers == nil || modifiers == 0 else { return false }
        if title == "Paste" { return key == nil || key == "" || key?.lowercased() == "v" }
        return key?.lowercased() == "v" && modifiers == 0
    }

    // Use eager plain text for AXPress. A synchronous Paste action can deadlock
    // if the editor must call back to the waiting main thread to get its data.
    static func menu(_ text:String, board:NSPasteboard, valid:()->Bool,
                     press:()->AXError, changed:()->Bool) async -> Delivery? {
        guard valid(), let saved = DeliveryService.snapshot(board), valid() else { return .blocked }
        let item = NSPasteboardItem()
        guard item.setString(text,forType:.string) else { return nil }
        item.setData(Data(),forType:.init("org.nspasteboard.TransientType"))
        board.clearContents()
        guard board.writeObjects([item]) else {
            if !saved.isEmpty { board.writeObjects(saved) }
            return .blocked
        }
        let revision = board.changeCount
        defer {
            if board.changeCount == revision {
                board.clearContents()
                if !saved.isEmpty { board.writeObjects(saved) }
            }
        }
        try? await Task.sleep(for:.milliseconds(35))
        guard valid(), board.changeCount == revision else { return .blocked }
        let result = press()
        switch result {
        case .actionUnsupported, .notImplemented, .illegalArgument, .invalidUIElement: return nil
        case .success, .cannotComplete, .failure: break
        default: return .blocked
        }
        for delay in [70,130,250,350] {
            try? await Task.sleep(for:.milliseconds(delay))
            if changed() { return .verified }
            if board.changeCount != revision { return .uncertain }
        }
        return result == .success ? .requested : .uncertain
    }
}
