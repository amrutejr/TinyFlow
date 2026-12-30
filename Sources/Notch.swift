import SwiftUI

// Borderless panels normally get pushed down below the menu bar.
private final class NotchPanel: NSPanel {
    override func constrainFrameRect(_ frameRect:NSRect,to screen:NSScreen?) -> NSRect { frameRect }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor final class Notch: ObservableObject {
    @Published var expanded = false
    @Published var samples = Array(repeating:0.0,count:24)
    @Published var message = ""
    @Published var recording = false
    @Published var preview = false
    @Published var seconds = 0
    @Published var failure = false
    private var panel: NSPanel?
    private var dismissal: Task<Void,Never>?
    private var simulation: Task<Void,Never>?
    let feedback = Feedback()

    func learned() {
        guard !recording && !preview else { return }
        present("Dictionary updated",warning:true)
        end("Dictionary updated")
    }

    func alert(_ title:String) {
        present(title,warning:true)
        end(title,failed:true)
    }

    func present(_ title:String, demo:Bool = false, warning:Bool = false) {
        simulation?.cancel()
        dismissal?.cancel()
        panel?.orderOut(nil)
        panel = nil
        expanded = false
        preview = demo
        message = title
        failure = false
        samples = Array(repeating:0,count:24)
        seconds = 0
        recording = !warning
        if !warning { feedback.play(.start) }
        guard let display = NSScreen.screens.first(where:{ $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main else { return }
        let cutout = (display.auxiliaryTopRightArea?.minX ?? 0) - (display.auxiliaryTopLeftArea?.maxX ?? 0)
        let layout = NotchLayout(screen:display.frame,visible:display.visibleFrame,safeTop:display.safeAreaInsets.top,cutoutWidth:cutout,bottom:UserDefaults.standard.bool(forKey:"bottomPill"))
        let window = NotchPanel(contentRect:layout.frame,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        window.level = NSWindow.Level(rawValue:NSWindow.Level.statusBar.rawValue+1)
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.isMovable = false
        window.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        window.contentView = NSHostingView(rootView:NotchView(model:self,layout:layout))
        window.setFrame(layout.frame,display:true)
        panel = window
        window.orderFrontRegardless()
        DispatchQueue.main.async { [weak self,weak window] in
            guard let self, self.panel === window else { return }
            self.expanded = true
        }
    }

    func meter(_ level:Double,seconds:Int) {
        if self.seconds != seconds { self.seconds = seconds }
        samples = Array(samples.dropFirst()) + [min(1,max(0,level))]
    }

    func processing(_ title:String) {
        if recording { feedback.play(.finish) }
        recording = false
        message = title
        panel?.ignoresMouseEvents = true
    }

    func end(_ title:String,discard:Bool = false,failed:Bool = false) {
        if discard { feedback.play(.discard) }
        recording = false
        preview = false
        failure = discard || failed
        message = title
        panel?.ignoresMouseEvents = true
        dismissal?.cancel()
        dismissal = Task {
            try? await Task.sleep(for:.milliseconds(failure ? 1250 : 760))
            guard !Task.isCancelled else { return }
            expanded = false
            try? await Task.sleep(for:.milliseconds(270))
            guard !Task.isCancelled else { return }
            panel?.orderOut(nil)
            panel = nil
        }
    }

    func stop(discard:Bool) {
        if preview {
            simulation?.cancel()
            if !discard { processing("Finishing…") }
            end(discard ? "Discarded" : "Preview complete",discard:discard)
        } else if recording { Dictation.shared.finish(cancel:discard) }
    }

    func demo() {
        present("Preview",demo:true)
        simulation = Task {
            for i in 0..<55 {
                try? await Task.sleep(for:.milliseconds(65))
                guard !Task.isCancelled else { return }
                let wave = abs(sin(Double(i)*0.73) * cos(Double(i)*0.21))
                meter(0.08+0.88*wave,seconds:i*65/1000)
            }
            processing("Transcribing…")
            try? await Task.sleep(for:.milliseconds(700))
            guard !Task.isCancelled else { return }
            end("Preview complete")
        }
    }
}

private struct NotchView: View {
    @ObservedObject var model: Notch
    let layout: NotchLayout
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        let width = layout.frame.width
        let open = model.expanded
        let radius: CGFloat = layout.attached ? 0 : 26
        ZStack(alignment:.top) {
            UnevenRoundedRectangle(topLeadingRadius:radius,bottomLeadingRadius:24,bottomTrailingRadius:24,topTrailingRadius:radius)
                .fill(.black)
                .frame(width:open ? width-16 : layout.restingWidth,height:layout.inset+(open ? 50 : 6))
                .shadow(color:.black.opacity(0.22),radius:4,y:3)
            Group {
                if model.recording {
                    HStack(spacing:10) {
                        action("xmark",label:"Discard",discard:true)
                        HStack(spacing:3) {
                            ForEach(model.samples.indices,id:\.self) { index in
                                Capsule().fill(mint.opacity(0.35+0.65*Double(index)/23))
                                    .frame(width:2,height:3+22*model.samples[index])
                            }
                        }.frame(height:28).animation(reduced ? nil : .linear(duration:0.07),value:model.samples)
                        VStack(alignment:.leading,spacing:2) {
                            HStack(spacing:5) {
                                Circle().fill(Color.orange).frame(width:6,height:6)
                                Text(String(format:"%d:%02d",model.seconds/60,model.seconds%60)).font(.system(size:13,weight:.semibold,design:.rounded)).monospacedDigit()
                            }
                            Text(model.message).font(.system(size:10,weight:.medium)).foregroundStyle(.white.opacity(0.73))
                        }.frame(width:76,alignment:.leading)
                        action("checkmark",label:"Finish",discard:false)
                    }
                } else {
                    HStack(spacing:10) {
                        if model.message.hasSuffix("…") { ProgressView().controlSize(.small).colorScheme(.dark) }
                        else { Image(systemName:model.failure ? "xmark.circle" : "checkmark.circle.fill").foregroundStyle(model.failure ? Color.orange : mint) }
                        Text(model.message).font(.system(size:13,weight:.medium)).lineLimit(1).minimumScaleFactor(0.8)
                    }.padding(.horizontal,16)
                }
            }.foregroundStyle(.white).frame(height:46).padding(.top,layout.inset+(layout.attached ? 0 : 2))
                .opacity(open ? 1 : 0).scaleEffect(open ? 1 : 0.82,anchor:.top)
        }.frame(width:width,height:layout.frame.height,alignment:.top)
            .animation(reduced ? nil : .spring(response:0.32,dampingFraction:0.82),value:open)
    }

    func action(_ icon:String,label:String,discard:Bool) -> some View {
        Button { model.stop(discard:discard) } label:{
            Image(systemName:icon).font(.system(size:12,weight:.bold))
                .foregroundStyle(discard ? .white : ink).frame(width:28,height:28)
                .background(discard ? Color.white.opacity(0.16) : mint,in:Circle())
                .contentShape(Circle())
        }.buttonStyle(.plain).help(label).accessibilityLabel(label)
    }
}
