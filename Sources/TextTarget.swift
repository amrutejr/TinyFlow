import AppKit
import Carbon

// Bind the destination on release. Never use a mouse click or
// replace an entire field's value to simulate insertion.
@MainActor struct TextTarget {
    private static var recent:(field:AXUIElement,join:DictationJoin)?
    static func clearJoin() { recent = nil }
    let pid: pid_t
    private let field: AXUIElement?
    private let point: CGPoint?
    private var pointed: Bool { point != nil }
    private let origin: pid_t
    private let window: AXUIElement?
    private static func focusedWindow(_ pid:pid_t) -> AXUIElement? {
        element(AXUIElementCreateApplication(pid),kAXFocusedWindowAttribute)
    }
    private static func opaqueEditor(_ field:AXUIElement) -> Bool {
        let role = attribute(field,kAXRoleAttribute) as? String ?? ""
        return ["AXGroup","AXWebArea","AXScrollArea","AXDocument","AXWindow","AXUnknown","AXApplication","AXLayoutArea"].contains(role)
    }

    private static func attribute(_ node:AXUIElement,_ name:String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(node,name as CFString,&result) == .success else { return nil }
        return result
    }
    private static func element(_ node:AXUIElement,_ name:String) -> AXUIElement? {
        guard let value = attribute(node,name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }
    private static func settable(_ node:AXUIElement,_ name:String) -> Bool {
        var yes = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(node,name as CFString,&yes) == .success && yes.boolValue
    }
    private static func secure(_ node:AXUIElement) -> Bool {
        (attribute(node,kAXSubroleAttribute) as? String) == kAXSecureTextFieldSubrole ||
        (attribute(node,"AXProtectedContent") as? Bool) == true
    }
    private static func editable(_ node:AXUIElement) -> Bool {
        let role = attribute(node,kAXRoleAttribute) as? String ?? ""
        guard !secure(node), attribute(node,kAXEnabledAttribute) as? Bool != false else { return false }
        return ["AXTextArea","AXTextField","AXComboBox","AXSearchField"].contains(role)
            || settable(node,kAXSelectedTextAttribute)
            || (attribute(node,"AXEditable") as? Bool == true)
    }
    private static func focused(_ pid:pid_t) -> AXUIElement? {
        element(AXUIElementCreateApplication(pid),kAXFocusedUIElementAttribute)
    }

    static func capture(front:pid_t,point:CGPoint?) -> TextTarget? {
        guard AXIsProcessTrusted(), !IsSecureEventInputEnabled() else { return nil }
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system,0.35)
        if let point {
            var hit: AXUIElement?
            if AXUIElementCopyElementAtPosition(system,Float(point.x),Float(point.y),&hit) == .success {
                for _ in 0..<12 {
                    guard let item = hit else { break }
                    var pid:pid_t = 0
                    guard AXUIElementGetPid(item,&pid) == .success, pid > 0, pid != getpid() else { break }
                    if secure(item) { return nil }
                    if editable(item) {
                        return TextTarget(pid:pid,field:item,point:point,origin:front,window:element(item,kAXWindowAttribute) ?? focusedWindow(pid))
                    }
                    hit = element(item,kAXParentAttribute)
                }
            }
        }
        guard front != getpid() else { return nil }
        var field = focused(front)
        if let current = field {
            guard !secure(current) else { return nil }
            if !editable(current) && !opaqueEditor(current) {
                // Some web editors report the static text child containing the caret.
                var parent = element(current,kAXParentAttribute)
                field = nil
                for _ in 0..<8 {
                    guard let node = parent, !secure(node) else { return nil }
                    if editable(node) { field = node; break }
                    parent = element(node,kAXParentAttribute)
                }
                guard field != nil else { return nil }
            }
        }
        // Browser and Electron editors can expose only the containing window.
        let window = focusedWindow(front)
        guard field != nil || window != nil else { return nil }
        return TextTarget(pid:front,field:field,point:nil,origin:front,window:window)
    }

