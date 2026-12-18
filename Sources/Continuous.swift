import Cocoa
import ScreenCaptureKit

// Prefix sums include a trailing gap on both the viewport and the document.
// This makes the trailing stop exact, even with individually resized windows.
struct RowTrack:Equatable {
    let starts:[CGFloat],gap:CGFloat,span:CGFloat
    init(heights:[CGFloat],area:CGFloat,gap:CGFloat){
        self.gap=gap;span=area+gap
        var offsets:[CGFloat]=[0]
        for height in heights {offsets.append(offsets.last!+height+gap)}
        starts=offsets
    }
    var total:CGFloat {starts.last!}
    var travel:CGFloat {max(0,total-span)}
    var limit:CGFloat {position(at:travel)}
    func distance(_ position:CGFloat)->CGFloat {
        let p=min(CGFloat(starts.count-1),max(0,position))
        let i=Int(p)
        if i+1>=starts.count {return total}
        return starts[i]+(p-CGFloat(i))*(starts[i+1]-starts[i])
    }
    func position(at offset:CGFloat)->CGFloat {
        let y=min(travel,max(0,offset))
        guard y>0 else{return 0}
        var lo=0,hi=starts.count-1
        while hi-lo>1 {
            let mid=(lo+hi)/2
            if starts[mid]<=y {lo=mid} else {hi=mid}
        }
        return CGFloat(lo)+(y-starts[lo])/(starts[lo+1]-starts[lo])
    }
    func aligned(_ index:Int,from position:CGFloat)->CGFloat {
        let y=distance(position)
        if starts[index]>=y && starts[index+1]<=y+span {return position}
        return self.position(at:max(starts[index+1]-span,min(starts[index],y)))
    }
    func range(at position:CGFloat)->Range<Int> {
        let y=distance(position).rounded()
        var i=Int(position)
        if starts[i+1]-gap<=y {i+=1}
        var end=i
        while end<starts.count-1 && starts[end]<y+span-gap {end+=1}
        return i..<end
    }
}

struct Sheet {
    let area:CGRect
    private(set) var page:WindowPage
    let gap:CGFloat
    let track:RowTrack
    init(area:CGRect,page:WindowPage,gap:CGFloat){
        self.area=area;self.page=page;self.gap=gap
        let length=page.horizontal ? area.width:area.height
        track=page.custom ?? RowTrack(heights:page.defaultHeights(in:length,gap:gap),area:length,gap:gap)
    }
    // The entire strip and both end positions share the same prefix sums.
    // Reuse them on every display-link frame, including fractional offsets.
    func at(_ position:CGFloat)->Sheet {
        var result=self
        result.page.seek(position)
        return result
    }
    var stripSize:CGSize {
        page.horizontal ? CGSize(width:track.total,height:area.height):CGSize(width:area.width,height:track.total)
    }
    func translation(for offset:CGFloat)->CGPoint {
        page.horizontal ? CGPoint(x:-offset,y:0):CGPoint(x:0,y:-offset)
    }
    var limit:CGFloat {track.limit}
    func distance(_ position:CGFloat)->CGFloat {track.distance(position)}
    func position(at offset:CGFloat)->CGFloat {track.position(at:offset)}
    func box(_ i:Int)->CGRect {
        let scroll=distance(page.position).rounded()
        let start=track.starts[i].rounded(),length=track.starts[i+1].rounded()-gap-start
        if page.horizontal {return CGRect(x:area.minX+start-scroll,y:area.minY,width:length,height:area.height)}
        return CGRect(x:area.minX,y:area.minY+start-scroll,width:area.width,height:length)
    }
    // Give hidden windows a full-size home on their own display before parking.
    func home(_ i:Int)->CGRect {
        var r=box(i)
        r.origin.x=max(area.minX,min(r.minX,area.maxX-r.width))
        r.origin.y=max(area.minY,min(r.minY,area.maxY-r.height))
        return r
    }
    var slices:[Int] {page.ids.indices.filter{!box($0).intersection(area).isEmpty}}
    func acceptsScroll(at point:CGPoint)->Bool {
        !whole.contains{box($0).contains(point)}
    }
    var whole:[Int] {slices.filter{area.contains(box($0))}}
    func aligned(_ index:Int)->CGFloat {track.aligned(index,from:page.position)}
}

