import Cocoa
import Carbon
extension Engine {
    func action(_ key:Int){
        if key==29 {openSettings?(3);return}
        if key==30 {openSettings?(1);return}
        if key==21 {if enabled {pause()} else if !conflict {enable()};return}
        guard enabled else{return}
        let s=current
        if !config(s).tiles && [11,12,13,14,22,26,27,28].contains(key) {return}
        if (0...3).contains(key) {
            if let d=screens.first(where:{$0.id==s}) {selectStyle(Style.allCases[key],on:d)}
            return
        }
        if (4...8).contains(key) {
            if let d=screens.first(where:{$0.id==s}) {selectCount(key-3,on:d)}
            return
        }
        if key==20 {prefs.dim.toggle();tile();return}
        if key==14 || key==22 {
            let step=key==14 ? 1:-1
            let origin=renderers[s]?.focusAfterMotion ?? active
            if let id=overlays.bar.neighbor(of:origin,step:step) {focus(id);return}
            let page=pages[s]
            let list=page?.overflow==true ? page?.ids:groups[s]?.first(where:{$0.contains(active)})
            if let list,list.count>1,let i=list.firstIndex(of:origin){focus(list[(i+list.count+step)%list.count])}
            return
        }
        if key==23 {if let w=wins[active],!w.title.isEmpty {prefs.rules[w.bundle,default:[]].append(w.title);tile()};return}
        if key==9 {layout.reset();sessionMin.removeAll();last="";tick();tile();return}
        if key==10 {resetLayout(s);return}
        guard let w=wins[active],let d=screens.first(where:{$0.id==s}) else{return}
        let rows=groups[s] ?? []
        switch key {
        case 11:
            guard managedWindow(w.id) != nil,renderers[s]?.waitingForAX != true else{return}
            zoom[s]=zoom[s]==w.id ? nil:w.id
            tile();w.raise()
        case 12:
            zoom[s]=nil
            if !floating.insert(active).inserted {floating.remove(active)} else {center(active,d)}
            tile();w.raise()
        case 13:
            if let first=pages[s]?.ids.first ?? rows.first?.first,first != active {
                if pages[s] != nil {
                    exchangeOrder(active,first)
                    pages[s]?.position=0;pages[s]?.first=0
                    tile();w.raise()
                } else {move(active,to:s,target:first)}
            }
        case 15:
            guard screens.count>1,let k=screens.firstIndex(where:{$0.id==s}) else{return}
            let next=screens[(k+1)%screens.count].id
            let choice=destination(screens[(k+1)%screens.count])
            move(active,to:next,target:choice.target,swap:choice.swap)
        case 16...19:
            let x=key<18,sign:CGFloat=key%2==0 ? -1:1
            func score(_ b:CGRect)->CGFloat {
                let dx=b.midX-w.rect.midX,dy=b.midY-w.rect.midY
                let dist=sign*(x ? dx:dy)
                return dist>10 ? dist+abs(x ? dy:dx)*1.4:.infinity
            }
            let candidates=groups.values.flatMap{$0}.compactMap{$0.first}.compactMap{wins[$0]}.filter{score($0.rect).isFinite}
            if let b=candidates.min(by:{score($0.rect)<score($1.rect)}) {move(active,to:b.screen,target:b.id,swap:config(b.screen).swap)}
            else if let dest=screens.filter({$0.id != s && score($0.frame).isFinite}).min(by:{score($0.frame)<score($1.frame)}){move(active,to:dest.id)}
        case 24,25:
            let visible=screens.flatMap{groups[$0.id] ?? []}.compactMap{$0.first}
            if let k=visible.firstIndex(of:active){focus(visible[(k+(key==24 ? 1:visible.count-1))%visible.count])}
        case 26:
            if clean[s] != nil {clean[s]=nil}
            else {clean[s]=[active];floating.remove(active)}
            zoom[s]=nil;tile();w.raise()
        case 27,28:
            if continuousRows(s) {
                var target=w.rect
                let area=config(s).area(d.visible),factor:CGFloat=key==27 ? 0.05:-0.05
                if pages[s]?.horizontal==true {target.size.width+=(area.width*factor).rounded()}
                else {target.size.height+=(area.height*factor).rounded()}
                applyResize(w,from:w.rect,to:target,preview:false)
                return
            }
            guard let seam=plans[s]?.seams.first(where:{$0.region.intersects(w.rect)}) else{return}
            let before=(seam.horizontal ? w.rect.midX:w.rect.midY)<seam.pos
            change(s){c in c.cuts[seam.key]=max(0.1,min(0.9,(seam.pos-seam.start-c.gap/2)/seam.span+(before == (key==27) ? 0.05 : -0.05)))}
        default:break
        }
    }
    func focus(_ id:ID){
        guard let w=wins[id] else{return}
        let s=w.screen
        if enabled,zoom[s]==nil,clean[s]==nil,let renderer=renderers[s],
           let page=pages[s],let i=page.ids.firstIndex(of:id),let d=screens.first(where:{$0.id==s}) {
            let next=sheet(d,page).aligned(i)
            if next != page.position || renderer.busy {
                scrollTo(s,next,smoothing:0.042)
                renderer.focusAfterMotion=id
                return
            }
            active=id;w.raise();overlays.update(self);objectWillChange.send()
            return
        }
        if let g=groups[w.screen]?.first(where:{$0.contains(id)}),let first=g.first,first != id {
            let indices=g.compactMap{order.firstIndex(of:$0)}
            let offset=g.firstIndex(of:id)!
            for (k,j) in indices.enumerated(){order[j]=g[(k+offset)%g.count]}
        }
        reveal(id);active=id;zoom[w.screen]=nil;clean[w.screen]?.insert(id);tile();w.raise()
    }
    func workspace(_ n:Int){
        guard n != desk else{return}
        layout.reset();stopSheets();restorePanel();panelGrace.removeAll();pages.removeAll()
        for (id,w) in wins where !ignored(w) {
            set(w.el,"AXMinimized",kCFBooleanTrue)
            if get(w.el,"AXMinimized") as? Bool==true {parked[id]=w;desks[id]=desk}
        }
        desk=n
        for (id,w) in parked where desks[id]==n {set(w.el,"AXMinimized",kCFBooleanFalse);parked[id]=nil}
        clean=[:];zoom=[:];last="reset";objectWillChange.send()
    }
    func unpark(){
        for w in parked.values {set(w.el,"AXMinimized",kCFBooleanFalse)}
        parked=[:];desk=1
    }
    func save(_ name:String){
        var slots=[Slot]()
        for s in screens {for (k,g) in (groups[s.id] ?? []).enumerated(){for i in g {if let w=wins[i]{slots.append(Slot(app:w.bundle,screen:s.id,tile:k))}}}}
        prefs.saved[name]=Setup(config:prefs.screens,slots:slots)
    }
    func load(_ name:String){
        guard let setup=prefs.saved[name] else{return}
        self.layout.reset();stopSheets();restorePanel();pages.removeAll();rowSizes.removeAll()
        var layout=setup.config
        // Loading a saved layout must not silently change the display switches.
        for s in Set(layout.keys).union(prefs.screens.keys) {
            var c=layout[s] ?? prefs.defaults
            c.autoTile=config(s).autoTile
            layout[s]=c
        }
        prefs.screens=layout;pending=setup.slots.filter{config($0.screen).tiles};deadline=Date().addingTimeInterval(10)
        let apps=Set(pending.map{$0.app})
        let manualApps=Set(wins.values.filter{!config($0.screen).tiles}.map{$0.bundle})
        for w in wins.values where !manualApps.contains(w.bundle) && !apps.contains(w.bundle) && !ignored(w) {_=w.app.hide()}
        for id in apps {
            if let app=NSRunningApplication.runningApplications(withBundleIdentifier:id).first {_=app.unhide()}
            else if let url=NSWorkspace.shared.urlForApplication(withBundleIdentifier:id) {NSWorkspace.shared.openApplication(at:url,configuration:.init())}
        }
        last="reset";tick()
    }
    func matchSetup(){
        var matched=[ID]()
        for slot in pending.sorted(by:{$0.tile<$1.tile}){
            if let id=order.first(where:{!matched.contains($0) && wins[$0]?.bundle==slot.app && config(wins[$0]!.screen).tiles}){
                matched.append(id);floating.remove(id)
                if screens.contains(where:{$0.id==slot.screen}) {wins[id]?.screen=slot.screen}
            }
        }
        order=matched+order.filter{!matched.contains($0)}
        if matched.count==pending.count {pending=[]}
    }
}

