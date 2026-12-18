import Cocoa

// Keep the required strip of title bar on this display. Test the entire
// rectangle against every other display, including vertically offset ones.
struct EdgeParking:Codable {
    let pid:pid_t
    let home:CGRect
    let parked:CGRect

    static func target(for size:CGSize,on d:Monitor,among screens:[Monitor])->CGRect? {
        guard size.width>40,size.height>32 else{return nil}
        let y=d.visible.maxY-32
        for x in [d.frame.maxX-1,d.frame.minX+1-size.width] {
            let r=CGRect(origin:CGPoint(x:x,y:y),size:size)
            guard screens.allSatisfy({$0.id==d.id || !$0.frame.intersects(r)}) else{continue}
            return r
        }
        return nil
    }

    static func matches(_ frame:CGRect,_ target:CGRect)->Bool {
        // closeEnough permits a second point of the window to peek through.
        abs(frame.minX-target.minX)<0.51 && abs(frame.maxX-target.maxX)<0.51 &&
        abs(frame.minY-target.minY)<0.51 && abs(frame.height-target.height)<1
    }

    // Some apps keep a taller title bar on screen. Accept that adjustment
    // only during placement. Subsequent moves and recovery must match the
    // recorded position exactly so a user move is never undone.
    static func accepts(_ frame:CGRect,for target:CGRect,on d:Monitor,among screens:[Monitor])->Bool {
        var adjusted=target
        adjusted.origin.y=frame.minY
        return matches(frame,adjusted) && frame.minY<=target.minY+0.5
            && safe(frame,on:d,among:screens)
    }

    static func safe(_ frame:CGRect,on d:Monitor,among screens:[Monitor])->Bool {
        let exposed=d.frame.intersection(frame)
        return frame.minY>=d.visible.minY && !exposed.isEmpty && exposed.width<=1
            && screens.allSatisfy{$0.id==d.id || !$0.frame.intersects(frame)}
    }

    // Some apps clamp every window to the work area when the Dock changes
    // on another display. Recognize only that exact, size-preserving move.
    func clamped(_ frame:CGRect,to area:CGRect)->Bool {
        guard parked.width<=area.width,parked.height<=area.height else{return false}
        var corner=parked
        corner.origin.x=min(max(area.minX,parked.minX),area.maxX-parked.width)
        corner.origin.y=min(max(area.minY,parked.minY),area.maxY-parked.height)
        return Self.matches(frame,corner)
    }
}

extension Engine {
    func retryEdge(_ w:Win,_ entry:EdgeParking,at frame:CGRect)->Bool {
        // The Dock can grow and shrink between two screen checks. Allow
        // both corrections, but never loop against a persistent constraint.
        guard let renderer=renderers[w.screen],!renderer.busy,
              let d=screens.first(where:{$0.id==w.screen}),
              entry.clamped(frame,to:d.visible),
              EdgeParking.safe(entry.parked,on:d,among:screens),
              renderer.edgeCorrections[w.id,default:0]<2 else{return false}
        renderer.edgeCorrections[w.id,default:0]+=1
        w.rect=frame
        w.move(entry.parked)
        return EdgeParking.matches(w.rect,entry.parked)
    }

    // Only change position once the gesture has stopped, behind the canvas.
    // If an app constrains its frame, fall back to normal minimization.
    func parkRows(_ doc:Sheet,on d:Monitor) {
        let shown=Set(doc.whole)
        for i in doc.page.ids.indices where !shown.contains(i) {
            let id=doc.page.ids[i]
            // When switching from discrete mode a Dock request may already
            // be in flight while AXMinimized still reads false. Only revisit
            // those hidden windows at the end of a gesture, behind the canvas.
            if panelHidden[id] != nil && renderers[d.id]?.canvas==nil {continue}
            guard edgeRows[id]==nil,let w=wins[id],w.screen==d.id,
                  get(w.el,"AXMinimized") as? Bool==false else{continue}
            // A previous Dock request can be superseded while changing modes
            // or reversing direction. Trust the real window at handoff.
            if panelHidden.removeValue(forKey:id) != nil {w.rect=axRect(w.el) ?? w.rect}
            guard renderers[d.id]?.constrained.contains(id) != true,
                  let target=EdgeParking.target(for:w.rect.size,on:d,among:screens) else{continue}
            // At a fractional offset in a one-row layout no other row can
            // take keyboard focus. Let the system handle the focused window.
            if shown.isEmpty && w.app.isActive && focusedWindow(w.app)==id {continue}
            let home=w.rect
            edgeJournal[id]=EdgeParking(pid:w.app.processIdentifier,home:home,parked:target)
            w.move(target)
            guard let actual=axRect(w.el),EdgeParking.accepts(actual,for:target,on:d,among:screens) else{
                renderers[d.id]?.constrained.insert(id)
                w.rect=axRect(w.el) ?? w.rect
                w.move(home)
                if let frame=axRect(w.el),!EdgeParking.matches(frame,target) {edgeJournal[id]=nil}
                continue
            }
            let entry=EdgeParking(pid:w.app.processIdentifier,home:home,parked:actual)
            if actual != target {edgeJournal[id]=entry}
            w.rect=actual
            renderers[d.id]?.edgeCorrections[id]=nil
            edgeRows[id]=entry
            panelHidden[id]=w
            panelGrace[id]=nil
        }
    }

    func restoreEdges(_ screen:String?=nil) {
        for id in Array(edgeRows.keys) where screen==nil || panelHidden[id]?.screen==screen {
            restorePanelWindow(id)
        }
    }

    // A forced exit must not strand windows at the edge. Match both process
    // and window ID, and never take back a window the user has already moved.
    func recoverEdges(){
        guard trusted else{return}
        for (id,entry) in edgeJournal where edgeRows[id]==nil {
            guard let app=NSRunningApplication(processIdentifier:entry.pid),!app.isTerminated else{
                edgeJournal[id]=nil;continue
            }
            let ax=AXUIElementCreateApplication(entry.pid)
            AXUIElementSetMessagingTimeout(ax,0.15)
            guard let windows=get(ax,"AXWindows") as? [AXUIElement] else{continue}
            guard let el=windows.first(where:{ el in
                var key:ID=0
                return windowNumber(el,&key) == .success && key==id
            }) else{
                if !app.isHidden {edgeJournal[id]=nil}
                continue
            }
            guard let rect=axRect(el) else{continue}
            if EdgeParking.matches(rect,entry.parked) {
                let w=Win(el,id,app,rect,nearest(entry.home,screens)?.id ?? "")
                w.move(entry.home)
                guard let moved=axRect(el),!EdgeParking.matches(moved,entry.parked) else{continue}
            }
            edgeJournal[id]=nil
        }
    }

    func focusedWindow(_ app:NSRunningApplication)->ID? {
        let ax=AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(ax,0.15)
        guard let focused=get(ax,"AXFocusedWindow"),CFGetTypeID(focused)==AXUIElementGetTypeID() else{return nil}
        var id:ID=0
        return windowNumber(focused as! AXUIElement,&id) == .success ? id:nil
    }

    func revealActivatedRow(_ app:NSRunningApplication)->Bool {
        let pid=app.processIdentifier
        guard app.isActive,edgeRows.values.contains(where:{$0.pid==pid}),
              let id=focusedWindow(app),edgeRows[id]?.pid==pid,let w=wins[id],
              renderers[w.screen]?.busy != true else{return false}
        focus(id)
        return true
    }
}
