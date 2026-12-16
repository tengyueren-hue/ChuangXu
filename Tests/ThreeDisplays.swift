import Cocoa
let app=NSApplication.shared
app.setActivationPolicy(.regular)
var windows=[NSWindow]()
func add(_ screen:NSScreen){
    let r=screen.visibleFrame
    let w=NSWindow(contentRect:NSRect(x:r.midX-255,y:r.midY-180,width:510,height:360),styleMask:[.titled,.closable,.resizable,.miniaturizable],backing:.buffered,defer:false)
    w.title="窗序布局测试 · "+screen.localizedName
    w.isReleasedWhenClosed=false
    w.setFrameOrigin(NSPoint(x:r.midX-255,y:r.midY-180))
    print(screen.localizedName,r,w.frame)
    w.orderBack(nil)
    windows.append(w)
}
for s in NSScreen.screens {add(s)}
DispatchQueue.main.asyncAfter(deadline:.now()+4){for w in windows {w.close()}}
DispatchQueue.main.asyncAfter(deadline:.now()+6){app.terminate(nil)}
app.run()
