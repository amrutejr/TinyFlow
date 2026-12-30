import Foundation

struct NotchLayout {
    let frame: CGRect
    let inset: CGFloat
    let attached: Bool
    let restingWidth: CGFloat
    init(screen:CGRect,visible:CGRect,safeTop:CGFloat,cutoutWidth:CGFloat,bottom:Bool) {
        attached = safeTop > 0 && !bottom
        inset = attached ? safeTop : 0
        restingWidth = attached ? max(156,cutoutWidth) : 88
        let width = max(338,restingWidth+54)
        let height = inset + 60
        let y = bottom ? visible.minY+20 : (attached ? screen.maxY : visible.maxY-8)-height
        frame = CGRect(x:(screen.midX-width/2).rounded(),y:y,width:width,height:height)
    }
}
