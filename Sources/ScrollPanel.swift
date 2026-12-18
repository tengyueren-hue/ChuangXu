import Cocoa

struct WindowPage {
    var ids:[ID]
    var first:Int
    var count:Int
    var position:CGFloat=0
    var heights=[CGFloat]()
    var custom:RowTrack?
    var horizontal=false
    var customized:Bool {custom != nil}
    var maxPosition:CGFloat {custom?.limit ?? CGFloat(ids.count-count)}
    var end:Int {custom?.range(at:position).upperBound ?? min(ids.count,first+count)}
    var visible:[ID] {Array(ids[first..<end])}
    var overflow:Bool {maxPosition>0}
    func defaultHeights(in height:CGFloat,gap:CGFloat)->[CGFloat]{
        let fallback=(height+gap)/CGFloat(count)-gap
        return ids.indices.map{heights.count==count ? heights[$0%count]:fallback}
    }
    mutating func seek(_ value:CGFloat){
        position=max(0,min(maxPosition,value))
        first=custom?.range(at:position).lowerBound ?? Int(floor(position))
    }
    var railLength:CGFloat {
        if let custom {return min(1,custom.span/custom.total)}
        return CGFloat(count)/CGFloat(ids.count)
    }
    var railStart:CGFloat {
        if let custom {return custom.distance(position)/custom.total}
        return position/CGFloat(ids.count)
    }
    func railPosition(_ fraction:CGFloat)->CGFloat {
        if let custom {return custom.position(at:fraction*custom.total)}
        return fraction*CGFloat(ids.count)
    }
    // The renderer can be absent while the Dock resizes. Keep the logical
    // first row and the continuous offset in sync across that rebuild.
    mutating func show(_ id:ID){
        guard let i=ids.firstIndex(of:id) else{return}
        if let custom {seek(custom.aligned(i,from:position));return}
        first=max(i-count+1,min(i,first))
        position=CGFloat(first)
    }
    mutating func includeNewFront(_ id:ID,previous:WindowPage?){
        if previous?.ids.contains(id) != true {show(id)}
    }
    var label:String {"\(first+1)–\(customized ? end:min(ids.count,Int(ceil(position))+count)) / \(ids.count)"}
}

final class ScrollInput {
    var global:Any?,local:Any?
    var amount:CGFloat=0
    var last:TimeInterval=0
    var latched=false
    func install(_ engine:Engine) {
        global=NSEvent.addGlobalMonitorForEvents(matching:.scrollWheel){[weak engine] event in engine?.scroll(event)}
        local=NSEvent.addLocalMonitorForEvents(matching:.scrollWheel){[weak engine] event in
            if event.window?.level != .popUpMenu && event.window?.title != "窗序设置" {engine?.scroll(event)}
            return event
        }
    }
    // Trackpads report horizontal motion on axis 2. A one-axis mouse can
    // drive the same strip from its rail or a gap without holding a modifier.
    static func delta(_ event:NSEvent,horizontal:Bool)->CGFloat {
        let dx=event.scrollingDeltaX,dy=event.scrollingDeltaY
        let x=abs(dx)>abs(dy)
        if !horizontal && abs(dx)>=abs(dy) {return 0}
        let delta=x ? dx:dy
        guard !event.hasPreciseScrollingDeltas,delta != 0 else{return delta}
        let raw=event.cgEvent?.getIntegerValueField(x ? .scrollWheelEventDeltaAxis2:.scrollWheelEventDeltaAxis1) ?? 0
        return raw==0 ? delta:CGFloat(raw)
    }
    private var axisX:Bool?
    private var gestureScreen=""
    func motion(_ event:NSEvent,horizontal:Bool,on s:String)->CGFloat {
        guard horizontal,event.hasPreciseScrollingDeltas,
              !event.phase.isEmpty || !event.momentumPhase.isEmpty else {
            axisX=nil
            return Self.delta(event,horizontal:horizontal)
        }
        // A diagonal two-finger gesture can change its dominant axis several
        // times. Select it once and retain it through the momentum events.
        if gestureScreen != s || event.phase.contains(.began) || event.phase.contains(.mayBegin) {
            gestureScreen=s;axisX=nil
        }
        let x=event.scrollingDeltaX,y=event.scrollingDeltaY
        if axisX==nil && (x != 0 || y != 0) {axisX=abs(x)>abs(y)}
        return axisX==true ? x:y
    }
    private var screen=""
    func step(_ event:NSEvent,horizontal:Bool=false,on s:String="")->Int {
        guard event.momentumPhase.isEmpty else{return 0}
        if screen != s || event.phase.contains(.began) || event.timestamp-last>0.24 {
            amount=0;latched=false;screen=s
        }
        last=event.timestamp
        guard !latched else{return 0}
        amount-=motion(event,horizontal:horizontal,on:s)
        guard abs(amount)>=(event.hasPreciseScrollingDeltas ? 16:1) else{return 0}
        latched=true
        return amount>0 ? 1:-1
    }
}

