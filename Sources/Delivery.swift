import Cocoa
import Carbon

enum Delivery: Equatable {
    case verified, requested, blocked, uncertain, copied
    var sent: Bool { self == .verified || self == .requested }
    var label: String {
        switch self {
        case .verified: return "Inserted"
        case .requested: return "Paste requested"
        case .blocked: return "Could not reach the text box"
        case .copied: return "Copied · Press ⌘V to paste"
        case .uncertain: return "Check the text box"
        }
    }
}

// A pasteboard reader can be a clipboard manager. A read alone does not
// prove the destination changed, and an ambiguous paste must not be repeated.
final class PasteContent: NSObject, NSPasteboardItemDataProvider, @unchecked Sendable {
    private let value: String
    private let lock = NSLock()
    private var requested = false
    init(_ value:String) { self.value = value }
    var read: Bool { lock.withLock { requested } }
    func pasteboard(_ pasteboard:NSPasteboard?,item:NSPasteboardItem,provideDataForType type:NSPasteboard.PasteboardType) {
        item.setString(value,forType:type)
        lock.withLock { requested = true }
    }
}

@MainActor enum DeliveryService {
    static func snapshot(_ pb:NSPasteboard) -> [NSPasteboardItem]? {
        let previousCount = pb.changeCount
        var saved = [NSPasteboardItem]()
        for item in pb.pasteboardItems ?? [] {
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType:type) { copy.setData(data,forType:type) }
            }
            if !copy.types.isEmpty { saved.append(copy) }
        }
        return previousCount == pb.changeCount ? saved : nil
    }

    static func deliver(_ text:String,valid:()->Bool,changed:()->Bool) async -> Delivery {
        // Let Fn and any modifier used by the shortcut settle before Cmd-V.
        let held: CGEventFlags = [.maskAlternate,.maskControl,.maskShift,.maskCommand,.maskSecondaryFn]
        for _ in 0..<25 {
            if CGEventSource.flagsState(.hidSystemState).intersection(held).isEmpty { break }
            try? await Task.sleep(for:.milliseconds(20))
        }
        guard valid(), CGEventSource.flagsState(.hidSystemState).intersection(held).isEmpty else { return .blocked }
        let pb = NSPasteboard.general
        guard let saved = snapshot(pb), valid() else { return .blocked }
        let content = PasteContent(text)
        let item = NSPasteboardItem()
        guard item.setDataProvider(content,forTypes:[.string]) else { return .blocked }
        pb.clearContents()
        guard pb.writeObjects([item]) else {
            if !saved.isEmpty { pb.writeObjects(saved) }
            return .blocked
        }
        let revision = pb.changeCount
        defer {
            if pb.changeCount == revision {
                pb.clearContents()
                if !saved.isEmpty { pb.writeObjects(saved) }
            }
        }
        try? await Task.sleep(for:.milliseconds(55))
        let source = CGEventSource(stateID:.privateState)
        guard let cmdDown = CGEvent(keyboardEventSource:source,virtualKey:55,keyDown:true),
              let keyDown = CGEvent(keyboardEventSource:source,virtualKey:9,keyDown:true),
              let keyUp = CGEvent(keyboardEventSource:source,virtualKey:9,keyDown:false),
              let cmdUp = CGEvent(keyboardEventSource:source,virtualKey:55,keyDown:false),
              valid(), pb.changeCount == revision,
              CGEventSource.flagsState(.hidSystemState).intersection(held).isEmpty else { return .blocked }
        cmdDown.flags = .maskCommand
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        cmdUp.flags = []
        let earlyRead = content.read
        cmdDown.post(tap:.cghidEventTap)
        try? await Task.sleep(for:.milliseconds(12))
        guard valid(), pb.changeCount == revision else {
            cmdUp.post(tap:.cghidEventTap)
            return .blocked
        }
        keyDown.post(tap:.cghidEventTap)
        try? await Task.sleep(for:.milliseconds(12))
        keyUp.post(tap:.cghidEventTap)
        try? await Task.sleep(for:.milliseconds(10))
        cmdUp.post(tap:.cghidEventTap)
        for i in 1...24 {
            try? await Task.sleep(for:.milliseconds(50))
            guard pb.changeCount == revision else { return .uncertain }
            if i >= 5 && (content.read || i % 5 == 0) {
                if changed() { return .verified }
                if content.read && !earlyRead && i >= 10 { return .requested }
            }
        }
        if changed() { return .verified }
        if !content.read && pb.changeCount == revision && (UserDefaults.standard.object(forKey:"copyFallback") as? Bool ?? true) && !IsSecureEventInputEnabled() {
            pb.clearContents()
            if pb.setString(text,forType:.string) { return .copied }
        }
        return .uncertain
    }
}
