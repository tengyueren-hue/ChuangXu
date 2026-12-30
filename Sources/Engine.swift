import ServiceManagement
import Cocoa
import SwiftUI

struct Slot:Codable {var app:String,screen:String,tile:Int}
struct Setup:Codable {var config:[String:Config],slots:[Slot]}
struct Settings:Codable {
    var screens=[String:Config](),defaults=Config()
    var known=[String:Monitor]()
    var grip=true, border=true, hover=false, dim=false
    var excluded=Set<String>(),rules=[String:[String]](),minimum=[String:CGSize]()
    var saved=[String:Setup]()
    var mods=0
    var outline:String?,tint:Int?,lineWidth:Double?,shade:Double?,backdrop:Int?,hoverDelay:Double?,theme:Int?
    var linkedInsets:Bool?,recordActivity:Bool?,keyOverrides:[Int:KeySpec]?
    var highlight:String {border ? (outline ?? "当前窗口") : "关闭"}
    static let colors:[NSColor]=[.controlAccentColor,.systemBlue,.systemPurple,.systemPink,.systemOrange,.systemGreen]
    var accent:NSColor {Self.colors[tint ?? 0,safe:true] ?? .controlAccentColor}
    var background:NSColor {NSColor(calibratedWhite:[0.11,0.44,0.91][backdrop ?? 0,safe:true] ?? 0.11,alpha:1)}
    func applyAppearance(){
        switch theme {case 1:NSApp.appearance=NSAppearance(named:.aqua)
        case 2:NSApp.appearance=NSAppearance(named:.darkAqua)
        default:NSApp.appearance=nil}
    }
}
final class Engine:ObservableObject {
    @Published var samplesByScreen=[String:[NSRunningApplication]]()
    func refreshSamples(){
        var apps=[String:[NSRunningApplication]]()
        for (_,pid,r) in onscreen() {
            guard let app=NSRunningApplication(processIdentifier:pid),app.activationPolicy == .regular,
                  let key=app.bundleIdentifier,!prefs.excluded.contains(key),let d=nearest(r,screens),
                  (apps[d.id]?.count ?? 0)<5 else{continue}
            if ChatShell.names[key.lowercased()] != nil && apps[d.id]?.contains(app)==true {continue}
            apps[d.id,default:[]].append(app)
        }
        samplesByScreen=apps
    }
    var openSettings:((Int)->Void)?
    @Published var activity=UserDefaults.standard.dictionary(forKey:"activity") as? [String:[String:Int]] ?? [:]
    func count(_ event:String,by amount:Int=1){
        guard prefs.recordActivity==true,amount>0 else{return}
        let today=Calendar.current.startOfDay(for:Date())
        let key=String(Int(today.timeIntervalSince1970))
        var counts=activity.filter{(Double($0.key) ?? 0)>today.timeIntervalSince1970-8*86400}
        counts[key,default:[:]][event,default:0]+=amount
        activity=counts
        UserDefaults.standard.set(counts,forKey:"activity")
    }
    @Published var recording:Int?
    @Published var keyWarning=""
    func finishRecording(){
        guard recording != nil else{return}
        recording=nil;keyWarning="";Hotkeys.install()
    }
    func recordKey(_ event:NSEvent)->Bool {
        guard let index=recording else{return false}
        if event.type == .leftMouseDown {finishRecording();return false}
        guard event.type == .keyDown else{return false}
        if event.keyCode==53 {finishRecording();return true}
        let erase=event.keyCode==51 || event.keyCode==117
        guard let spec=erase ? KeySpec(code:-1,mask:0,key:""):Hotkeys.capture(event) else{
            keyWarning="请同时按下 ⌃、⌥ 或 ⌘";return true
        }
        if !erase,let other=Hotkeys.codes.indices.first(where:{$0 != index && Hotkeys.spec($0).code==spec.code && Hotkeys.spec($0).mask==spec.mask}) {
            keyWarning="已用于「"+Hotkeys.labels[other]+"」";return true
        }
        var custom=prefs.keyOverrides ?? [:]
        custom[index]=spec
        prefs.keyOverrides=custom
        finishRecording()
        return true
    }
    @Published var page=0
    @Published var title=""
    @Published var prefix=""
    @Published var login=SMAppService.mainApp.status == .enabled
    static let shared=Engine()
    @Published var prefs:Settings {didSet{UserDefaults.standard.set(try? JSONEncoder().encode(prefs),forKey:"config")}}
    @Published var enabled=false; @Published var trusted=AXIsProcessTrusted(); @Published var other=false; @Published var selected=""; @Published var message=""
    @Published var screens=Monitor.all()
    var wins=[ID:Win](), order=[ID](),groups=[String:[[ID]]](),plans=[String:Plan]()
    var chatShell=ChatShell()
    private var safari=SafariDiscovery()
    var missingShellSince=[ID:Date]()
    var viewers=Set<ID>()
    var pendingViewerCheck=Set<ID>()
    var floating=Set<ID>(),zoom=[String:ID](),clean=[String:Set<ID>](),active:ID=0
    var desks=[ID:Int](), parked=[ID:Win](),desk=1
    var mouseDown:Any?, mouseUp:Any?, mouseDrag:Any?
    var hint=DropHint()
    var releasePoint:CGPoint?
    let layout=LayoutCoordinator()
    var actualStyle=[String:Style]()
    var sessionMin=[ID:(screen:String,area:CGSize,size:CGSize)]()
    var timer:Timer?, last="", drag:(ID,CGRect,Bool)?
    private var pointerDragged=false
    private var dragConfirmed=false, nextProbe=0.0
    private var hoverMonitor:Any?, activationMonitor:NSObjectProtocol?
    private var candidate:ID=0, dwell:DispatchWorkItem?, activation:DispatchWorkItem?
    private var visibleRects=[(ID,pid_t,CGRect)]()