final class PageRail:NSView {
    var screenID=""
    var state:WindowPage!
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
    var grab:CGFloat=0
    var start:CGFloat=0
    private var span:CGFloat {max(1,(state.horizontal ? bounds.width:bounds.height)-8)}
    private func fraction(_ event:NSEvent)->CGFloat {
        let point=convert(event.locationInWindow,from:nil)
        return ((state.horizontal ? point.x:bounds.height-point.y)-4)/span
    }
    override func mouseDown(with event:NSEvent) {
        let loc=fraction(event),e=Engine.shared
        guard e.renderers[screenID] != nil else {e.turn(screenID,loc>0.5 ? 1:-1);return}
        e.renderers[screenID]?.draggingRail=true
        start=state.railStart;grab=loc
        if loc<start || loc>start+state.railLength {
            start=loc-state.railLength/2;e.scrollTo(screenID,state.railPosition(start))
        }
    }
    override func mouseDragged(with event:NSEvent) {
        Engine.shared.scrollTo(screenID,state.railPosition(start+fraction(event)-grab),smoothing:0.016)
    }
    override func mouseUp(with event:NSEvent) {
        Engine.shared.renderers[screenID]?.draggingRail=false
    }
    override func draw(_ dirtyRect:NSRect) {
        NSColor.black.withAlphaComponent(0.48).setFill()
        NSBezierPath(roundedRect:bounds,xRadius:5,yRadius:5).fill()
        let length=state.railLength*span,offset=4+state.railStart*span
        let thumb=state.horizontal
            ? NSRect(x:offset,y:2,width:length,height:bounds.height-4)
            : NSRect(x:2,y:bounds.height-offset-length,width:bounds.width-4,height:length)
        NSColor.white.withAlphaComponent(0.95).setFill()
        NSBezierPath(roundedRect:thumb,xRadius:3,yRadius:3).fill()
    }
}