    private func matches() -> Bool {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              !IsSecureEventInputEnabled(), AXIsProcessTrusted() else { return false }
        let current = Self.focused(pid)
        if let current, Self.secure(current) { return false }
        if let current, let field, CFEqual(field,current) { return true }
        guard let window, let active = Self.focusedWindow(pid), CFEqual(window,active) else { return false }
        if let field, let current {
            // Web content may hand focus to a descendant of the editable wrapper.
            var node = Self.element(current,kAXParentAttribute)
            for _ in 0..<8 {
                guard let parent = node else { break }
                if CFEqual(parent,field) && Self.editable(field) { return true }
                node = Self.element(parent,kAXParentAttribute)
            }
            if Self.editable(current) {
                var ancestor = Self.element(field,kAXParentAttribute)
                for _ in 0..<6 {
                    guard let parent = ancestor else { break }
                    if CFEqual(parent,current) { return true }
                    ancestor = Self.element(parent,kAXParentAttribute)
                }
            }
            return !pointed && Self.opaqueEditor(field) && Self.opaqueEditor(current)
        }
        return !pointed && field == nil && (current == nil || current.map(Self.opaqueEditor) == true)
    }

    private func selectedRange() -> CFRange? {
        guard let field, let value = Self.attribute(field,kAXSelectedTextRangeAttribute),
              CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(value as! AXValue,.cfRange,&range), range.location >= 0 else { return nil }
        return range
    }

    private func position() -> EditorPosition? {
        guard let field, let range = selectedRange() else { return nil }
        return EditorPosition(selection:NSRange(location:range.location,length:range.length),
            count:Self.attribute(field,kAXNumberOfCharactersAttribute) as? Int)
    }

    private func read(_ range:NSRange) -> String? {
        var r = CFRange(location:range.location,length:range.length)
        guard let field, let param = AXValueCreate(.cfRange,&r) else { return nil }
        var value:CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(field,kAXStringForRangeParameterizedAttribute as CFString,param,&value) == .success else { return nil }
        return value as? String
    }

    func spellingHints() -> [String] {
        guard matches(),let field,let current = Self.focused(pid),CFEqual(current,field),
              Self.editable(field),let selection = selectedRange(),selection.length == 0,
              selection.location > 0 else { return [] }
        let size = min(256,selection.location)
        let start = selection.location-size
        guard let context = read(NSRange(location:start,length:size)) else { return [] }
        // A truncated first token may be the tail of an address or credential.
        let usable = start == 0 ? context : String(context.drop(while:{ !$0.isWhitespace }))
        return Intelligence.nearbyTerms(usable)
    }

    private func isWebEditor() -> Bool {
        var node = field
        for _ in 0..<16 {
            guard let current = node else { break }
            let role = Self.attribute(current,kAXRoleAttribute) as? String
            if role == "AXWebArea" { return true }
            if role == "AXWindow" || role == "AXApplication" { break }
            node = Self.element(current,kAXParentAttribute)
        }
        return false
    }

    private func pasteItem() -> AXUIElement? {
        guard let bar = Self.element(AXUIElementCreateApplication(pid),kAXMenuBarAttribute) else { return nil }
        func children(_ item:AXUIElement) -> [AXUIElement] {
            Self.attribute(item,kAXChildrenAttribute) as? [AXUIElement] ?? []
        }
        // Search the Edit menu only. Never press an unrelated custom shortcut.
        for top in children(bar) {
            guard let title = Self.attribute(top,kAXTitleAttribute) as? String,
                  ["Edit","Édition","Bearbeiten","Editar","Edición","Modifica","編集","编辑","編輯","Bewerken","Правка"].contains(title),
                  let menu = children(top).first else { continue }
            for item in children(menu) {
                guard let name = Self.attribute(item,kAXTitleAttribute) as? String,
                      Insertion.isPaste(title:name,key:Self.attribute(item,kAXMenuItemCmdCharAttribute) as? String,
                          modifiers:Self.attribute(item,kAXMenuItemCmdModifiersAttribute) as? Int,
                          enabled:Self.attribute(item,kAXEnabledAttribute) as? Bool == true) else { continue }
                return item
            }
        }
        return nil
    }

    // Keep the exact AX object that received the insertion, including when
    // the original web element was replaced during transcription.
    func insert(_ text:String, join:Bool = false, observe:((String,@escaping ()->LearningSample?)->Void)? = nil) async -> Delivery {
        // A web framework can replace the field during transcription. Only
        // rebind at the original point in the same window and process.
        if let point, let field, Self.attribute(field,kAXRoleAttribute) == nil,
           let window, let replacement = Self.capture(front:origin,point:point),
           replacement.pointed, replacement.pid == pid,
           let newWindow = replacement.window, CFEqual(window,newWindow) {
            return await replacement.deliver(text,join:false,observe:observe)
        }
        return await deliver(text,join:join,observe:observe)
    }