    private func trackHover(_ point:CGPoint){
        let id=visibleRects.first(where:{$0.2.contains(point)})?.0 ?? 0
        guard candidate != id else{return}
        dwell?.cancel();candidate=id
        guard wins[id] != nil,panelHidden[id]==nil,id != active else{return}
        let work=DispatchWorkItem{[weak self] in
            guard let self,self.enabled,self.prefs.hover,self.candidate==id,self.active != id,self.panelHidden[id]==nil,
                  self.drag==nil,NSEvent.pressedMouseButtons==0,!self.overlays.bar.interacting,
                  !self.renderers.values.contains(where:{$0.busy}),
                  !NSApp.windows.contains(where:{$0.isVisible && ($0.level == .popUpMenu || ($0.title=="窗序设置" && $0.frame.contains(NSEvent.mouseLocation)))}),
                  onscreen().first(where:{$0.2.contains(self.pointer)})?.0==id else{return}
            self.wins[id]?.raise()
        }
        dwell=work
        DispatchQueue.main.asyncAfter(deadline:.now()+(prefs.hoverDelay ?? 0.35),execute:work)
    }
    var pages=[String:WindowPage]()
    var renderers=[String:SheetRenderer]()
    @Published var canCapture=CGPreflightScreenCaptureAccess()
    var nextCaptureCheck=Date()
    func requestPreview(){
        _=CGRequestScreenCaptureAccess()
        if !CGPreflightScreenCaptureAccess(){
            NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
        }
    }
    // Custom panel dimensions belong to live window IDs, never to an app or a row number.
    var rowSizes=[String:[ID:CGFloat]]()
    var requestedRow=[String:ID]()
    var resizing:ID?
    private var edgeDrag=false
    var panelHidden=[ID:Win]()
    var edgeRows=[ID:EdgeParking]()
    // Include unresolved restores, even after the live layout was discarded.
    var edgeJournal=(UserDefaults.standard.data(forKey:"edgeRows").flatMap{
        try? JSONDecoder().decode([ID:EdgeParking].self,from:$0)
    } ?? [:]) {
        didSet {
            if edgeJournal.isEmpty {UserDefaults.standard.removeObject(forKey:"edgeRows")}
            else {UserDefaults.standard.set(try? JSONEncoder().encode(edgeJournal),forKey:"edgeRows")}
        }
    }
    var panelGrace=[ID:Date]()
    let scrollInput=ScrollInput()
    var overlays=Decorations()
    var pending:[Slot]=[],deadline=Date.distantPast
    init(){
        if let d=UserDefaults.standard.data(forKey:"config"),let p=try? JSONDecoder().decode(Settings.self,from:d){prefs=p}
        else {
            var p=Settings()
            if let old=UserDefaults.standard.persistentDomain(forName:"com.ankursehrawat.shoji"){
                if let data=old["screenLayouts"] as? Data,let records=try? JSONSerialization.jsonObject(with:data) as? [String:[String:Any]]{
                    for (k,v) in records {var c=Config();c.limit=v["limit"] as? Int ?? 4;p.screens[k]=c}
                }
                for (k,v) in old["learnedMinimumSizes"] as? [String:[Double]] ?? [:] where v.count==2 {p.minimum[k]=CGSize(width:v[0],height:v[1])}
            }
            if let dock=UserDefaults.standard.persistentDomain(forName:"com.ryuto.Shoji"),
               let uuids=dock["displayUUIDs"] as? [String:String],let names=dock["displayNames"] as? [String:String]{
                for (i,id) in uuids {
                    let r=CGRect(x:0,y:0,width:1920,height:1080)
                    p.known[id]=Monitor(id:id,name:names[i] ?? "显示器 "+i,frame:r,visible:r,estimated:true)
                }
            }
            prefs=p
        }
        // Older builds sometimes recorded the maximized height as a minimum.
        if prefs.minimum["com.tencent.qq"]?.height == 1890 {
            prefs.minimum["com.tencent.qq"]=CGSize(width:820,height:580)
        }
        for d in screens {prefs.known[d.id]=d}
        selected=screens.first?.id ?? ""
    }
    var conflict:Bool { !NSRunningApplication.runningApplications(withBundleIdentifier:"com.ankursehrawat.shoji").isEmpty }
    var current:String {wins[active]?.screen ?? selected}
    func config(_ s:String)->Config {prefs.screens[s] ?? prefs.defaults}
    private var pendingLayout:DispatchWorkItem?
    func flushLayout(){
        guard let pendingLayout else{return}
        pendingLayout.cancel();self.pendingLayout=nil
        tile()
    }
    func change(_ s:String,interactive:Bool=false,_ f:(inout Config)->Void){
        if !interactive {layout.invalidate(s);discardSheet(s)}
        var c=config(s)
        let wasTiling=c.tiles
        f(&c)
        if c.style != config(s).style || c.limit != config(s).limit {rowSizes[s]=nil}
        var next=prefs
        next.screens[s]=c
        if prefs.linkedInsets==true {
            for key in Set(prefs.known.keys).union(prefs.screens.keys) where key != s {
                var other=config(key)
                other.copyInsets(c)
                next.screens[key]=other
            }
            next.defaults.copyInsets(c)
        }
        prefs=next
        if !wasTiling && c.tiles {
            for w in wins.values where w.screen==s {w.rect=axRect(w.el) ?? w.rect}
        }
        zoom[s]=nil
        if interactive {
            guard pendingLayout==nil else{return}
            let work=DispatchWorkItem{[weak self] in
                self?.pendingLayout=nil
                self?.tile()
            }
            pendingLayout=work
            DispatchQueue.main.asyncAfter(deadline:.now()+0.05,execute:work)
        } else {
            pendingLayout?.cancel();pendingLayout=nil
            tile()
        }
    }
    func start(){
        recoverEdges()
        scrollInput.install(self)
        other=conflict
        if trusted && !other && (UserDefaults.standard.bool(forKey:"auto") || UserDefaults.standard.bool(forKey:"pendingEnable")){enable()}
        if !enabled && trusted && !other {Hotkeys.install()}
        hoverMonitor=NSEvent.addGlobalMonitorForEvents(matching:.mouseMoved){[weak self] event in
            guard let self,self.enabled,self.prefs.hover,self.drag==nil else{return}
            self.trackHover(event.cgEvent?.location ?? self.pointer)
        }
        activationMonitor=NSWorkspace.shared.notificationCenter.addObserver(forName:NSWorkspace.didActivateApplicationNotification,object:nil,queue:.main){[weak self] event in
            guard let self,self.enabled,self.drag==nil else{return}
            let app=event.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            self.activation?.cancel()
            let work=DispatchWorkItem{[weak self] in
                guard let self,self.enabled else{return}
                if let app,self.revealActivatedRow(app) {return}
                if app?.bundleIdentifier==SafariDiscovery.bundle {
                    self.safari=SafariDiscovery()
                    self.last="safari-activation"
                }
                self.syncWindows()
            }
            self.activation=work
            DispatchQueue.main.asyncAfter(deadline:.now()+0.032,execute:work)
        }
        mouseDown=NSEvent.addGlobalMonitorForEvents(matching:.leftMouseDown){[weak self] event in
            guard let self,self.enabled else{return}
            let point=event.cgEvent?.location ?? self.pointer
            guard let id=self.resizeCandidate(at:point,in:onscreen()),let w=self.wins[id] else{return}
            self.edgeDrag = !w.rect.insetBy(dx:10,dy:10).contains(point)
            self.pointerDragged=false;self.dragConfirmed=false;self.nextProbe=0;self.dwell?.cancel();self.candidate=0
            self.releasePoint=nil;self.drag=(id,w.rect,event.modifierFlags.contains(.command))
        }
        mouseDrag=NSEvent.addGlobalMonitorForEvents(matching:.leftMouseDragged){[weak self] event in
            guard let self,let (id,old,_)=self.drag,let w=self.wins[id] else{return}
            let point=event.cgEvent?.location ?? self.pointer
            self.pointerDragged=true
            if self.edgeDrag && !self.dragConfirmed {
                let now=CACurrentMediaTime()
                guard now>=self.nextProbe else{return}
                self.nextProbe=now+0.025
                if let r=axRect(w.el) {
                    self.previewResize(w,from:old,to:r)
                    if self.resizing==id {self.hint.clear();return}
                    if self.translated(old,r) {self.dragConfirmed=true}
                }
            }
            guard !old.contains(point),let hit=self.dropTarget(w,point) else{self.hint.clear();return}
            if !self.dragConfirmed {
                let now=CACurrentMediaTime()
                guard now>=self.nextProbe else{return}
                self.nextProbe=now+0.032
                guard let real=axRect(w.el),self.translated(old,real) else{return}
                self.dragConfirmed=true
            }
            self.hint.show(hit.1)
        }
        mouseUp=NSEvent.addGlobalMonitorForEvents(matching:.leftMouseUp){[weak self] event in
            self?.hint.clear()
            guard let self,self.enabled,self.drag != nil else{return}
            if let id=self.drag?.0,let screen=self.wins[id]?.screen {self.renderers[screen]?.refreshAfterInteraction(self)}
            let point=event.cgEvent?.location ?? self.pointer
            self.releasePoint=point
            let leftFrame=self.drag.map{!$0.1.contains(point)} ?? false
            self.activation?.cancel();self.syncWindows()
            if leftFrame {
                DispatchQueue.main.asyncAfter(deadline:.now()+0.045){[weak self] in self?.syncWindows()}
            }
        }
        timer=Timer.scheduledTimer(withTimeInterval:0.32,repeats:true){[weak self] _ in self?.tick()}
    }
    func enable(){
        if !AXIsProcessTrusted(){
            UserDefaults.standard.set(true,forKey:"pendingEnable")
            message="等待授权 · 请打开「窗序」开关"
            NSApp.windows.filter{$0.level == .popUpMenu}.forEach{$0.orderOut(nil)}
            _=AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt":true] as CFDictionary)
            NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
            return
        }
        if conflict {
            NSRunningApplication.runningApplications(withBundleIdentifier:"com.ankursehrawat.shoji").forEach{_=$0.terminate()}
            DispatchQueue.main.asyncAfter(deadline:.now()+1){[weak self] in
                guard let self else{return}
                if self.conflict {self.message="请先退出 Shoji 1.5.1"} else {self.enable()}
            };return
        }
        UserDefaults.standard.removeObject(forKey:"pendingEnable")
        enabled=true;other=false;message="";last="";UserDefaults.standard.set(true,forKey:"auto")
        Hotkeys.install();tick()
    }
    func pause(_ restore:Bool=false){
        layout.reset();pendingLayout?.cancel();pendingLayout=nil
        enabled=false;hint.clear();stopSheets();restorePanel();Hotkeys.clear();overlays.clear();unpark();clean.removeAll();zoom.removeAll()
        if restore {for w in wins.values where config(w.screen).tiles {w.move(w.original)}}
        groups=[:];plans=[:];pages=[:];drag=nil;resizing=nil;requestedRow=[:]
        UserDefaults.standard.set(false,forKey:"auto")
        if trusted && !conflict {Hotkeys.install()}
    }
    func ignored(_ w:Win)->Bool {
        w.bundle=="com.apple.systempreferences" || prefs.excluded.contains(w.bundle) || (prefs.rules[w.bundle] ?? []).contains{w.title.hasPrefix($0)}
    }
    var pointer:CGPoint { flip(CGRect(origin:NSEvent.mouseLocation,size:.zero)).origin }
    // Timer and explicit refreshes check the operating environment. Input
    // events only need to reconcile the window list, not enumerate displays.
    func tick(){
        let ok=AXIsProcessTrusted(),running=conflict
        if trusted != ok {
            trusted=ok
            if ok {
                recoverEdges()
                message=""
                if !running && UserDefaults.standard.bool(forKey:"pendingEnable"){enable();return}
            }
        }
        if other != running {
            other=running
            if running {Hotkeys.clear()} else if trusted {Hotkeys.install()}
        }
        if !ok && !Hotkeys.refs.isEmpty {Hotkeys.clear()}
        if enabled && (!ok || running){pause();message="已暂停，检查权限或其他窗口管理器"}
        if Date()>nextCaptureCheck {
            nextCaptureCheck=Date().addingTimeInterval(2)
            if edgeJournal.count>edgeRows.count {recoverEdges()}
            let allowed=CGPreflightScreenCaptureAccess()
            if allowed != canCapture {canCapture=allowed;layout.reset();stopSheets();last="refresh"}
        }
        let ds=Monitor.all()
        if ds.map({$0.id+NSStringFromRect($0.frame)}) != screens.map({$0.id+NSStringFromRect($0.frame)}) {
            restoreEdges()
            for d in ds {
                if let old=prefs.known[d.id],config(d.id).horizontalPanel(on:old.visible) != config(d.id).horizontalPanel(on:d.visible) {
                    rowSizes[d.id]=nil
                }
            }
            for old in screens where !ds.contains(where:{$0.id==old.id}) {restorePanel(old.id);pages[old.id]=nil}
            layout.reset();stopSheets();screens=ds;for d in ds {prefs.known[d.id]=d};selected=ds.first?.id ?? "";last="";overlays.clear()
        } else if ds.map(\.visible) != screens.map(\.visible) {
            // Dock icons can change the usable area on just one display.
            // Leave scroll position and parked windows on other displays alone.
            for renderer in renderers.values {renderer.edgeCorrections.removeAll()}
            for (old,d) in zip(screens,ds) where old.visible != d.visible {
                restoreEdges(d.id);discardSheet(d.id);layout.invalidate(d.id)
                prefs.known[d.id]=d
            }
            screens=ds;last=""
        }
        syncWindows()
    }
    private func syncWindows(){
        guard enabled else{return}
        // Let a drag on a second display finish while the sheet settles.
        let busy=renderers.values.contains(where:{$0.busy})
        if busy && drag==nil {return}
        let list=onscreen()
        let prior=visibleRects
        visibleRects=list
        for (id,_,rect) in list {
            guard let entry=edgeRows[id],!EdgeParking.matches(rect,entry.parked),
                  let w=panelHidden[id],let real=axRect(w.el),!EdgeParking.matches(real,entry.parked) else{continue}
            // A background app can be first in the CG list during Dock
            // transitions. Check activation before treating it as user focus.
            if drag==nil,NSEvent.pressedMouseButtons==0,!w.app.isActive,
               retryEdge(w,entry,at:real) {continue}
            // The application or the user moved the window back independently.
            renderers[w.screen]?.constrained.insert(id)
            edgeRows[id]=nil;edgeJournal[id]=nil;panelHidden[id]=nil;w.rect=real
            if let d=nearest(real,screens) {w.screen=d.id}
            if list.first?.0==id {reveal(id)}
            last="edge-moved"
        }
        if !busy,drag==nil,let id=list.first?.0,id != prior.first?.0,edgeRows[id] != nil,
           let app=panelHidden[id]?.app,revealActivatedRow(app) {return}
        if panelHidden.values.contains(where:{$0.app.isTerminated}) {last="reset"}
        if overlays.bar.interacting && drag==nil && NSEvent.pressedMouseButtons & 1 != 0 {return}
        if NSEvent.pressedMouseButtons & 1 != 0 && releasePoint==nil {
            if renderers.values.contains(where:{$0.moving}) {return}
            if drag==nil,let i=resizeCandidate(at:pointer,in:list),let w=wins[i]{
                edgeDrag = !w.rect.insetBy(dx:10,dy:10).contains(pointer)
                pointerDragged=false
                drag=(i,w.rect,NSEvent.modifierFlags.contains(.command))
            }
            return
        }
        if let (id,old,cmd)=drag {
            let point=releasePoint ?? pointer
            let previewed=resizing==id
            drag=nil;dragConfirmed=false;releasePoint=nil;hint.clear()
            edgeDrag=false;resizing=nil
            if previewed,let w=wins[id] {
                w.rect=axRect(w.el) ?? old
                if !applyResize(w,from:old,to:w.rect,preview:false) {layout.invalidate(w.screen);tile()}
                return
            }
            let unchanged=list.first(where:{$0.0==id}).map{closeEnough($0.2,old)} ?? false
            if pointerDragged, !unchanged || !old.contains(point),let w=wins[id],let r=axRect(w.el),!closeEnough(r,old) {
                w.rect=r;handleDrop(w,old,cmd || NSEvent.modifierFlags.contains(.command),at:point);return
            }
        }
        if busy {return}
        let sig=list.map{String($0.0)}.sorted().joined(separator:",")
        let previous=active
        let retry=safari.due(CACurrentMediaTime())
        let fresh=last != sig || retry || (Date()<deadline && !pending.isEmpty)
        if fresh {
            // Reuse standard windows only when the previous scan was complete.
            // Chat shells, title rules, viewer candidates and the front app are
            // always revalidated through accessibility.
            let incremental=last==prior.map{String($0.0)}.sorted().joined(separator:",") && pending.isEmpty
            let byPID=Dictionary(grouping:list,by:{$0.1})
            let previousByPID=Dictionary(grouping:prior,by:{$0.1})
            last=sig
            var found=[ID:Win]()
            var missingSafari=Set<ID>()
            var previews=Set<ID>(),delayed=Set<ID>()
            let apps=NSWorkspace.shared.runningApplications.filter{$0.activationPolicy == .regular && !$0.isHidden && $0.processIdentifier != getpid()}
            for a in apps {
                if a.bundleIdentifier=="com.apple.systempreferences" {continue}
                let pid=a.processIdentifier
                guard let entries=byPID[pid] else{continue}
                let ids=Set(entries.map{$0.0})
                if incremental,!a.isActive,!(retry && a.bundleIdentifier==SafariDiscovery.bundle),let old=previousByPID[pid],
                   ids==Set(old.map{$0.0}),canReuseWindows(entries) {
                    for id in ids {found[id]=wins[id]}
                    continue
                }
                let windows=discover(a,ids,screens){missing in
                    if a.bundleIdentifier==SafariDiscovery.bundle {missingSafari.formUnion(missing)}
                }
                let shellNames=ChatShell.names[a.bundleIdentifier?.lowercased() ?? ""]
                let primary=shellNames.flatMap { chatShell.primary(a,names:$0,visible:windows) }
                let hasOther=windows.count>1 || panelHidden.values.contains{$0.app.processIdentifier==a.processIdentifier}
                for w in windows {
                    if shellNames != nil && w.id != primary {
                        previews.insert(w.id)
                        if primary==nil && !viewers.contains(w.id) {delayed.insert(w.id)}
                        continue
                    }
                    if Attachment.isViewer(w,secondary:hasOther) {
                        previews.insert(w.id)
                        if !viewers.contains(w.id) {delayed.insert(w.id)}
                        continue
                    }
                    // Allow a new chat window one tick to populate its title and controls.
                    if !wins.isEmpty && wins[w.id]==nil && !pendingViewerCheck.contains(w.id) &&
                       ((hasOther && Attachment.clients.contains(w.bundle.lowercased())) || w.bundle.lowercased()=="com.apple.preview") {
                        delayed.insert(w.id)
                        continue
                    }
                    if let old=wins[w.id] ?? parked[w.id],old.app.processIdentifier==w.app.processIdentifier {
                        old.refresh(from:w);found[w.id]=old
                    } else {found[w.id]=w}
                }
            }
            let now=CACurrentMediaTime()
            safari.update(missingSafari,at:now)
            // Do not reshuffle the other windows when an existing Safari
            // window misses a single AX read while opening a new window.
            for id in missingSafari where safari.pending(id,now) {
                guard let old=wins[id],old.bundle==SafariDiscovery.bundle,
                      byPID[old.app.processIdentifier]?.contains(where:{$0.0==id})==true else{continue}
                found[id]=old
            }
            viewers=previews
            pendingViewerCheck=delayed
            if !delayed.isEmpty {last="recheck"}
            retainPanelWindows(&found,visible:Set(list.map{$0.0}))
            // Dock transitions can temporarily hide the main AX window while
            // a sibling opens. Retry before dropping the existing slot.
            missingShellSince=missingShellSince.filter{wins[$0.key] != nil && found[$0.key]==nil}
            for (id,w) in wins where found[id]==nil && ChatShell.names[w.bundle.lowercased()] != nil &&
                !w.app.isTerminated && !w.app.isHidden && !previews.contains(id) &&
                !found.values.contains(where:{$0.app.processIdentifier==w.app.processIdentifier}) {
                let since=missingShellSince[id] ?? Date()
                missingShellSince[id]=since
                if Date().timeIntervalSince(since)<1.5 {
                    found[id]=w
                    last="retry-shell"
                }
            }
            order.removeAll{found[$0]==nil}
            let incoming=list.map{$0.0}.filter{found[$0] != nil && !order.contains($0)}
            count("纳入平铺",by:incoming.filter{ id in
                guard let w=found[id] else{return false}
                return config(w.screen).tiles && !ignored(w)
            }.count)
            for s in rowSizes.keys {
                rowSizes[s]=rowSizes[s]?.filter{found[$0.key] != nil || parked[$0.key] != nil}
            }
            wins=found;sessionMin=sessionMin.filter{found[$0.key] != nil}
            for i in incoming.reversed(){
                guard let w=wins[i] else{continue}
                desks[i]=desk
                if clean[w.screen] != nil {clean[w.screen]?.insert(i)}
                if config(w.screen).main || order.isEmpty {order.insert(i,at:0)}
                else if config(w.screen).tiles,!scrolling(w.screen),config(w.screen).stack,let row=groups[w.screen],row.count>=config(w.screen).limit,let g=row.first(where:{$0.contains(previous)}),let k=order.firstIndex(of:g[0]) {
                    order.insert(i,at:k)
                    order.removeAll{$0==g[0]};order.append(g[0])
                } else {order.append(i)}
            }
            if incoming.count==found.count {order=list.map{$0.0}.filter{found[$0] != nil}}
            if incoming.count==found.count {
                for d in screens where scrolling(d.id) {
                    let slots=order.indices.filter{wins[order[$0]]?.screen==d.id}
                    let saved=UserDefaults.standard.stringArray(forKey:"rowOrder."+d.id) ?? []
                    let keys=slots.map{identity(order[$0])}
                    let reuse=Set(keys).isSubset(of:Set(saved))
                    let sorted=slots.map{order[$0]}.sorted{a,b in
                        if reuse {return (saved.firstIndex(of:identity(a)) ?? 0)<(saved.firstIndex(of:identity(b)) ?? 0)}
                        let lhs=wins[a]!.rect,rhs=wins[b]!.rect
                        if config(d.id).horizontalPanel(on:d.visible) {return lhs.minX<rhs.minX}
                        return lhs.minY<rhs.minY
                    }
                    for (k,i) in slots.enumerated(){order[i]=sorted[k]}
                }
            }
            if Date()<deadline && !pending.isEmpty {matchSetup()}
            floating.formIntersection(Set(found.keys).union(parked.keys))
            for (s,id) in zoom where wins[id]==nil {zoom[s]=nil}
            for (s,ids) in clean where ids.allSatisfy({wins[$0]==nil}) {clean[s]=nil}
        }
        active=list.first(where:{wins[$0.0] != nil && panelHidden[$0.0]==nil})?.0 ?? 0
        var layoutChanged=fresh
        if active != previous {
            if !fresh && renderers[current]==nil && zoom[current]==nil {
                let first=pages[current]?.first
                reveal(active)
                layoutChanged=first != pages[current]?.first
            }
            if let w=wins[active],clean[w.screen]?.contains(active)==false {clean[w.screen]?.insert(active);layoutChanged=true}
            if let w=wins[active],zoom[w.screen] != nil,zoom[w.screen] != active {zoom[w.screen]=nil;last=""}
            if let g=groups[current]?.first(where:{$0.contains(active)}),g[0] != active {exchangeOrder(active,g[0]);last=""}
        }
        var crossed=false
        if !fresh {
            for (id,_,r) in list {
                guard panelHidden[id]==nil,panelGrace[id]==nil,let w=wins[id],!ignored(w),!closeEnough(w.rect,r),
                      let d=nearest(r,screens),d.id != w.screen,let actual=axRect(w.el),
                      nearest(actual,screens)?.id==d.id else{continue}
                zoom[w.screen]=nil;zoom[d.id]=nil
                w.screen=d.id;w.rect=actual;floating.remove(id);crossed=true
            }
        }
        if layoutChanged || crossed || last != sig {tile();return}
        if let w=wins[active],let r=list.first(where:{$0.0==active})?.2,!ignored(w) {
            if !closeEnough(w.rect,r),let real=axRect(w.el),!closeEnough(w.rect,real) {
                w.rect=real
                if let d=nearest(real,screens),d.id != w.screen {w.screen=d.id;tile();return}
            }
            if managedWindow(active) != nil {restoreShrink(w,observed:r)}
        }
        if active != previous {overlays.update(self);objectWillChange.send()}
        if prefs.hover {trackHover(pointer)} else {candidate=0;dwell?.cancel()}
    }
    // Closing an in-window sidebar can shrink a tile long after reconciliation.
    // Compare with the plan: a discovery pass may already have cached the shrink.
    func restoreShrink(_ w:Win,observed:CGRect){
        let s=w.screen
        guard panelHidden[w.id]==nil,panelGrace[w.id]==nil,edgeRows[w.id]==nil,
              config(s).tiles,renderers[s]?.busy != true,
              let k=groups[s]?.firstIndex(where:{$0.contains(w.id)}),
              let box=plans[s]?.boxes[k],let display=screens.first(where:{$0.id==s}) else{return}
        let target=zoom[s]==w.id ? config(s).area(display.visible):box
        func smaller(_ r:CGRect)->Bool {
            !closeEnough(r,target) && (r.width < target.width-3 || r.height < target.height-3)
        }
        guard smaller(observed),let actual=axRect(w.el),smaller(actual),
              nearest(actual,screens)?.id==s else{return}
        // Avoid repeatedly writing a size that an app refuses.
        if let failed=refusedSize,failed.id==w.id,failed.target==target,
           closeEnough(failed.frame,actual),CACurrentMediaTime()<failed.until {return}
        w.rect=actual
        w.move(target)
        if smaller(w.rect) {refusedSize=(w.id,target,w.rect,CACurrentMediaTime()+5)}
        else {refusedSize=nil}
        overlays.update(self)
    }
    private var refusedSize:(id:ID,target:CGRect,frame:CGRect,until:Double)?
    func canReuseWindows(_ entries:[(ID,pid_t,CGRect)])->Bool {
        entries.allSatisfy { id,pid,rect in
            guard let w=wins[id],w.app.processIdentifier==pid,!w.app.isTerminated,
                  closeEnough(w.rect,rect),prefs.rules[w.bundle]?.isEmpty != false,
                  panelHidden[id]==nil,panelGrace[id]==nil else{return false}
            let bundle=w.bundle.lowercased()
            return ChatShell.names[bundle]==nil && !Attachment.clients.contains(bundle) && bundle != "com.apple.preview"
        }
    }
    func size(_ i:ID)->CGSize {
        let w=wins[i]!
        if let prior=sessionMin[i] {
            if let screen=screens.first(where:{$0.id==w.screen}),prior.screen==w.screen,
               prior.area==config(w.screen).area(screen.visible).size,
               w.rect.width+2>=prior.size.width,w.rect.height+2>=prior.size.height {
                return prior.size
            }
            sessionMin[i]=nil
        }
        let m=prefs.minimum[w.bundle] ?? .zero
        return CGSize(width:max(440,m.width),height:max(300,m.height))
    }
    func tile(){
        guard enabled else{return}
        let changes=layout.apply(self)
        overlays.update(self)
        objectWillChange.send()
        layout.reconcile(self,changes)
    }
    func arrange(_ d:Monitor,_ ids:[ID]){
        let s=d.id,c=config(s)
        let result=fixedTiling(c,d.visible,ids,sizes:Dictionary(uniqueKeysWithValues:ids.map{($0,size($0))}),previous:groups[s],active:active)
        let buckets=result.groups,match=result.match,extras=result.extras
        groups[s]=buckets;actualStyle[s]=match?.style
        let p=match?.plan ?? Plan();plans[s]=p
        for (k,g) in buckets.enumerated(){
            guard let box=p.boxes[k] else{continue}
            for id in g {
                guard let w=wins[id] else{continue}
                let target=zoom[s]==id ? c.area(d.visible):box
                w.move(target)
            }
        }
        for i in extras {center(i,d)}
    }
    func center(_ i:ID,_ d:Monitor){
        let r=config(d.id).area(d.visible),m=size(i)
        let w=min(r.width,max(m.width,(r.width*0.75).rounded())),h=min(r.height,max(m.height,(r.height*0.8).rounded()))
        wins[i]?.move(CGRect(x:(r.midX-w/2).rounded(),y:(r.midY-h/2).rounded(),width:w,height:h))
    }
    func identity(_ id:ID)->String {
        "\(wins[id]?.app.processIdentifier ?? 0)-\(id)"
    }
    func exchangeOrder(_ a:ID,_ b:ID){
        if let i=order.firstIndex(of:a),let j=order.firstIndex(of:b){order.swapAt(i,j)}
    }
    func move(_ a:ID,to s:String,target:ID?=nil,swap:Bool=true,dropped:Bool=false){
        guard let w=wins[a],a != target else{return}
        restorePanelWindow(a)
        let old=w.screen
        if old != s {count("跨屏移动")} else if target != nil {count("窗口换位")}
        zoom[old]=nil;zoom[s]=nil;floating.remove(a)
        if !config(s).tiles {
            w.screen=s
            if !dropped,old != s,let display=screens.first(where:{$0.id==s}) {
                let area=display.visible
                let width=min(area.width,w.rect.width),height=min(area.height,w.rect.height)
                w.move(CGRect(x:(area.midX-width/2).rounded(),y:(area.midY-height/2).rounded(),width:width,height:height))
            }
            active=a;tile()
            if !dropped {w.raise()}
            return
        }
        if let b=target,let other=wins[b] {
            if swap && config(old).tiles {other.screen=old;exchangeOrder(a,b)}
            else {order.removeAll{$0==a};if let k=order.firstIndex(of:b){order.insert(a,at:k)};order.removeAll{$0==b};order.append(b)}
        }
        if old != s && target==nil {
            order.removeAll{$0==a}
            if config(s).main {order.insert(a,at:0)} else {order.append(a)}
        }
        w.screen=s
        clean[s]?.insert(a)
        if scrolling(s),old != s {requestedRow[s]=a}
        active=a;tile()
        if let page=pages[s],page.ids.contains(a),!page.visible.contains(a) || panelHidden[a] != nil {reveal(a);tile()}
        w.raise()
    }
    func translated(_ old:CGRect,_ now:CGRect)->Bool {
        let moved=abs(now.minX-old.minX)+abs(now.minY-old.minY)
        return moved>6 && abs(now.width-old.width)<3 && abs(now.height-old.height)<3
    }
    func dropTarget(_ w:Win,_ point:CGPoint)->(ID,CGRect)? {
        let s=w.screen
        guard !ignored(w),!floating.contains(w.id),zoom[s]==nil,
              groups[s]?.contains(where:{$0.contains(w.id)})==true else{return nil}
        if let sheet=renderers[s]?.latest {
            for i in sheet.slices where sheet.page.ids[i] != w.id {
                let r=sheet.box(i).intersection(sheet.area)
                if r.contains(point){return (sheet.page.ids[i],r)}
            }
        }
        guard let hit=plans[s]?.boxes.first(where:{$0.value.contains(point)}),
              let other=groups[s]?[hit.key,safe:true]?.first,other != w.id else{return nil}
        return (other,hit.value)
    }
    func handleDrop(_ w:Win,_ old:CGRect,_ cmd:Bool,at point:CGPoint?=nil){
        let s=w.screen,r=w.rect
        guard !ignored(w) else{return}
        if let point,translated(old,r),let (id,_)=dropTarget(w,point) {
            move(w.id,to:s,target:id)
            return
        }
        // macOS may resize a window while it crosses displays. Route by
        // the pointer at release before considering same-screen edge edits.
        if let point,let d=screens.first(where:{$0.frame.contains(point)}),
           (d.id != s && (r.intersects(d.frame) || !old.contains(point))) || cmd {
            let hit=plans[d.id]?.boxes.first{$0.value.contains(point)}?.key
            let rows=groups[d.id] ?? []
            let full = !scrolling(d.id) && rows.count>=config(d.id).limit
            let target=hit.flatMap{rows[$0,safe:true]?.first} ?? rows.last?.first
            move(w.id,to:d.id,target:cmd || full ? target:nil,swap:cmd || config(d.id).swap,dropped:true)
            return
        }
        if point != nil,let d=nearest(r,screens),d.id != s {
            move(w.id,to:d.id,dropped:true);return
        }
        guard !floating.contains(w.id),config(s).tiles,zoom[s]==nil else{return}
        if !applyResize(w,from:old,to:r,preview:false) {layout.invalidate(s);tile()}
    }
}
extension Array {
    subscript(_ index:Int,safe safe:Bool)->Element? {indices.contains(index) ? self[index]:nil}
}