final class SliceView:NSView {
    var hit:((CGPoint)->Void)?
    override var isFlipped:Bool {true}
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
    override func mouseDown(with event:NSEvent){hit?(convert(event.locationInWindow,from:nil))}
}

// Slices are local, transient representations of just the managed windows.
// No desktop captures, audio, files or network services.
final class SheetRenderer:NSObject {
    var frames=[ID:CGImage]()
    var panels=[NSPanel]()
    var layers=[ID:CALayer]()
    var moving=false
    var displayLink:CADisplayLink?
    weak var engine:Engine?
    var target:Sheet?
    private var screenID=""
    var shownPosition:CGFloat=0
    var lastInput:CFTimeInterval=0
    var scrollOrigin:CGPoint?
    var lastFrame:CFTimeInterval=0
    var smoothing:Double=0.035
    var waitingForRelease=false
    var draggingRail=false
    var generation=0
    var transitioning=false
    var waitingForAX=false
    var needsCommit=false
    var track=CALayer()
    var settled:Sheet?
    var handoff:DispatchWorkItem?
    var refresh:DispatchWorkItem?
    var focusAfterMotion:ID?
    func refreshAfterInteraction(_ e:Engine) {
        refresh?.cancel()
        let task=DispatchWorkItem{[weak self,weak e] in
            guard let self,let e,!self.busy,!self.disabled,let doc=self.latest else{return}
            self.sample(e,doc,force:true)
        }
        refresh=task
        DispatchQueue.main.asyncAfter(deadline:.now()+0.17,execute:task)
    }
    var busy:Bool {moving || waitingForAX || transitioning}
    func cancelMotion() {
        generation+=1;refresh?.cancel();focusAfterMotion=nil
        displayLink?.invalidate();displayLink=nil
        handoff?.cancel();handoff=nil
        moving=false;transitioning=false;needsCommit=false
        waitingForRelease=false;draggingRail=false
    }
    var lastCapture=Date.distantPast
    var capturing=false
    var ids=[ID]()
    var constrained=Set<ID>()
    var edgeCorrections=[ID:Int]()
    var disabled=false
    weak var rail:PageRail?
    var canvas:NSPanel?
    private weak var retiringCanvas:NSPanel?
    var latest:Sheet?
    func clear(){
        retiringCanvas?.orderOut(nil);retiringCanvas=nil
        panels.forEach{$0.orderOut(nil)}
        panels=[];layers=[:];canvas=nil;track=CALayer();settled=nil
    }
    func invalidate(){
        cancelMotion();disabled=true
        clear();frames=[:];ids=[];latest=nil
    }
    deinit {clear()}
    func sample(_ engine:Engine,_ sheet:Sheet,force:Bool=false) {
        let changed=ids != sheet.page.ids
        ids=sheet.page.ids
        frames=frames.filter{ids.contains($0.key)}
        guard !capturing,force || changed || Date().timeIntervalSince(lastCapture)>0.75 else{return}
        let wanted=Set(ids.filter{frames[$0]==nil || engine.panelHidden[$0]==nil})
        guard !wanted.isEmpty else{return}
        capturing=true;lastCapture=Date()
        let scale=NSScreen.screens.first{flip($0.visibleFrame)==sheet.area || flip($0.visibleFrame).contains(sheet.area)}?.backingScaleFactor ?? 1
        Task { @MainActor [weak self] in
            guard let self else{return}
            defer{self.capturing=false}
            do {
                let list=try await SCShareableContent.excludingDesktopWindows(true,onScreenWindowsOnly:false)
                for window in list.windows where wanted.contains(window.windowID) {
                    guard !self.disabled else{return}
                    let id=window.windowID
                    guard self.ids.contains(id),engine.wins[id]?.app.processIdentifier==window.owningApplication?.processID else{continue}
                    let filter=SCContentFilter(desktopIndependentWindow:window)
                    let cfg=SCStreamConfiguration()
                    guard let index=sheet.page.ids.firstIndex(of:id) else{continue}
                    let box=sheet.box(index)
                    let width=Int(min(2400,box.width*scale)),height=Int(min(2400,box.height*scale))
                    let factor=min(CGFloat(filter.pointPixelScale),max(CGFloat(width)/max(1,filter.contentRect.width),CGFloat(height)/max(1,filter.contentRect.height)))
                    cfg.width=max(1,Int(filter.contentRect.width*factor))
                    cfg.height=max(1,Int(filter.contentRect.height*factor))
                    cfg.showsCursor=false
                    cfg.ignoreShadowsSingleWindow=true;cfg.scalesToFit=true;cfg.preservesAspectRatio=false
                    guard let image=try? await SCScreenshotManager.captureImage(contentFilter:filter,configuration:cfg),
                          !self.disabled,self.ids.contains(id) else{continue}
                    self.frames[id]=image
                    if !self.busy,let layer=self.layers[id] {
                        CATransaction.begin();CATransaction.setDisableActions(true)
                        layer.contents=image;layer.sublayers=nil;CATransaction.commit()
                    }
                }
            } catch {
                if !self.disabled {engine.message="无法读取窗口预览，请检查屏幕录制权限"}
            }
        }
    }
    func surface(_ rect:CGRect,_ screen:String,_ sheet:Sheet)->NSPanel {
        let p=NSPanel(contentRect:flip(rect),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        p.backgroundColor = .windowBackgroundColor;p.hasShadow=false;p.hidesOnDeactivate=false
        p.animationBehavior = .none
        p.collectionBehavior=[.transient,.ignoresCycle];p.level = .floating
        let v=SliceView(frame:CGRect(origin:.zero,size:rect.size))
        v.wantsLayer=true;v.layer?.masksToBounds=true
        v.hit={ [weak self,weak p] point in
            guard let doc=self?.latest,let p else{return}
            let r=flip(p.frame)
            let pos=CGPoint(x:r.minX+point.x,y:r.minY+point.y)
            if let k=doc.slices.first(where:{doc.box($0).contains(pos)}) {
                let e=Engine.shared
                let next=doc.aligned(k)
                if next != doc.page.position {
                    e.scrollTo(screen,next,smoothing:0.052)
                    self?.focusAfterMotion=doc.page.ids[k]
                } else if self?.busy==false {e.focus(doc.page.ids[k])}
            }
        }
        p.contentView=v;panels.append(p)
        return p
    }
    func place(_ index:Int,_ doc:Sheet,_ panel:NSPanel,_ rect:CGRect,_ e:Engine) {
        let id=doc.page.ids[index]
        let b=doc.box(index)
        let layer=layers[id] ?? CALayer()
        if layer.superlayer==nil {
            layer.backgroundColor=NSColor.controlBackgroundColor.cgColor
            layer.contentsGravity = .resize;layer.cornerRadius=11;layer.masksToBounds=true
            layer.contents=frames[id]
            if frames[id]==nil {
                let title=CATextLayer()
                title.string=(e.wins[id]?.name ?? "")+" · 预览暂不可用"
                title.fontSize=15;title.foregroundColor=NSColor.secondaryLabelColor.cgColor
                title.alignmentMode = .center;title.contentsScale=2
                title.frame=CGRect(x:0,y:b.height/2-12,width:b.width,height:24)
                layer.addSublayer(title)
            }
            layers[id]=layer
            if panel===canvas {track.addSublayer(layer)}
            else {panel.contentView?.layer?.addSublayer(layer)}
        }
        layer.frame=CGRect(x:b.minX-rect.minX,y:b.minY-rect.minY,width:b.width,height:b.height)
    }
    // Render an entire gesture with one layer tree. Its images and window
    // dimensions stay fixed. Only the shared translation changes per frame.
    func begin(_ e:Engine,_ d:Monitor,_ doc:Sheet,from start:CGFloat) {
        engine=e;target=doc;screenID=d.id
        lastInput=CACurrentMediaTime();focusAfterMotion=nil
        if moving {return}
        e.overlays.bar.clear()
        generation+=1
        handoff?.cancel();handoff=nil;transitioning=false
        moving=true;needsCommit=false;shownPosition=start;lastFrame=lastInput
        CATransaction.begin();CATransaction.setDisableActions(true)
        if canvas==nil {
            let old=panels
            panels=[];layers=[:];settled=nil
            let strip=doc.at(0)
            let panel=surface(doc.area,d.id,doc)
            canvas=panel
            track=CALayer();track.anchorPoint = .zero
            track.bounds=CGRect(origin:.zero,size:doc.stripSize)
            panel.contentView?.layer?.addSublayer(track)
            for i in doc.page.ids.indices {place(i,strip,panel,doc.area,e)}
            track.position=doc.translation(for:doc.distance(start).rounded())
            panel.orderFrontRegardless()
            retiringCanvas?.orderOut(nil);retiringCanvas=nil
            DispatchQueue.main.asyncAfter(deadline:.now()+0.04){old.forEach{$0.orderOut(nil)}}
        }
        CATransaction.commit()
        let screen=NSScreen.screens.first{flip($0.frame)==d.frame} ?? NSScreen.main
        displayLink=screen?.displayLink(target:self,selector:#selector(frame(_:)))
        displayLink?.add(to:.main,forMode:.common)
        if displayLink==nil {shownPosition=doc.page.position;finishMotion()}
    }
    @objc func frame(_ link:CADisplayLink) {
        guard let doc=target,moving else{return}
        let now=CACurrentMediaTime()
        let dt=max(0.001,min(0.04,now-lastFrame));lastFrame=now
        if shownPosition != doc.page.position {
            let goal=doc.distance(doc.page.position)
            let remaining=(goal-doc.distance(shownPosition))*exp(-dt/smoothing)
            shownPosition=abs(remaining)<0.5 ? doc.page.position:doc.position(at:goal-remaining)
            let frame=doc.at(shownPosition)
            latest=frame
            CATransaction.begin();CATransaction.setDisableActions(true)
            track.position=doc.translation(for:shownPosition==doc.page.position ? goal.rounded():goal-remaining)
            CATransaction.commit()
            rail?.state=frame.page;rail?.needsDisplay=true
        }
        let idle=now-lastInput
        if shownPosition==doc.page.position && idle>0.115 && (!waitingForRelease || idle>1.5) && !draggingRail {
            finishMotion()
        }
    }
    func finishMotion(){
        displayLink?.invalidate();displayLink=nil;moving=false;waitingForRelease=false
        guard let e=engine,let doc=target,!disabled else{return}
        latest=doc;transitioning=true
        if waitingForAX {needsCommit=true;return}
        // Dock animations can block AX for several hundred milliseconds.
        // The main thread stays free for a new gesture throughout.
        if let d=e.screens.first(where:{$0.id==screenID}) {
            e.parkRows(doc,on:d)
        }
        let visible=Set(doc.whole.map{doc.page.ids[$0]})
        let changes=doc.page.ids.compactMap { id -> (Win,Bool)? in
            guard e.edgeRows[id]==nil,let w=e.wins[id],visible.contains(id)==(e.panelHidden[id] != nil) else{return nil}
            return (w,!visible.contains(id))
        }
        guard !changes.isEmpty else{e.tile();return}
        // A constrained window still needs the Dock. Keep its transition
        // behind this screen's canvas, without intercepting the menu layer.
        canvas?.level=NSWindow.Level(rawValue:Int(CGWindowLevelForKey(.dockWindow))+1)
        waitingForAX=true
        let token=generation
        DispatchQueue.global(qos:.userInitiated).async { [weak self] in
            let done=changes.filter{w,hide in
                AXUIElementSetAttributeValue(w.el,"AXMinimized" as CFString,hide ? kCFBooleanTrue:kCFBooleanFalse) == .success
            }
            DispatchQueue.main.async {
                guard let self, !self.disabled,e.enabled else {
                    for (w,hide) in done where hide {set(w.el,"AXMinimized",kCFBooleanFalse)}
                    return
                }
                self.waitingForAX=false
                for (w,hide) in done {
                    if hide {e.panelHidden[w.id]=w}
                    else {
                        e.panelHidden[w.id]=nil;e.panelGrace[w.id]=Date().addingTimeInterval(0.9)
                        w.rect=axRect(w.el) ?? w.rect
                    }
                }
                if self.moving {return}
                if self.needsCommit {self.needsCommit=false;self.finishMotion();return}
                if self.generation==token || !self.transitioning {e.tile()}
            }
        }
    }
    func settle(_ e:Engine,_ d:Monitor,_ doc:Sheet) {
        if canvas==nil {showSlices(e,d,doc);return}
        guard handoff==nil else{return}
        transitioning=true
        let token=generation,begin=CACurrentMediaTime()
        var matches=0
        let work=DispatchWorkItem{[weak self,weak e] in
            guard let self,let e,self.generation==token,!self.disabled else{return}
            let list=onscreen()
            let whole=Set(doc.whole)
            let ready=doc.page.ids.indices.allSatisfy { k in
                let id=doc.page.ids[k]
                let frame=list.first(where:{$0.0==id})?.2
                if whole.contains(k) {return frame.map{closeEnough($0,doc.box(k))} ?? false}
                if let entry=e.edgeRows[id] {return frame.map{EdgeParking.matches($0,entry.parked)} ?? true}
                return frame==nil
            }
            matches=ready ? matches+1:0
            if matches<2 && CACurrentMediaTime()-begin<0.75,let again=self.handoff {
                DispatchQueue.main.asyncAfter(deadline:.now()+0.024,execute:again);return
            }
            self.handoff=nil;self.transitioning=false
            self.showSlices(e,d,doc)
            if let id=self.focusAfterMotion,doc.whole.contains(where:{doc.page.ids[$0]==id}) {
                self.focusAfterMotion=nil;e.active=id;e.wins[id]?.raise();e.objectWillChange.send()
            }
            e.overlays.update(e)
            self.refreshAfterInteraction(e)
        }
        handoff=work
        DispatchQueue.main.asyncAfter(deadline:.now()+0.035,execute:work)
    }
    func showSlices(_ e:Engine,_ d:Monitor,_ doc:Sheet,preview:Bool=false) {
        latest=doc
        let slices=doc.slices.filter{!doc.area.contains(doc.box($0)) || (preview && e.panelHidden[doc.page.ids[$0]] != nil)}
        // Resize an existing clipping panel in place as the edge moves.
        // Parked rows stay previews until the pointer is released.
        if canvas==nil,panels.count==slices.count,let old=settled,old.page.ids==doc.page.ids,
           old.page.horizontal==doc.page.horizontal,
           slices.allSatisfy({layers[doc.page.ids[$0]] != nil}) {
            settled=doc
            CATransaction.begin();CATransaction.setDisableActions(true)
            for (panel,k) in zip(panels,slices) {
                let rect=doc.box(k).intersection(doc.area)
                if panel.frame != flip(rect) {panel.setFrame(flip(rect),display:true)}
                place(k,doc,panel,rect,e)
            }
            CATransaction.commit()
            rail?.state=doc.page;rail?.needsDisplay=true
            return
        }
        let outgoing=canvas,oldPanels=panels
        canvas=nil;panels=[];layers=[:];settled=doc
        CATransaction.begin();CATransaction.setDisableActions(true)
        for k in slices {
            let rect=doc.box(k).intersection(doc.area)
            let panel=surface(rect,d.id,doc)
            // Resting slices must not cover native attachment viewers.
            panel.level = .normal
            place(k,doc,panel,rect,e)
            if let outgoing {panel.order(.below,relativeTo:outgoing.windowNumber)}
            else {panel.orderFrontRegardless()}
        }
        CATransaction.commit()
        if let outgoing {
            retiringCanvas=outgoing
            outgoing.ignoresMouseEvents=true
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration=NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0:0.075;ctx.timingFunction=CAMediaTimingFunction(name:.easeInEaseOut)
                outgoing.animator().alphaValue=0
            },completionHandler:{outgoing.orderOut(nil)})
        } else {oldPanels.forEach{$0.orderOut(nil)}}
        rail?.state=doc.page;rail?.needsDisplay=true
    }
}

