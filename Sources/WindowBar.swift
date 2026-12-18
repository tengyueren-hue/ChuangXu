import Cocoa

struct MoveChoice {
    let screen:Monitor
    let subtitle:String
    let help:String
    let target:ID?
    let swap:Bool
}

extension Engine {
    func destination(_ d:Monitor)->MoveChoice {
        let c=config(d.id),rows=groups[d.id] ?? []
        let free=max(0,(pages[d.id]?.count ?? c.limit)-rows.count)
        let first=rows.first?.first
        let full=c.tiles && !scrolling(d.id) && free==0
        let subtitle:String,help:String
        if !c.tiles {subtitle="手动";help="移到该屏幕中央，保持自由摆放"}
        else if scrolling(d.id) && (free==0 || pages[d.id]?.overflow==true) {subtitle="滑动面板";help="加入这块屏幕的滑动面板"}
        else if full {
            subtitle="已满"
            if c.swap,let first {help="与"+(wins[first]?.name ?? "主窗口")+"交换位置"}
            else {help=c.stack ? "加入窗口堆叠":"按目标屏幕的溢出设置排列"}
        } else {subtitle="\(free) 个空位";help="移到 "+d.name}
        return MoveChoice(screen:d,subtitle:subtitle,help:help,target:full ? first:nil,swap:c.swap)
    }
    func barAction(_ key:Int,window id:ID,option:Bool=false) {
        guard enabled,let w=wins[id],config(w.screen).tiles else{return}
        active=id
        count("窗口操作栏")
        if key==12 && option && !w.title.isEmpty {
            let rule=w.title
            if prefs.rules[w.bundle]?.contains(rule) != true {prefs.rules[w.bundle,default:[]].append(rule)}
            zoom[w.screen]=nil
            if let display=screens.first(where:{$0.id==w.screen}) {center(id,display)}
            tile();w.raise();return
        }
        action(key)
    }
}

// Keep the strip's order independent of the front-to-back order used by tiling.
struct TabSequence {
    private var slots=[String:[ID]]()
    mutating func ordered(_ group:[ID],slot:String)->[ID] {
        let kept=(slots[slot] ?? []).filter{group.contains($0)}
        let result=kept+group.filter{!kept.contains($0)}
        slots[slot]=result
        return result
    }
}

private final class BarSurface:NSView {
    var enter:()->Void={},exit:()->Void={},press:()->Void={}
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
    override func updateTrackingAreas(){
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect:.zero,options:[.activeAlways,.inVisibleRect,.mouseEnteredAndExited],owner:self))
    }
    override func mouseEntered(with event:NSEvent){enter()}
    override func mouseExited(with event:NSEvent){exit()}
    override func mouseDown(with event:NSEvent){press()}
}

extension NSView {
    func softenChange(_ duration:Double=0.085) {
        guard window?.isVisible==true,!NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else{return}
        let fade=CATransition()
        fade.type = .fade;fade.duration=duration
        fade.timingFunction=CAMediaTimingFunction(name:.easeOut)
        layer?.add(fade,forKey:"contentFade")
    }
}

