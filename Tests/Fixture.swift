import Cocoa
let app=NSApplication.shared
app.setActivationPolicy(.accessory)
var wins=[NSWindow]()
for i in 0..<4 {let w=NSWindow(contentRect:NSRect(x:50+i*60,y:140,width:500,height:320),styleMask:[.titled,.closable,.resizable,.miniaturizable],backing:.buffered,defer:false);w.title="Autobj • \(i)";w.orderBack(nil);wins.append(w)}
DispatchQueue.main.asyncAfter(deadline:.now()+45){app.terminate(nil)}
app.run()
