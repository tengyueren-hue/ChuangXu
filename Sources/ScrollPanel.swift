import Cocoa

struct WindowPage {
    var ids:[ID]
    var first:Int
    var count:Int
    var position:CGFloat=0
    var heights=[CGFloat]()
    var custom:RowTrack?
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
    func step(_ event:NSEvent)->Int {
        guard event.momentumPhase.isEmpty else{return 0}
        if event.phase.contains(.began) || event.timestamp-last>0.24 {amount=0;latched=false}
        last=event.timestamp
        guard !latched,abs(event.scrollingDeltaY)>abs(event.scrollingDeltaX) else{return 0}
        let precise=event.hasPreciseScrollingDeltas
        let sign:CGFloat=precise && !event.isDirectionInvertedFromDevice ? 1 : -1
        amount+=event.scrollingDeltaY*sign
        guard abs(amount)>=(precise ? 16:1) else{return 0}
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
    override func mouseDown(with event:NSEvent) {
        let y=bounds.height-convert(event.locationInWindow,from:nil).y
        let e=Engine.shared
        guard e.renderers[screenID] != nil else {e.turn(screenID,y>bounds.midY ? 1:-1);return}
        let h=bounds.height-8
        let loc=(y-4)/h
        e.renderers[screenID]?.draggingRail=true
        start=state.railStart;grab=loc
        if loc<start || loc>start+state.railLength {
            start=loc-state.railLength/2;e.scrollTo(screenID,state.railPosition(start))
        }
    }
    override func mouseDragged(with event:NSEvent) {
        let y=bounds.height-convert(event.locationInWindow,from:nil).y
        let h=bounds.height-8
        Engine.shared.scrollTo(screenID,state.railPosition(start+(y-4)/h-grab),smoothing:0.016)
    }
    override func mouseUp(with event:NSEvent) {
        Engine.shared.renderers[screenID]?.draggingRail=false
    }
    override func draw(_ dirtyRect:NSRect) {
        NSColor.black.withAlphaComponent(0.48).setFill()
        NSBezierPath(roundedRect:bounds,xRadius:5,yRadius:5).fill()
        let h=bounds.height-8
        NSColor.white.withAlphaComponent(0.95).setFill()
        NSBezierPath(roundedRect:NSRect(x:2,y:bounds.height-4-(state.railStart+state.railLength)*h,width:bounds.width-4,height:state.railLength*h),xRadius:3,yRadius:3).fill()
    }
}

extension Engine {
    func scrolling(_ s:String)->Bool {
        let c=config(s)
        guard c.tiles,c.scrollPanel == true,let display=screens.first(where:{$0.id==s}) ?? prefs.known[s] else{return false}
        return c.usesRows(on:display.visible)
    }
    func continuousRows(_ s:String)->Bool {
        scrolling(s) && canCapture && config(s).continuous != false && zoom[s]==nil
    }
    func scroll(_ event:NSEvent) {
        guard enabled,drag==nil,!overlays.bar.interacting,let d=screens.first(where:{$0.visible.contains(pointer)}),
              pages[d.id]?.overflow==true,zoom[d.id]==nil else{return}
        let p=pointer
        if renderers[d.id]?.busy==true {input(event,d.id);return}
        if !viewers.isEmpty,let front=onscreen().first(where:{$0.2.contains(p)}),viewers.contains(front.0){return}
        let edge=p.x>=d.visible.maxX-max(10,config(d.id).gap)
        if let renderer=renderers[d.id],let doc=renderer.latest {
            let inGap = !doc.slices.contains{doc.box($0).contains(p)}
            let partial=doc.slices.contains{!doc.area.contains(doc.box($0)) && doc.box($0).contains(p)}
            if edge || inGap || partial {input(event,d.id)}
            else {renderer.refreshAfterInteraction(self)}
            return
        }
        let gap=plans[d.id]?.seams.contains{!$0.horizontal && abs($0.pos-p.y)<=max(3,config(d.id).gap/2)} ?? false
        guard edge || gap else{return}
        let delta=scrollInput.step(event)
        if delta != 0 {turn(d.id,delta)}
    }
    func turn(_ s:String,_ delta:Int) {
        guard enabled,var page=pages[s],page.overflow else{return}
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
    func arrangePage(_ d:Monitor,_ ids:[ID]) {
        let s=d.id,c=config(s)
        guard scrolling(s),!ids.isEmpty else{discardSheet(s);restorePanel(s);pages[s]=nil;arrange(d,ids);return}
        for id in Array(panelHidden.keys) where panelHidden[id]?.screen==s && !ids.contains(id) {restorePanelWindow(id)}
        let previous=pages[s]
        if previous?.ids != ids {
            UserDefaults.standard.set(ids.map(identity),forKey:"rowOrder."+s)
        }
        var count=min(c.limit,ids.count)
        let minimums=ids.map{size($0).height}
        let area=c.area(d.visible)
        while count>1 && rowHeights(minimums,count:count,area:area.height,gap:c.gap)==nil {count-=1}
        let first=min(previous?.first ?? 0,ids.count-count)
        var page=WindowPage(ids:ids,first:first,count:count)
        page.heights=rowHeights(minimums,count:count,area:area.height,gap:c.gap) ?? [area.height]
        let smooth=continuousRows(s)
        if smooth {
            page.applyHeights(rowSizes[s] ?? [:],minimums:minimums,area:area,gap:c.gap)
        }
        page.seek(CGFloat(first))
        if let previous {
            if Set(previous.ids) != Set(ids) {
                if let anchor=previous.visible.first,let k=ids.firstIndex(of:anchor) {page.seek(CGFloat(k))}
            } else if smooth,previous.count==count,previous.customized==page.customized {
                page.seek(previous.position)
            }
        }
        if let requested=requestedRow.removeValue(forKey:s) {page.show(requested)}
        else if let previous,let incoming=ids.first(where:{!previous.ids.contains($0) && wins[$0]?.bundle==SafariDiscovery.bundle}) {
            // Safari can open on a different display before it gets focus.
            page.show(incoming)
        } else if wins[active]?.app.isActive==true {page.includeNewFront(active,previous:previous)}
        if smooth && (page.overflow || page.customized || ids.count>1) {
            if previous?.ids != ids || previous?.count != count || previous?.heights != page.heights {discardSheet(s)}
            pages[s]=page;continuousLayout(d,page);return
        }
        discardSheet(s);restoreEdges(s);pages[s]=page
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