private final class BarButton:NSButton {
    var handler:()->Void={}
    var selected=false,tab=false
    var symbol:NSImage?,sub=""
    var hot=false {didSet{if oldValue != hot {softenChange(0.065);needsDisplay=true}}}
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
    override func updateTrackingAreas(){
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect:.zero,options:[.activeAlways,.inVisibleRect,.mouseEnteredAndExited],owner:self))
    }
    override func mouseEntered(with event:NSEvent){hot=true}
    override func mouseExited(with event:NSEvent){hot=false}
    @objc func run(){handler()}
    override func draw(_ dirtyRect:NSRect){
        let gray=NSColor(white:1,alpha:0.065)
        let highlight=NSColor(srgbRed:0.11,green:0.53,blue:1,alpha:1)
        let path=NSBezierPath(roundedRect:bounds.insetBy(dx:0.5,dy:0.5),xRadius:8,yRadius:8)
        (selected ? highlight.withAlphaComponent(0.30) : hot && isEnabled ? NSColor.white.withAlphaComponent(0.16) : tab ? gray:.clear).setFill()
        path.fill()
        if selected {highlight.setStroke();path.lineWidth=1;path.stroke()}
        let tone=NSColor.white.withAlphaComponent(!isEnabled ? 0.32:tab && !selected && !hot ? 0.57:0.96)
        let font=NSFont.systemFont(ofSize:tab ? 12:12.5,weight:.semibold)
        let isIconOnly=title.isEmpty
        let iconW:CGFloat=symbol==nil ? 0:15
        let gap:CGFloat=isIconOnly || iconW==0 ? 0:6
        let labelWidth=min(max(0,bounds.width-iconW-gap-8),(title as NSString).size(withAttributes:[.font:font]).width.rounded(.up))
        let start=((bounds.width-labelWidth-iconW-gap)/2).rounded()
        let middle=bounds.midY-(sub.isEmpty ? 0:6)
        if let symbol {
            let y=(sub.isEmpty || tab || isIconOnly) ? bounds.midY:middle
            symbol.draw(in:CGRect(x:start,y:(y-7.5).rounded(),width:iconW,height:15),from:.zero,operation:.sourceOver,fraction:isEnabled ? 1:0.32,respectFlipped:true,hints:nil)
        }
        let style=NSMutableParagraphStyle();style.lineBreakMode = .byTruncatingTail;style.alignment = .center
        func drawText(_ text:String,_ f:NSFont,_ color:NSColor,_ x:CGFloat,_ y:CGFloat,_ width:CGFloat){
            (text as NSString).draw(in:CGRect(x:x,y:(y-(f.ascender-f.descender)/2).rounded(),width:width,height:18),
                withAttributes:[.font:f,.foregroundColor:color,.paragraphStyle:style])
        }
        if !isIconOnly {drawText(title,font,tone,start+iconW+gap,middle,labelWidth+1)}
        if !sub.isEmpty {
            drawText(sub,.systemFont(ofSize:10.5,weight:.medium),NSColor.white.withAlphaComponent(isEnabled ? 0.57:0.27),0,bounds.midY+9,bounds.width)
        }
    }
}
private final class TabScroller:NSScrollView {
    override func scrollWheel(with event:NSEvent){
        guard let doc=documentView else{return}
        let delta=abs(event.scrollingDeltaX)>abs(event.scrollingDeltaY) ? event.scrollingDeltaX:event.scrollingDeltaY
        let x=max(0,min(doc.frame.width-contentSize.width,contentView.bounds.minX-delta*(event.hasPreciseScrollingDeltas ? 1:16)))
        contentView.scroll(to:CGPoint(x:x,y:0));reflectScrolledClipView(contentView)
    }
}