extension Engine {
    func scrolling(_ s:String)->Bool {
        let c=config(s)
        return c.tiles && c.scrollPanel==true && c.supportsPanel
    }
    func continuousRows(_ s:String)->Bool {
        scrolling(s) && canCapture && zoom[s]==nil
    }
    func scroll(_ event:NSEvent) {
        let p=pointer
        guard enabled,drag==nil,!overlays.bar.interacting,
              event.modifierFlags.intersection([.command,.control,.option]).isEmpty,
              let d=screens.first(where:{$0.visible.contains(p)}),
              let page=pages[d.id],page.overflow,zoom[d.id]==nil else{return}
        let s=d.id,gap=config(s).gap
        if !viewers.isEmpty,let front=onscreen().first(where:{$0.2.contains(p)}),viewers.contains(front.0){return}
        let edge=page.horizontal ? p.y>=d.visible.maxY-gap:p.x>=d.visible.maxX-gap
        let rail=edge || page.railFrame(in:d.visible,gap:gap).contains(p)
        if let renderer=renderers[s],let doc=renderer.latest {
            // The gap moves away from the pointer during a gesture. Keep the
            // gesture local, but don't pick up a new scroll inside a full tile.
            let continuing=renderer.moving && !event.phase.contains(.began)
                && renderer.scrollOrigin.map{hypot(p.x-$0.x,p.y-$0.y)<12}==true
            if continuing || rail || doc.acceptsScroll(at:p) {
                if !continuing {renderer.scrollOrigin=p}
                input(event,s)
            } else if !renderer.busy {renderer.refreshAfterInteraction(self)}
            return
        }
        let seam=plans[s]?.seams.contains{
            $0.horizontal==page.horizontal && abs($0.pos-(page.horizontal ? p.x:p.y))<=gap/2
        } ?? false
        if rail || seam {input(event,s)}
    }
    func turn(_ s:String,_ delta:Int) {
        guard enabled,zoom[s]==nil,var page=pages[s],page.overflow else{return}
        if renderers[s] != nil {
            scrollTo(s,delta>0 ? floor(page.position)+1:ceil(page.position)-1)
            return
        }
        let next=max(0,min(page.ids.count-page.count,page.first+delta))
        guard next != page.first else{return}
        page.first=next;page.position=CGFloat(next)
        pages[s]=page
        let id=delta>0 ? page.visible.last!:page.visible.first!
        zoom[s]=nil;active=id
        tile()
        wins[id]?.raise()
    }
    func reveal(_ id:ID) {
        guard let s=wins[id]?.screen,var page=pages[s],let i=page.ids.firstIndex(of:id) else{return}
        if let renderer=renderers[s],let d=screens.first(where:{$0.id==s}) {
            renderer.cancelMotion()
            page.seek(sheet(d,page).aligned(i));pages[s]=page
            return
        }
        page.show(id)
        pages[s]=page
    }
    func arrangePage(_ d:Monitor,_ ids:[ID],measure:Bool=true) {
        let s=d.id,c=config(s)
        if let id=zoom[s],!ids.contains(id) {zoom[s]=nil}
        guard scrolling(s),!ids.isEmpty else{discardSheet(s);restorePanel(s);pages[s]=nil;arrange(d,ids);return}
        for id in Array(panelHidden.keys) where panelHidden[id]?.screen==s && !ids.contains(id) {restorePanelWindow(id)}
        let area=c.area(d.visible)
        let sizing=PanelSizing(c,d.visible,ids.map(size))
        if let old=pages[s],old.horizontal != sizing.horizontal {
            rowSizes[s]=nil;discardSheet(s);restoreEdges(s);pages[s]=nil
        }
        let previous=pages[s]
        if previous?.ids != ids {
            UserDefaults.standard.set(ids.map(identity),forKey:"rowOrder."+s)
        }
        // If even a single full-screen tile cannot fit, keep the windows
        // reachable and report the cross-axis constraint in the picker.
        let slots=sizing.best(c.limit) ?? [sizing.length]
        let count=slots.count
        let first=min(previous?.first ?? 0,ids.count-count)
        var page=WindowPage(ids:ids,first:first,count:count,heights:slots,horizontal:sizing.horizontal)
        // Zoom suspends input, not the sheet's sizing or fractional offset.
        let smooth=canCapture
        if smooth {
            page.applyHeights(rowSizes[s] ?? [:],minimums:sizing.minimums,area:area,gap:c.gap)
        }
        page.seek(CGFloat(first))
        if let previous {
            if Set(previous.ids) != Set(ids) {
                if let anchor=previous.visible.first,let k=ids.firstIndex(of:anchor) {page.seek(CGFloat(k))}
            } else if smooth,previous.count==count,previous.customized==page.customized {
                page.seek(previous.position)
            }
        }
        if let id=zoom[s],let i=ids.firstIndex(of:id),let w=wins[id] {
            // Keep parked windows parked. Restoring them and then minimizing
            // them again can activate another app and eject the zoom owner.
            if smooth {
                let doc=sheet(d,page)
                if !doc.whole.contains(i) {page.seek(doc.aligned(i))}
            } else {page.show(id)}
            if let renderer=renderers[s] {
                renderer.cancelMotion()
                renderer.clear()
                renderer.latest=nil
            }
            requestedRow[s]=nil;pages[s]=page
            restorePanelWindow(id,to:area)
            w.move(area)
            groups[s]=[[id]];plans[s]=Plan(boxes:[0:area]);actualStyle[s]=c.style
            return
        }
        if let requested=requestedRow[s] {page.show(requested)}
        else if let previous,let incoming=ids.first(where:{!previous.ids.contains($0) && wins[$0]?.bundle==SafariDiscovery.bundle}) {
            // Safari can open on a different display before it gets focus.
            page.show(incoming)
        } else if wins[active]?.app.isActive==true {page.includeNewFront(active,previous:previous)}
        if smooth && (page.overflow || page.customized || ids.count>1) {
            if previous?.ids != ids || previous?.count != count || previous?.heights != page.heights {
                discardSheet(s)
            }
            if renderers[s]==nil {
                if previous?.count != count {restoreEdges(s)}
                if prepareSheet(sheet(d,page),measure:measure) {
                    arrangePage(d,ids,measure:false)
                    return
                }
            }
            requestedRow[s]=nil;pages[s]=page;continuousLayout(d,page);return
        }
        requestedRow[s]=nil;discardSheet(s);restoreEdges(s);pages[s]=page
        setPanelVisibility(ids,Set(page.visible))
        arrange(d,page.visible)
    }