    private func deliver(_ input:String, join:Bool, observe:((String,@escaping ()->LearningSample?)->Void)?) async -> Delivery {
        let prior = Self.recent
        Self.clearJoin()
        guard AXIsProcessTrusted(), !IsSecureEventInputEnabled(),
              let active = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              active == pid || active == origin else { return .blocked }
        let alreadyFocused = matches()
        if !alreadyFocused {
            guard pointed, let field, Self.editable(field) else { return .blocked }
            if active != pid {
                AXUIElementSetAttributeValue(AXUIElementCreateApplication(pid),kAXFrontmostAttribute as CFString,kCFBooleanTrue)
            }
            if let window { AXUIElementPerformAction(window,kAXRaiseAction as CFString) }
            AXUIElementSetAttributeValue(field,kAXFocusedAttribute as CFString,kCFBooleanTrue)
            for attempt in 0..<20 {
                if matches() { break }
                if attempt == 5 && NSWorkspace.shared.frontmostApplication?.processIdentifier == pid {
                    AXUIElementSetAttributeValue(field,kAXFocusedAttribute as CFString,kCFBooleanTrue)
                }
                try? await Task.sleep(for:.milliseconds(25))
            }
            guard matches() else { return .blocked }
            if let count = Self.attribute(field,kAXNumberOfCharactersAttribute) as? Int, count > 0 {
                var range = CFRange(location:count,length:0)
                if let end = AXValueCreate(.cfRange,&range) {
                    AXUIElementSetAttributeValue(field,kAXSelectedTextRangeAttribute as CFString,end)
                }
            }
            if let selected = selectedRange(), selected.length > 0 { return .blocked }
        }
        guard matches() else { return .blocked }
        let initial = position()
        var text = input
        if join, alreadyFocused, let prior, let initial, let field, CFEqual(prior.field,field) {
            text = prior.join.joining(input,at:initial,now:ProcessInfo.processInfo.systemUptime,read:read)
        }
        func changed() -> Bool {
            guard matches(), let initial else { return false }
            return initial.verifies(text,after:position(),read:read)
        }
        func finish(_ outcome:Delivery) -> Delivery {
            if outcome == .verified, join, let field, let final = position(), matches() {
                Self.recent = (field,DictationJoin(text:text,end:final,time:ProcessInfo.processInfo.systemUptime))
            }
            if outcome == .verified, let observe, let field, let initial, let count = position()?.count,
               text.utf16.count <= 2048, Self.editable(field) {
                let region = CorrectionWindow(start:initial.selection.location,count:count,length:text.utf16.count)
                observe(text) {
                    guard matches(), let focused = Self.focused(pid), CFEqual(field,focused),
                          !Self.secure(field), let now = position(), let total = now.count,
                          let range = region.range(count:total,selection:now.selection),
                          let value = read(range), value.utf16.count == range.length else { return nil }
                    return LearningSample(text:value,caret:now.selection.location-region.start)
                }
            }
            return outcome
        }
        // Recheck both focus and the caret after any menu lookup or modifier wait.
        func stillAtCaret() -> Bool {
            matches() && (initial == nil || position() == initial)
        }
        let outcome = await Insertion.route(web:initial?.count != nil && isWebEditor(),
                                            before:initial,canPost:CGPreflightPostEventAccess(),
            direct:{
                guard let field, let initial, Self.settable(field,kAXSelectedTextAttribute) else { return nil }
                return await Insertion.direct(text,before:initial,valid:matches,position:position,read:read) {
                    AXUIElementSetAttributeValue(field,kAXSelectedTextAttribute as CFString,text as CFString)
                }
            }, shortcut:{
                await DeliveryService.deliver(text,valid:stillAtCaret,changed:changed)
            }, menu:{
                guard let item = pasteItem() else { return nil }
                return await Insertion.menu(text,board:.general,valid:stillAtCaret,press:{
                    AXUIElementPerformAction(item,kAXPressAction as CFString)
                },changed:changed)
            })
        return finish(outcome)
    }
}