final class WindowBar {
    private weak var engine:Engine?
    private var dots:NSPanel?,popup:NSPanel?
    private var tabs=[ID](),owner:ID=0
    private var screen:Monitor?
    private var anchor=CGRect.zero
    private var sequence=TabSequence()
    private var dismiss:DispatchWorkItem?,opening:DispatchWorkItem?
    private var keyMonitor:Any?
    private var moving=false
    private var blocked=false
    private var signature=""
    var expanded:Bool {popup != nil}
    func neighbor(of id:ID,step:Int)->ID? {
        guard owner==id,dots != nil,tabs.count>1,let i=tabs.firstIndex(of:id) else{return nil}
        return tabs[(i+step+tabs.count)%tabs.count]
    }
    var interacting:Bool {
        let p=NSEvent.mouseLocation
        return popup?.frame.contains(p)==true || dots?.frame.contains(p)==true
    }
    static func placement(anchor:CGRect,visible:CGRect,stacked:Bool)->CGRect {
        let width=min(400,visible.width-8),height:CGFloat=stacked ? 80:46
        return CGRect(x:max(visible.minX+4,min(visible.maxX-width-4,anchor.midX-width/2)),
                      y:max(visible.minY+6,min(visible.maxY-height-4,anchor.midY-height/2)),width:width,height:height)
    }
    private func surface(_ rect:CGRect)->NSPanel {
        let p=NSPanel(contentRect:flip(rect),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        p.level = .floating;p.backgroundColor = .clear;p.isOpaque=false;p.hasShadow=false
        p.hidesOnDeactivate=false;p.collectionBehavior=[.transient,.ignoresCycle]
        p.animationBehavior = .none;p.appearance=NSAppearance(named:.darkAqua)
        let view=BarSurface(frame:CGRect(origin:.zero,size:rect.size))
        view.wantsLayer=true
        view.enter={ [weak self] in self?.entered() }
        view.exit={ [weak self] in self?.exited() }
        view.press={ [weak self] in self?.open() }
        p.contentView=view
        return p
    }
    func clear(){
        close();dots?.orderOut(nil);dots=nil;signature="";blocked=false
    }
    private func close(animated:Bool=false){
        dismiss?.cancel();dismiss=nil;opening?.cancel();opening=nil
        if let keyMonitor {NSEvent.removeMonitor(keyMonitor);self.keyMonitor=nil}
        let old=popup
        popup=nil;moving=false
        guard let old else{return}
        guard animated,!NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else{old.orderOut(nil);return}
        old.ignoresMouseEvents=true
        NSAnimationContext.runAnimationGroup({ context in
            context.duration=0.070
            old.animator().alphaValue=0
        },completionHandler:{old.orderOut(nil)})
    }
    private func entered(){
        dismiss?.cancel();dismiss=nil
        guard !blocked,popup==nil,opening==nil else{return}
        let work=DispatchWorkItem{[weak self] in self?.open()}
        opening=work;DispatchQueue.main.asyncAfter(deadline:.now()+0.045,execute:work)
    }
    private func exited(){
        opening?.cancel();opening=nil;blocked=false
        dismiss?.cancel()
        let work=DispatchWorkItem{[weak self] in
            guard let self,!self.interacting else{return}
            self.close(animated:true)
        }
        dismiss=work;DispatchQueue.main.asyncAfter(deadline:.now()+0.105,execute:work)
    }
    func update(_ e:Engine){
        guard e.enabled,e.prefs.grip,let w=e.wins[e.active],!e.ignored(w),
              let d=e.screens.first(where:{$0.id==w.screen}),e.config(d.id).tiles,
              e.renderers[d.id]?.busy != true,e.panelHidden[w.id]==nil else{clear();return}
        let groups=e.groups[d.id] ?? []
        let slot=groups.firstIndex(where:{$0.first==w.id})
        let floating=e.floating.contains(w.id)
        guard slot != nil || floating else{clear();return}
        let page=e.pages[d.id]
        let ids:[ID]
        if floating || e.zoom[d.id] != nil {ids=[w.id]}
        else if let page,page.overflow {ids=page.ids}
        else {ids=sequence.ordered(groups[slot!],slot:d.id+"-\(slot!)")}
        let r=w.rect
        let count=min(ids.count,16)
        let width=CGFloat(26+14*(count-1))
        let mid=max(d.visible.minX+width/2,min(d.visible.maxX-width/2,r.midX))
        let rect=CGRect(x:(mid-width/2-5).rounded(),y:max(d.visible.minY,r.minY-8),width:width+10,height:8)
        let sig="\(w.id) \(ids) \(rect) \(e.zoom[d.id] != nil) \(floating) \(d.visible)"
        if signature==sig {return}
        clear();signature=sig;engine=e;screen=d;tabs=ids;owner=w.id;anchor=rect
        let p=surface(rect)
        let current=ids.firstIndex(of:owner) ?? 0
        p.contentView?.setAccessibilityLabel("窗口操作栏，"+w.name)
        let start=max(0,min(ids.count-count,current-count/2))
        var x:CGFloat=5
        for i in start..<(start+count) {
            let active=i==current
            let dot=CALayer()
            dot.frame=CGRect(x:x,y:1,width:active ? 26:10,height:6)
            dot.cornerRadius=3
            dot.backgroundColor=(count==1 ? NSColor(white:0.85,alpha:0.90):active ? NSColor.systemOrange:NSColor(srgbRed:0.91,green:0.72,blue:0.57,alpha:0.97)).cgColor
            dot.borderColor=NSColor.black.withAlphaComponent(0.20).cgColor;dot.borderWidth=0.6
            p.contentView?.layer?.addSublayer(dot)
            x+=dot.frame.width+4
        }
        dots=p;p.orderFrontRegardless()
    }
    private func open(){
        opening=nil
        guard popup==nil,let d=screen,let e=engine,e.enabled,e.active==owner,e.drag==nil,
              e.renderers[d.id]?.busy != true,NSApp.windows.allSatisfy({!$0.isVisible || $0.level != .popUpMenu}) else{return}
        let p=surface(Self.placement(anchor:anchor,visible:d.visible,stacked:tabs.count>1))
        popup=p
        let root=p.contentView!
        root.layer?.cornerRadius=11;root.layer?.masksToBounds=true
        root.layer?.backgroundColor=NSColor(white:0.105,alpha:0.99).cgColor
        root.layer?.borderWidth=0.6;root.layer?.borderColor=NSColor.white.withAlphaComponent(0.2).cgColor
        build()
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let fade=CABasicAnimation(keyPath:"opacity")
            fade.fromValue=0.25;fade.toValue=1;fade.duration=0.095
            fade.timingFunction=CAMediaTimingFunction(name:.easeOut)
            root.layer?.add(fade,forKey:"appear")
        }
        p.orderFrontRegardless()
        keyMonitor=NSEvent.addGlobalMonitorForEvents(matching:[.keyDown,.leftMouseDown,.rightMouseDown]){[weak self] event in
            if event.type != .keyDown || event.keyCode==53 {self?.close()}
        }
    }
    private func button(_ view:NSView,_ rect:CGRect,_ name:String,_ icon:String?,_ sub:String="",help:String,enabled:Bool=true,action:@escaping ()->Void)->BarButton {
        let b=BarButton(frame:rect)
        b.wantsLayer=true;b.title=name;b.isBordered=false;b.bezelStyle = .regularSquare
        b.target=b;b.action=#selector(BarButton.run);b.handler=action
        b.toolTip=help;b.sub=sub;b.isEnabled=enabled
        b.setAccessibilityLabel(name.isEmpty ? help:name)
        b.setAccessibilityHelp(help)
        if let icon,let image=NSImage(systemSymbolName:icon,accessibilityDescription:nil) {
            b.symbol=image.withSymbolConfiguration(.init(paletteColors:[.white]))
        }
        view.addSubview(b)
        return b
    }
    private func select(_ id:ID){
        guard let e=engine,e.active==owner else{close();return}
        close();e.count("窗口操作栏");e.focus(id)
        blocked=interacting
    }
    private func build(){
        guard let e=engine,let root=popup?.contentView,let d=screen else{return}
        root.softenChange()
        root.subviews.forEach{$0.removeFromSuperview()}
        let width=root.bounds.width,stacked=tabs.count>1
        if stacked {
            let line=NSView(frame:NSRect(x:10,y:45,width:width-20,height:1))
            line.wantsLayer=true;line.layer?.backgroundColor=NSColor.white.withAlphaComponent(0.12).cgColor;root.addSubview(line)
            let index=tabs.firstIndex(of:owner) ?? 0
            for delta in [-1,1] {
                let back=delta<0
                let title=(back ? "上一个窗口":"下一个窗口")+"  "+Hotkeys.shortcut(back ? 22:14)
                let id=tabs[(index+delta+tabs.count)%tabs.count]
                _=button(root,CGRect(x:back ? 3:width-29,y:46,width:26,height:30),"",back ? "chevron.left":"chevron.right",help:title){[weak self] in self?.select(id)}
            }
            let scroll=TabScroller(frame:CGRect(x:29,y:46,width:width-58,height:30))
            scroll.drawsBackground=false;scroll.hasHorizontalScroller=false;scroll.hasVerticalScroller=false
            let doc=NSView(frame:scroll.bounds);scroll.documentView=doc;root.addSubview(scroll)
            var x:CGFloat=0,activeRect=CGRect.zero
            for id in tabs {
                guard let w=e.wins[id] else{continue}
                let size=(w.name as NSString).size(withAttributes:[.font:NSFont.systemFont(ofSize:12,weight:.semibold)])
                let r=CGRect(x:x,y:0,width:max(70,min(155,ceil(size.width)+41)),height:30)
                let b=button(doc,r,w.name,nil,help:w.name+(id==owner ? " · 正在显示":"")){[weak self] in self?.select(id)}
                b.tab=true;b.selected=id==owner;b.symbol=w.app.icon
                if id==owner {activeRect=r}
                x+=r.width+3
            }
            doc.setFrameSize(CGSize(width:max(x-3,scroll.bounds.width),height:30))
            doc.scrollToVisible(activeRect)
        }
        let y:CGFloat=stacked ? 4:3
        if moving {
            _=button(root,CGRect(x:3,y:y,width:28,height:39),"","chevron.left",help:"返回操作"){[weak self] in self?.moving=false;self?.build()}
            let targets=e.screens.filter{$0.id != d.id}
            let scroll=TabScroller(frame:CGRect(x:32,y:y,width:width-36,height:39))
            scroll.drawsBackground=false
            let cell=max(110,scroll.frame.width/CGFloat(max(1,targets.count)))
            let doc=NSView(frame:CGRect(x:0,y:0,width:cell*CGFloat(targets.count),height:39))
            scroll.documentView=doc;root.addSubview(scroll)
            for (i,dest) in targets.enumerated() {
                let choice=e.destination(dest)
                let builtIn=dest.name.lowercased().contains("built-in") || dest.name.contains("内建")
                let icon=builtIn ? "laptopcomputer":"display"
                let b=button(doc,CGRect(x:CGFloat(i)*cell,y:0,width:cell-2,height:39),builtIn ? "内建":dest.name,icon,choice.subtitle,help:choice.help){[weak self] in
                    guard let self,let e=self.engine,e.active==self.owner,e.screens.contains(where:{$0.id==dest.id}) else{return}
                    let next=e.destination(dest)
                    self.close();e.count("窗口操作栏");e.move(self.owner,to:dest.id,target:next.target,swap:next.swap)
                }
                b.setAccessibilityLabel("移到 "+dest.name+"，"+choice.subtitle)
            }
            return
        }
        let focused=e.zoom[d.id]==owner,floating=e.floating.contains(owner)
        let primary=(e.pages[d.id]?.ids.first ?? e.groups[d.id]?.first?.first)==owner
        let actions:[(Int,String,String,String,Bool)]=[
            (13,"主窗口","rectangle.lefthalf.filled","交换到主区块",!primary && !floating),
            (11,focused ? "还原":"专注",focused ? "arrow.down.right.and.arrow.up.left":"arrow.up.left.and.arrow.down.right",focused ? "恢复平铺":"铺满这块屏幕",!floating),
            (15,"移到","rectangle.3.group","选择目标屏幕",e.screens.count>1),
            (12,floating ? "平铺":"浮动","macwindow.on.rectangle",floating ? "重新加入平铺":"居中浮动 · ⌥ 点按让相同标题前缀的窗口始终浮动",true)
        ]
        let cell=(width-8)/4
        for (index,item) in actions.enumerated(){
            let (key,name,icon,help,allowed)=item
            let hint=key==15 ? "":Hotkeys.shortcut(key)
            _=button(root,CGRect(x:4+CGFloat(index)*cell,y:y,width:cell-1,height:39),name,icon,hint=="已停用" ? "":hint,help:help,enabled:allowed){[weak self] in
                guard let self,let e=self.engine,e.active==self.owner else{return}
                if key==15 {self.moving=true;self.build();return}
                let id=self.owner
                self.close()
                e.barAction(key,window:id,option:NSEvent.modifierFlags.contains(.option))
            }
        }
    }
}