struct KeySpec:Codable,Equatable {
    var code:Int,mask:Int,key:String
    var display:String {
        if code<0 {return "已停用"}
        return [(controlKey,"⌃"),(optionKey,"⌥"),(shiftKey,"⇧"),(cmdKey,"⌘")].filter{mask & $0.0 != 0}.map{$0.1}.joined()+key
    }
}
enum Hotkeys {
    static let labels=["网格","分栏","分行","侧栏","最多 1 个","最多 2 个","最多 3 个","最多 4 个","最多 5 个","重新排列","恢复布局","铺满 / 还原","浮动 / 平铺","移到主区","切换堆叠","下一块屏幕","移到左侧","移到右侧","移到上方","移到下方","防窥","暂停 / 继续","上个堆叠窗口","同标题始终浮动","下个窗口","上个窗口","演示模式","扩大","缩小","快捷键速查","窗口总览"]
    static let keys=["1","2","3","4","1","2","3","4","5","R","0","Z","F","↩","`","N","←","→","↑","↓","D","T","`","F","]","[","P","=","−","/","O"]
    static let codes=[18,19,20,21,18,19,20,21,23,15,29,6,3,36,50,45,123,124,126,125,2,17,50,3,30,33,35,24,27,44,31]
    static func spec(_ i:Int)->KeySpec {
        let prefs=Engine.shared.prefs
        if let custom=prefs.keyOverrides?[i] {return custom}
        let masks=[controlKey|shiftKey,controlKey|optionKey,optionKey|cmdKey]
        var mask=masks[prefs.mods,safe:true] ?? masks[0]
        if (4...8).contains(i){mask |= prefs.mods==2 ? shiftKey:cmdKey}
        if i<4 || i==22 || i==23 {mask |= prefs.mods==0 ? optionKey : (prefs.mods==1 ? shiftKey:controlKey)}
        return KeySpec(code:codes[i],mask:mask,key:keys[i])
    }
    static func shortcut(_ i:Int)->String {spec(i).display}
    static func capture(_ event:NSEvent)->KeySpec? {
        let f=event.modifierFlags
        var mask=0
        if f.contains(.control){mask |= controlKey}
        if f.contains(.option){mask |= optionKey}
        if f.contains(.command){mask |= cmdKey}
        guard mask != 0 else{return nil}
        if f.contains(.shift){mask |= shiftKey}
        let code=Int(event.keyCode)
        let key=codes.firstIndex(of:code).map{keys[$0]} ?? (code==49 ? "空格":event.charactersIgnoringModifiers?.uppercased() ?? "")
        guard !key.isEmpty else{return nil}
        return KeySpec(code:code,mask:mask,key:key)
    }
    static var refs=[EventHotKeyRef](),handler:EventHandlerRef?
    static func clear(){refs.forEach{UnregisterEventHotKey($0)};refs=[]}
    static func install(){
        clear()
        guard !Engine.shared.conflict,Engine.shared.trusted else{return}
        if handler==nil {
            var spec=EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(),{_,event,_ in
                var id=EventHotKeyID()
                GetEventParameter(event,EventParamName(kEventParamDirectObject),EventParamType(typeEventHotKeyID),nil,MemoryLayout<EventHotKeyID>.size,nil,&id)
                Engine.shared.count("快捷键");Engine.shared.action(Int(id.id));return noErr
            },1,&spec,nil,&handler)
        }
        let e=Engine.shared
        var failed=[String]()
        for i in codes.indices where e.enabled || i==21 {
            let binding=spec(i)
            guard binding.code>=0 else{continue}
            let code=binding.code,mask=binding.mask
            var ref:EventHotKeyRef?
            if RegisterEventHotKey(UInt32(code),UInt32(mask),EventHotKeyID(signature:0x41424a54,id:UInt32(i)),GetApplicationEventTarget(),0,&ref)==noErr,let ref {refs.append(ref)}
            else {failed.append(labels[i])}
        }
        e.message=failed.isEmpty ? "":"快捷键被占用 · "+failed.joined(separator:"、")
    }
}