    func restorePanelWindow(_ id:ID,to target:CGRect?=nil) {
        guard let w=panelHidden.removeValue(forKey:id) else{return}
        if let entry=edgeRows.removeValue(forKey:id) {
            if trusted,let actual=axRect(w.el) {
                w.rect=actual
                if target != nil || EdgeParking.matches(actual,entry.parked) {w.move(target ?? entry.home)}
                if let result=axRect(w.el),!EdgeParking.matches(result,entry.parked) {edgeJournal[id]=nil}
            }
            return
        }
        set(w.el,"AXMinimized",kCFBooleanFalse)
        w.rect=axRect(w.el) ?? w.rect
        panelGrace[id]=Date().addingTimeInterval(0.85)
    }

    func restorePanel(_ screen:String?=nil) {
        let ids=panelHidden.values.filter{screen==nil || $0.screen==screen}.map{$0.id}
        for id in ids {restorePanelWindow(id)}
    }

    // Keep panel windows in their original sequence while WindowServer omits
    // them from its visible list, including during Dock transitions.
    func retainPanelWindows(_ found:inout [ID:Win],visible:Set<ID>) {
        for (id,w) in panelHidden {
            if let entry=edgeRows[id] {
                // Parked windows are still ordinary windows in the system list.
                // Do not mistake their presence for an explicit Dock restore.
                if found[id]==nil {
                    if visible.contains(id),!w.app.isTerminated,!w.app.isHidden,
                       let frame=axRect(w.el),EdgeParking.matches(frame,entry.parked) {
                        found[id]=w
                    } else {restorePanelWindow(id)}
                }
                continue
            }
            guard !w.app.isTerminated,let minimized=get(w.el,"AXMinimized") as? Bool else {
                panelHidden[id]=nil;continue
            }
            if !minimized && found[id] != nil {
                panelHidden[id]=nil
                reveal(id)
            } else {found[id]=w}
        }
        panelGrace=panelGrace.filter{$0.value>Date()}
        for id in panelGrace.keys where found[id]==nil {
            if let w=wins[id],!w.app.isTerminated {found[id]=w}
        }
    }
}