extension Engine {
    func sheet(_ d:Monitor,_ page:WindowPage)->Sheet {
        let c=config(d.id)
        return Sheet(area:c.area(d.visible),page:page,gap:c.gap)
    }
    func discardSheet(_ s:String) {
        renderers.removeValue(forKey:s)?.invalidate()
    }
    func stopSheets(){
        for s in Array(renderers.keys){discardSheet(s)}
    }
    func scrollTo(_ s:String,_ value:CGFloat,smoothing:Double=0.032) {
        guard enabled,let renderer=renderers[s],var page=pages[s],
              let d=screens.first(where:{$0.id==s}),zoom[s]==nil else{return}
        let target=min(page.maxPosition,max(0,value))
        let previous=page.position
        guard target != previous else{return}
        page.seek(target);pages[s]=page
        let doc=sheet(d,page)
        renderer.smoothing=NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.001:smoothing
        renderer.begin(self,d,doc,from:previous)
    }
    // Pre-position only when rebuilding, never while swiping. A newly added
    // window may reject its proposed size even if it is about to be parked.
    // Verify that rejection before hiding it so it contributes to capacity.
    func prepareSheet(_ doc:Sheet,measure:Bool)->Bool {
        var learned=false
        for (index,id) in doc.page.ids.enumerated() where panelHidden[id]==nil {
            guard let w=wins[id] else{continue}
            let target=doc.home(index)
            w.move(target)
            guard measure,!closeEnough(w.rect,target) else{continue}
            let old=size(id),first=w.rect
            let floor=confirmedMinimum(old,target:target,actual:first,area:doc.area)
            guard floor != old else{continue}
            w.move(target)
            guard closeEnough(first,w.rect),let actual=axRect(w.el),closeEnough(first,actual) else{continue}
            sessionMin[id]=(w.screen,doc.area.size,floor)
            learned=true
        }
        return learned
    }
    func continuousLayout(_ d:Monitor,_ page:WindowPage) {
        let s=d.id,doc=sheet(d,page)
        let renderer=renderers[s] ?? SheetRenderer()
        renderers[s]=renderer
        if renderer.moving || renderer.waitingForAX {return}
        let whole=doc.whole
        let shown=Set(whole.map{page.ids[$0]})
        if renderer.canvas==nil {parkRows(doc,on:d)}
        for k in whole where edgeRows[page.ids[k]] != nil {
            restorePanelWindow(page.ids[k],to:doc.box(k))
        }
        setPanelVisibility(page.ids,shown)
        // A display change or a one-off app correction can dislodge a
        // parked window. Suppress retries only until it is visible again.
        renderer.constrained.subtract(shown)
        var plan=Plan(),rows=[[ID]]()
        for k in whole {
            let id=page.ids[k],box=doc.box(k)
            plan.boxes[rows.count]=box;rows.append([id]);wins[id]?.move(box)
        }
        groups[s]=rows;plans[s]=plan;actualStyle[s] = config(s).style
        // Don't leave keyboard input pointed at a window we just parked.
        if edgeRows[active] != nil,wins[active]?.screen==s,renderer.focusAfterMotion==nil,
           let app=wins[active]?.app,app.isActive,focusedWindow(app)==active,let next=whole.first {
            active=page.ids[next]
            wins[active]?.raise()
        }
        renderer.settle(self,d,doc)
        if !renderer.busy {renderer.sample(self,doc)}
    }
    func input(_ event:NSEvent,_ s:String) {
        if renderers[s] != nil,let page=pages[s],let d=screens.first(where:{$0.id==s}) {
            let delta=scrollInput.motion(event,horizontal:page.horizontal,on:s)
            if let renderer=renderers[s] {
                renderer.waitingForRelease=event.phase.contains(.began) || event.phase.contains(.changed)
                if renderer.moving {renderer.lastInput=CACurrentMediaTime()}
            }
            guard delta != 0 else{return}
            let pixels=event.hasPreciseScrollingDeltas ? delta:max(-240,min(240,delta*52))
            let doc=sheet(d,page)
            scrollTo(s,doc.position(at:doc.distance(page.position)-pixels),smoothing:event.hasPreciseScrollingDeltas ? 0.014:0.038)
        } else {
            let delta=scrollInput.step(event,horizontal:pages[s]?.horizontal==true,on:s)
            if delta != 0 {turn(s,delta)}
        }
    }
    func setPanelVisibility(_ ids:[ID],_ visible:Set<ID>) {
        for id in ids where !visible.contains(id) {
            guard let w=wins[id],panelHidden[id]==nil else{continue}
            if get(w.el,"AXMinimized") as? Bool == true {continue}
            if AXUIElementSetAttributeValue(w.el,"AXMinimized" as CFString,kCFBooleanTrue) == .success {
                panelHidden[id]=w
            }
        }
        for id in visible {restorePanelWindow(id)}
    }
}
