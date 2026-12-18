import Cocoa

// Snapshot the inputs *after* applying a plan. Our own movements must not
// invalidate the plan again when WindowServer reports the new frames.
private struct LayoutInput:Equatable {
    struct Member:Equatable {
        let id:ID, pid:pid_t, frame:CGRect, minimum:CGSize, hidden:Bool
    }
    let visible:CGRect, config:Config, members:[Member], zoom:ID?
    let first:Int?, position:CGFloat?, continuous:Bool

    init(_ e:Engine,_ d:Monitor,_ ids:[ID]){
        let s=d.id
        visible=d.visible;config=e.config(s);zoom=e.zoom[s]
        let page=e.pages[s]
        first=page?.first;position=page?.position
        continuous=e.renderers[s] != nil
        members=ids.compactMap { id in
            guard let w=e.wins[id] else{return nil}
            return Member(id:id,pid:w.app.processIdentifier,frame:w.rect,minimum:e.size(id),hidden:e.panelHidden[id] != nil)
        }
    }
}

final class LayoutCoordinator {
    private var applied=[String:LayoutInput]()
    private(set) var revisions=[String:Int]()
    private var serial=0
    func reset(){applied.removeAll();revisions.removeAll()}
    func invalidate(_ s:String){applied[s]=nil;revisions[s]=nil}

    func apply(_ e:Engine)->[String:Int] {
        let live=Set(e.screens.map{$0.id})
        for s in Set(applied.keys).subtracting(live) {invalidate(s)}
        var byScreen=[String:[ID]]()
        for id in e.order {
            guard let w=e.managedWindow(id) else{continue}
            byScreen[w.screen,default:[]].append(id)
        }
        var changed=[String:Int]()
        for d in e.screens {
            let s=d.id,ids=byScreen[s] ?? []
            if !e.config(s).tiles {
                e.discardSheet(s);e.restorePanel(s)
                e.pages[s]=nil;e.plans[s]=nil;e.groups[s]=nil;e.actualStyle[s]=nil
                e.clean[s]=nil;e.zoom[s]=nil
                invalidate(s)
                continue
            }
            let renderer=e.renderers[s]
            // Even a round trip to the original offset needs a native handoff.
            let handoff=renderer?.transitioning==true && renderer?.waitingForAX==false
            if !handoff,applied[s]==LayoutInput(e,d,ids) {continue}
            e.arrangePage(d,ids)
            if e.renderers[s]?.moving==true || e.renderers[s]?.waitingForAX==true {
                invalidate(s);continue
            }
            serial+=1;revisions[s]=serial
            applied[s]=LayoutInput(e,d,ids)
            if e.groups[s]?.isEmpty==false {changed[s]=serial}
        }
        return changed
    }

    // Only the displays touched by this pass need reconciliation. A later
    // layout on another display must not cancel a pending minimum-size check.
    func reconcile(_ engine:Engine,_ changed:[String:Int]){
        guard !changed.isEmpty else{return}
        var samples=[ID:CGRect]()
        let safari=Set(changed.keys.flatMap{engine.groups[$0] ?? []}.flatMap{$0}.filter{
            engine.wins[$0]?.bundle==SafariDiscovery.bundle
        })
        // Safari may apply its saved window frame after the initial layout.
        let delays=safari.isEmpty ? [0.10,0.36]:[0.10,0.36,1.0]
        for delay in delays {
            DispatchQueue.main.asyncAfter(deadline:.now()+delay){[weak self,weak engine] in
                guard let self,let engine,engine.enabled,engine.drag==nil,
                      NSEvent.pressedMouseButtons & 1 == 0 else{return}
                let current=changed.keys.filter {
                    self.revisions[$0]==changed[$0] && engine.renderers[$0]?.moving != true
                        && engine.renderers[$0]?.waitingForAX != true
                }
                guard !current.isEmpty else{return}
                let frames=Dictionary(onscreen().map{($0.0,$0.2)},uniquingKeysWith:{a,_ in a})
                var repaired=false,reflow=false
                for s in current {
                    guard let rows=engine.groups[s],let display=engine.screens.first(where:{$0.id==s}) else{continue}
                    for (k,row) in rows.enumerated() {
                        guard let box=engine.plans[s]?.boxes[k] else{continue}
                        for id in row where engine.panelHidden[id]==nil {
                            let focused=engine.zoom[s]==id
                            let target=focused ? engine.config(s).area(display.visible):box
                            if delay==1.0 && !safari.contains(id) {continue}
                            if let rect=frames[id],closeEnough(rect,target){continue}
                            guard let w=engine.wins[id],w.screen==s,let actual=axRect(w.el),!closeEnough(actual,target) else{continue}
                            if (focused || delay==1.0) && (frames[id]==nil || nearest(actual,engine.screens)?.id != s) {continue}
                            w.rect=actual;w.move(target);repaired=true
                            if focused {continue}
                            if let first=samples[id],closeEnough(first,actual),closeEnough(actual,w.rect) {
                                let area=engine.config(s).area(display.visible)
                                let old=engine.size(id)
                                let floor=confirmedMinimum(old,target:target,actual:w.rect,area:area)
                                if floor != old {
                                    engine.sessionMin[id]=(s,area.size,floor)
                                    reflow=true
                                }
                            }
                            samples[id]=w.rect
                        }
                    }
                }
                if reflow {engine.tile()} else if repaired {engine.overlays.update(engine)}
            }
        }
    }
}
