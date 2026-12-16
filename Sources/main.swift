import SwiftUI
import Cocoa

final class WindowManagerApp:NSApplication {
    override func sendEvent(_ event:NSEvent){
        if (event.type == .keyDown || event.type == .leftMouseDown) && Engine.shared.recordKey(event) {return}
        super.sendEvent(event)
    }
}
final class MenuPanel:NSPanel {
    override var canBecomeKey:Bool {true}
    override func cancelOperation(_ sender:Any?) {orderOut(nil)}
}
final class Delegate:NSObject,NSApplicationDelegate {
    let item=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
    let panel=MenuPanel(contentRect:NSRect(x:0,y:0,width:352,height:700),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    let settings=NSWindow(contentRect:NSRect(x:0,y:0,width:850,height:730),styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
    var monitor:Any?
    func applicationDidFinishLaunching(_ notification:Notification){
        let e=Engine.shared
        e.prefs.applyAppearance()
        item.button?.image=NSImage(systemSymbolName:"rectangle.split.2x2",accessibilityDescription:"窗序")
        item.button?.target=self;item.button?.action=#selector(toggle)
        item.button?.toolTip="窗序 · 自动平铺"
        panel.isOpaque=false;panel.backgroundColor = .clear;panel.hasShadow=true
        panel.level = .popUpMenu;panel.hidesOnDeactivate=false
        panel.collectionBehavior=[.moveToActiveSpace,.fullScreenAuxiliary,.transient]
        panel.contentView=NSHostingView(rootView:Panel().background(.regularMaterial,in:RoundedRectangle(cornerRadius:20)))
        settings.title="窗序设置";settings.titlebarAppearsTransparent=true;settings.titleVisibility = .hidden
        settings.isReleasedWhenClosed=false
        settings.contentView=NSHostingView(rootView:Panel(detail:true))
        settings.minSize=NSSize(width:756,height:570)
        settings.setContentSize(NSSize(width:850,height:730))
        settings.center()
        settings.setFrameAutosaveName("AutobjSettings2")
        e.openSettings={ [weak self] page in
            guard let self else{return}
            self.panel.orderOut(nil)
            e.refreshSamples()
            e.page=page
            NSApp.activate(ignoringOtherApps:true)
            self.settings.makeKeyAndOrderFront(nil)
        }
        monitor=NSEvent.addGlobalMonitorForEvents(matching:[.leftMouseDown,.rightMouseDown]){[weak self] _ in
            guard let self,self.panel.isVisible else{return}
            if !self.panel.frame.contains(NSEvent.mouseLocation){self.panel.orderOut(nil)}
        }
        NotificationCenter.default.addObserver(forName:NSWindow.didResignKeyNotification,object:settings,queue:.main){_ in
            e.finishRecording()
        }
        NSEvent.addLocalMonitorForEvents(matching:.keyDown){event in
            if event.modifierFlags.intersection(.deviceIndependentFlagsMask)==[.command] {
                if event.keyCode==43 {e.openSettings?(0);return nil}
                if event.keyCode==13 {event.window?.performClose(nil);return nil}
            }
            return event
        }
        e.start()
        if !e.enabled {DispatchQueue.main.asyncAfter(deadline:.now()+0.35){self.show()}}
    }
    func show(){
        guard let frame=item.button?.window?.frame else{return}
        let e=Engine.shared,mouse=NSEvent.mouseLocation
        guard let screen=NSScreen.screens.first(where:{$0.frame.contains(mouse)}) ?? NSScreen.main else{return}
        if let d=e.screens.first(where:{$0.frame.contains(e.pointer)}) {e.selected=d.id}
        e.refreshSamples()
        let r=screen.visibleFrame
        let cx=screen.frame.contains(CGPoint(x:frame.midX,y:frame.midY)) ? frame.midX:mouse.x
        let h=min(720,r.height-16)
        panel.setFrame(NSRect(x:max(r.minX+8,min(r.maxX-360,cx-176)),y:r.maxY-h-6,width:352,height:h),display:true)
        panel.makeKeyAndOrderFront(nil)
        e.count("打开面板")
    }
    @objc func toggle(){if panel.isVisible {panel.orderOut(nil)} else {show()}}
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {Engine.shared.openSettings?(0);return true}
    func applicationWillTerminate(_ notification:Notification){Engine.shared.restorePanel();Engine.shared.unpark()}
}
let app=WindowManagerApp.shared
app.setActivationPolicy(.accessory)
let delegate=Delegate()
app.delegate=delegate
app.run()
